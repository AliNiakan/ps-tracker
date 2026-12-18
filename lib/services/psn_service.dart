import 'package:dio/dio.dart';
import '../core/config/app_config.dart';
import 'supabase_service.dart';

class PsnSyncResult {
  const PsnSyncResult({
    required this.success,
    required this.message,
    this.onlineId,
    this.isVerified = false,
    this.verificationCode,
    this.syncedGames = 0,
    this.warnings = const [],
    this.errorCode,
  });

  final bool success;
  final String message;
  final String? onlineId;
  final bool isVerified;
  final String? verificationCode;
  final int syncedGames;
  final List<String> warnings;
  final String? errorCode;
}

/// Secure PSN integration client.
/// Communicates exclusively with the Supabase `psn-sync` Edge Function (powered by `psn-api`).
/// Supports:
/// 1. 1-step Online ID connection + optional About Me verification code (smooth UX)
/// 2. Advanced personal NPSSO sync (for private PSN profiles)
class PsnService {
  PsnService({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  bool get isBackendAvailable =>
      SupabaseService.instance.isAvailable &&
      AppConfig.resolvedPsnSyncUrl.isNotEmpty;

  String verificationCodeForUser(String userId) {
    final cleaned = userId.replaceAll('-', '').toUpperCase();
    final prefix = cleaned.length >= 6 ? cleaned.substring(0, 6) : cleaned;
    return 'PST-$prefix';
  }

  Future<PsnSyncResult> connectByOnlineId(String onlineId) async {
    return _invokeAction({
      'action': 'connect_by_online_id',
      'onlineId': onlineId.trim(),
    }, fallbackSuccessMessage: 'Connected PSN profile.');
  }

  Future<PsnSyncResult> verifyAboutMe({String? onlineId}) async {
    return _invokeAction({
      'action': 'verify_about_me',
      if (onlineId != null && onlineId.trim().isNotEmpty)
        'onlineId': onlineId.trim(),
    }, fallbackSuccessMessage: 'Checked PSN About Me verification.');
  }

  Future<PsnSyncResult> connectWithNpsso({
    required String npsso,
    String? onlineIdHint,
  }) async {
    return _invokeAction({
      'action': 'connect',
      'npsso': npsso.trim(),
      if (onlineIdHint != null && onlineIdHint.trim().isNotEmpty)
        'onlineIdHint': onlineIdHint.trim(),
    }, fallbackSuccessMessage: 'Connected and synced PSN account.');
  }

  Future<PsnSyncResult> refreshSync({String? onlineIdHint}) async {
    return _invokeAction({
      'action': 'sync',
      if (onlineIdHint != null) 'onlineIdHint': onlineIdHint,
    }, fallbackSuccessMessage: 'PSN account refreshed.');
  }

  Future<PsnSyncResult> disconnect() async {
    return _invokeAction(
      const {'action': 'disconnect'},
      fallbackSuccessMessage:
          'PSN account disconnected. Personal notes and ratings were preserved.',
    );
  }

  Future<PsnSyncResult> _invokeAction(
    Map<String, dynamic> body, {
    required String fallbackSuccessMessage,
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
        data: body,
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
        message: fallbackSuccessMessage,
        onlineId: data['online_id']?.toString(),
        isVerified: data['is_verified'] == true,
        verificationCode: data['verification_code']?.toString(),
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
      final code = errBody is Map<String, dynamic>
          ? errBody['code']?.toString()
          : null;
      return PsnSyncResult(
        success: false,
        errorCode: code,
        message: serverMsg ??
            'PSN sync request failed (${e.response?.statusCode ?? 'network'}).',
      );
    } catch (e) {
      return PsnSyncResult(
        success: false,
        message: 'Unexpected PSN sync error: $e',
      );
    }
  }
}
