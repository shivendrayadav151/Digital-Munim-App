// Step 1 mein Supabase project banne ke baad asli values yahan dalenge.
class SupabaseConfig {
  static const String url = 'PASTE_SUPABASE_URL';
  static const String publishableKey = 'PASTE_PUBLISHABLE_KEY';

  static bool get isConfigured =>
      !url.startsWith('PASTE_') && !publishableKey.startsWith('PASTE_');
}