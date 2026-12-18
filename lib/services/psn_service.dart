import 'package:dio/dio.dart';
import '../core/config/app_config.dart';
import 'supabase_service.dart';

class PsnSyncResult {
  const PsnSyncResult({
    required this.success,
    required this.message,
    this.onlineId,
    this.syncedGames = 0,
    this.warnings = const [],
  });

  final bool success;
  final String message;
  final String? onlineId;
  final int syncedGames;
  final List<String> warnings;
}

/// Secure PSN integration client.
/// Communicates exclusively with the Supabase `psn-sync` Edge Function (powered by `psn-api`).
/// Never collects PSN passwords and never stores NPSSO/access tokens in Flutter client storage.
class PsnService {
  PsnService({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  bool get isBackendAvailable =>
      SupabaseService.instance.isAvailable &&
      AppConfig.resolvedPsnSyncUrl.isNotEmpty;

  Future<PsnSyncResult> connectWithNpsso({
    required String npsso,
    String? onlineIdHint,
  }) async {
    if (!isBackendAvailable) {
      return const PsnSyncResult(
        success: false,
        message:
            'PSN sync requires a configured Supabase backend with the psn-sync Edge Function deployed.',
      );
    }

    final session = SupabaseService.instance.client?.auth.currentSession;
    if (session == null) {
      return const PsnSyncResult(
        success: false,
        message: 'Sign in to PS Tracker before connecting a PlayStation account.',
      );
    }

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        AppConfig.resolvedPsnSyncUrl,
        data: {
          'action': 'connect',
          'npsso': npsso.trim(),
          if (onlineIdHint != null && onlineIdHint.trim().isNotEmpty)
            'onlineIdHint': onlineIdHint.trim(),
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer ${session.accessToken}',
            'apikey': AppConfig.supabaseAnonKey,
          },
        ),
      );

      final data = response.data ?? const {};
      return PsnSyncResult(
        success: true,
        message: 'Connected and synced PSN account.',
        onlineId: data['online_id']?.toString(),
        syncedGames: (data['synced_games'] as num?)?.toInt() ?? 0,
        warnings: (data['warnings'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );
    } on DioException catch (e) {
      final errBody = e.response?.data;
      final serverMsg = errBody is Map<String, dynamic>
          ? errBody['error']?.toString()
          : null;
      return PsnSyncResult(
        success: false,
        message: serverMsg ??
            'PSN connection failed. Verify your NPSSO token and deployed psn-sync Edge Function.',
      );
    } catch (e) {
      return PsnSyncResult(
        success: false,
        message: 'Unexpected PSN sync error: $e',
      );
    }
  }

  Future<PsnSyncResult> refreshSync({String? onlineIdHint}) async {
    if (!isBackendAvailable) {
      return const PsnSyncResult(
        success: false,
        message: 'PSN sync backend is not configured.',
      );
    }

    final session = SupabaseService.instance.client?.auth.currentSession;
    if (session == null) {
      return const PsnSyncResult(
        success: false,
        message: 'Sign in required to refresh PSN data.',
      );
    }

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        AppConfig.resolvedPsnSyncUrl,
        data: {
          'action': 'sync',
          if (onlineIdHint != null) 'onlineIdHint': onlineIdHint,
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer ${session.accessToken}',
            'apikey': AppConfig.supabaseAnonKey,
          },
        ),
      );
      final data = response.data ?? const {};
      return PsnSyncResult(
        success: true,
        message: 'PSN account refreshed.',
        onlineId: data['online_id']?.toString(),
        syncedGames: (data['synced_games'] as num?)?.toInt() ?? 0,
        warnings: (data['warnings'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );
    } on DioException catch (e) {
      final errBody = e.response?.data;
      final serverMsg = errBody is Map<String, dynamic>
          ? errBody['error']?.toString()
          : null;
      return PsnSyncResult(
        success: false,
        message: serverMsg ?? 'Could not refresh PSN data.',
      );
    }
  }

  Future<PsnSyncResult> disconnect() async {
    if (!isBackendAvailable) {
      return const PsnSyncResult(
        success: false,
        message: 'PSN sync backend is not configured.',
      );
    }
    final session = SupabaseService.instance.client?.auth.currentSession;
    if (session == null) {
      return const PsnSyncResult(
        success: false,
        message: 'Sign in required.',
      );
    }
    try {
      await _dio.post<Map<String, dynamic>>(
        AppConfig.resolvedPsnSyncUrl,
        data: const {'action': 'disconnect'},
        options: Options(
          headers: {
            'Authorization': 'Bearer ${session.accessToken}',
            'apikey': AppConfig.supabaseAnonKey,
          },
        ),
      );
      return const PsnSyncResult(
        success: true,
        message: 'PSN account disconnected. Personal notes and ratings were preserved.',
      );
    } catch (e) {
      return PsnSyncResult(success: false, message: 'Disconnect failed: $e');
    }
  }
}
