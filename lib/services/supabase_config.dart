import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  static const String url = 'https://mkgffbbjygyhsrzesakb.supabase.co';
  static const String publishableKey = 'sb_publishable_vktY83353b4BxiBduUS67A_s2lkWOeq';
  static const String googleWebClientId = '575596855370-v14rgt6rgbmuhjg4kfooaq265e72aasu.apps.googleusercontent.com';

  static bool _initialized = false;

  static bool get isConfigured =>
      !url.startsWith('PASTE_') &&
      !publishableKey.startsWith('PASTE_') &&
      !publishableKey.startsWith('YAHAN_') &&
      !publishableKey.startsWith('AAPKI_');

  static bool get isGoogleConfigured =>
      googleWebClientId.endsWith('.apps.googleusercontent.com');

  static bool get isReady => _initialized;

  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> init() async {
    if (_initialized || !isConfigured) return;
    await Supabase.initialize(
      url: url,
      publishableKey: publishableKey,
    );
    _initialized = true;
  }
}