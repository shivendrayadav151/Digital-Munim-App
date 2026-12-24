// Google Sign-In + future Phone OTP (app_config feature flag ke peeche)
class AuthService {
  // Step 2 mein implement karenge:
  // - signInWithGoogle()
  // - sendLoginOtp(String phone)
  // - verifyLoginOtp(String phone, String code)
  // - sendPhoneLinkOtp(String phone)
  // - verifyPhoneLinkOtp(String phone, String code)
  // - signOut()

  bool get isLoggedIn => false;
  String? get currentUserId => null;
}