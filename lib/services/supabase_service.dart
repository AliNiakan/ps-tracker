import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/app_config.dart';

class SupabaseService {
  SupabaseService._();
  static final SupabaseService instance = SupabaseService._();

  bool _initialized = false;
  bool get isAvailable => _initialized && AppConfig.isSupabaseConfigured;

  SupabaseClient? get client => _initialized ? Supabase.instance.client : null;

  Future<void> initialize() async {
    if (!AppConfig.isSupabaseConfigured) {
      debugPrint(
        'PS Tracker: Supabase credentials not configured via --dart-define. '
        'Running in local-first preview mode until configured.',
      );
      return;
    }
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabaseAnonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
      _initialized = true;
    } catch (e) {
      debugPrint('Supabase initialization failed: $e');
      _initialized = false;
    }
  }
}
