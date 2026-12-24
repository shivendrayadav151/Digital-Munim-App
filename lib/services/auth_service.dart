import 'dart:async';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auto_backup_service.dart';
import 'supabase_config.dart';

class AppAuthConfig {
  final bool googleLoginEnabled;
  final bool phoneOtpEnabled;

  const AppAuthConfig({
    this.googleLoginEnabled = true,
    this.phoneOtpEnabled = false,
  });
}

class AuthService {
  static final AuthService instance = AuthService._();
  AuthService._();

  static const List<String> _googleScopes = ['email', 'profile'];
  bool _googleInitialized = false;

  SupabaseClient get _sb => SupabaseConfig.client;

  User? get currentUser =>
      SupabaseConfig.isReady ? _sb.auth.currentUser : null;

  bool get isLoggedIn => currentUser != null;
  String? get currentUserId => currentUser?.id;
  String get currentEmail => currentUser?.email ?? '';

  String get currentName {
    final meta = currentUser?.userMetadata;
    final name = (meta?['full_name'] ?? meta?['name'] ?? '').toString().trim();
    if (name.isNotEmpty) return name;
    if (currentEmail.contains('@')) return currentEmail.split('@').first;
    return 'Munim User';
  }

  Stream<AuthState> get authStateChanges => _sb.auth.onAuthStateChange;

  Future<void> _ensureGoogleInit() async {
    if (_googleInitialized) return;
    if (!SupabaseConfig.isGoogleConfigured) {
      throw Exception('supabase_config.dart mein Web Client ID set karein.');
    }
    await GoogleSignIn.instance.initialize(
      serverClientId: SupabaseConfig.googleWebClientId,
    );
    _googleInitialized = true;
  }

  /// Remote feature flags (Google / future Phone OTP)
  Future<AppAuthConfig> fetchAppConfig() async {
    if (!SupabaseConfig.isReady) return const AppAuthConfig();
    try {
      final row = await _sb
          .from('app_config')
          .select('google_login_enabled, phone_otp_enabled')
          .eq('id', 1)
          .maybeSingle();
      if (row == null) return const AppAuthConfig();
      return AppAuthConfig(
        googleLoginEnabled: row['google_login_enabled'] == true,
        phoneOtpEnabled: row['phone_otp_enabled'] == true,
      );
    } catch (_) {
      return const AppAuthConfig();
    }
  }

  /// Native Android Google Sign-In -> Supabase Auth session
  /// Returns null agar user ne popup cancel kar diya.
  Future<User?> signInWithGoogle() async {
    if (!SupabaseConfig.isReady) {
      throw Exception('Supabase abhi initialize nahi hua hai.');
    }
    await _ensureGoogleInit();

    try {
      final GoogleSignInAccount googleUser =
          await GoogleSignIn.instance.authenticate(scopeHint: _googleScopes);

      final String? idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception(
          'Google ID Token nahi mila. Web Client ID aur SHA-1 check karein.',
        );
      }

      final GoogleSignInClientAuthorization authorization =
          await googleUser.authorizationClient.authorizationForScopes(
            _googleScopes,
          ) ??
          await googleUser.authorizationClient.authorizeScopes(_googleScopes);

      final AuthResponse res = await _sb.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: authorization.accessToken,
      );
      if (res.user != null) {
        AutoBackupService.instance.reset();
        unawaited(AutoBackupService.instance.refreshBaseline());
      }
      return res.user;
    } on GoogleSignInException catch (e) {
      final desc = (e.description ?? '').trim();
      final isRealCancel = e.code == GoogleSignInExceptionCode.canceled &&
          (desc.isEmpty ||
              (desc.toLowerCase().contains('cancel') &&
                  !desc.contains('[16]')));
      if (isRealCancel) {
        return null;
      }
      throw Exception(
        'Google Sign-In error (${e.code.name}): $desc',
      );
    }
  }

  // Future Phone OTP hooks (app_config.phone_otp_enabled true hone par chalenge)
  Future<void> sendLoginOtp(String phoneE164) async {
    await _sb.auth.signInWithOtp(phone: phoneE164);
  }

  Future<User?> verifyLoginOtp(String phoneE164, String code) async {
    final res = await _sb.auth.verifyOTP(
      phone: phoneE164,
      token: code,
      type: OtpType.sms,
    );
    if (res.user != null) {
      AutoBackupService.instance.reset();
      unawaited(AutoBackupService.instance.refreshBaseline());
    }
    return res.user;
  }

  Future<void> signOut() async {
    AutoBackupService.instance.reset();
    try {
      if (_googleInitialized) {
        await GoogleSignIn.instance.signOut();
      }
    } catch (_) {}
    if (SupabaseConfig.isReady) {
      await _sb.auth.signOut();
    }
  }

  /// Permanently delete storage photos, all server data, and Auth account.
  Future<void> deleteAccount() async {
    final uid = currentUserId;
    if (!SupabaseConfig.isReady || uid == null) {
      throw Exception('Pehle login karein.');
    }

    // 1. User ki private photos (munim-photos) delete karein (best effort)
    try {
      final bucket = _sb.storage.from('munim-photos');
      await _deleteStorageFolder(bucket, uid);
    } catch (_) {}

    // 2. Server data + auth.users delete (SQL RPC)
    await _sb.rpc('delete_my_account');

    // 3. Local backup state & Google/Supabase session clear karein
    AutoBackupService.instance.reset();
    try {
      if (_googleInitialized) {
        await GoogleSignIn.instance.disconnect();
      }
    } catch (_) {
      try {
        if (_googleInitialized) {
          await GoogleSignIn.instance.signOut();
        }
      } catch (_) {}
    }
    try {
      await _sb.auth.signOut();
    } catch (_) {}
  }

  Future<void> _deleteStorageFolder(
    StorageFileApi bucket,
    String folder,
  ) async {
    final items = await bucket.list(path: folder);
    final filesToDelete = <String>[];
    for (final item in items) {
      final fullPath = '$folder/${item.name}';
      if (item.id == null) {
        await _deleteStorageFolder(bucket, fullPath);
      } else {
        filesToDelete.add(fullPath);
      }
    }
    if (filesToDelete.isNotEmpty) {
      await bucket.remove(filesToDelete);
    }
  }
}