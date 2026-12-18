/// Compile-time environment configuration passed via `--dart-define`.
/// Never store secrets or service_role keys here.
class AppConfig {
  const AppConfig._();

  static const String appName = 'PS Tracker';
  static const String tagline = 'Track Your Games. Celebrate Your Journey.';

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String rawgApiKey = String.fromEnvironment('RAWG_API_KEY');
  static const String psnSyncFunctionUrl = String.fromEnvironment('PSN_SYNC_FUNCTION_URL');

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseUrl.contains('your-project-id') &&
      !supabaseAnonKey.contains('your-supabase');

  static bool get hasRawgApiKey => rawgApiKey.isNotEmpty;

  static String get resolvedPsnSyncUrl {
    if (psnSyncFunctionUrl.isNotEmpty) return psnSyncFunctionUrl;
    if (!isSupabaseConfigured) return '';
    return '$supabaseUrl/functions/v1/psn-sync';
  }
}
