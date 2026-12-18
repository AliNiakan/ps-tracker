import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../services/local_cache_service.dart';
import '../../services/supabase_service.dart';

class AuthState extends Equatable {
  const AuthState({
    this.isLoading = false,
    this.isAuthenticated = false,
    this.isLocalPreview = false,
    this.userId,
    this.email,
    this.errorMessage,
  });

  final bool isLoading;
  final bool isAuthenticated;
  final bool isLocalPreview;
  final String? userId;
  final String? email;
  final String? errorMessage;

  bool get isSignedIn => isAuthenticated || isLocalPreview;

  AuthState copyWith({
    bool? isLoading,
    bool? isAuthenticated,
    bool? isLocalPreview,
    String? userId,
    String? email,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isLocalPreview: isLocalPreview ?? this.isLocalPreview,
      userId: userId ?? this.userId,
      email: email ?? this.email,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        isLoading,
        isAuthenticated,
        isLocalPreview,
        userId,
        email,
        errorMessage,
      ];
}

class AuthController extends StateNotifier<AuthState> {
  AuthController() : super(const AuthState(isLoading: true)) {
    _init();
  }

  static const String localPreviewUserId = 'local-preview-user';
  static const String _localPreviewPrefKey = 'pst_local_preview_active';

  StreamSubscription<sb.AuthState>? _authSub;

  Future<void> _init() async {
    final client = SupabaseService.instance.client;
    if (client != null) {
      final session = client.auth.currentSession;
      if (session != null) {
        state = AuthState(
          isAuthenticated: true,
          userId: session.user.id,
          email: session.user.email,
        );
      } else {
        final localPreview =
            await LocalCacheService.instance.getPrefBool(_localPreviewPrefKey) ?? false;
        state = AuthState(
          isLocalPreview: localPreview,
          userId: localPreview ? localPreviewUserId : null,
        );
      }

      _authSub = client.auth.onAuthStateChange.listen((data) {
        final user = data.session?.user;
        if (user != null) {
          state = AuthState(
            isAuthenticated: true,
            userId: user.id,
            email: user.email,
          );
        } else if (!state.isLocalPreview) {
          state = const AuthState();
        }
      });
      return;
    }

    // Supabase not configured via --dart-define
    final localPreview =
        await LocalCacheService.instance.getPrefBool(_localPreviewPrefKey) ?? false;
    state = AuthState(
      isLocalPreview: localPreview,
      userId: localPreview ? localPreviewUserId : null,
    );
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    final client = SupabaseService.instance.client;
    if (client == null) {
      state = state.copyWith(
        errorMessage:
            'Supabase is not configured in this build. Use Local Preview Mode or configure SUPABASE_URL and SUPABASE_ANON_KEY.',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = res.user;
      if (user == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Sign-in did not return an active session.',
        );
        return false;
      }
      await LocalCacheService.instance.setPrefBool(_localPreviewPrefKey, false);
      state = AuthState(
        isAuthenticated: true,
        userId: user.id,
        email: user.email,
      );
      return true;
    } on sb.AuthException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Sign-in failed: $e',
      );
      return false;
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String username,
    required String displayName,
  }) async {
    final client = SupabaseService.instance.client;
    if (client == null) {
      state = state.copyWith(
        errorMessage:
            'Supabase is not configured in this build. Use Local Preview Mode or configure SUPABASE_URL and SUPABASE_ANON_KEY.',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final redirectUrl = kIsWeb
          ? '${Uri.base.origin}${Uri.base.path}'
          : 'io.supabase.pstracker://login-callback';
      final res = await client.auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: redirectUrl,
        data: {
          'username': username.trim(),
          'display_name': displayName.trim(),
        },
      );
      final user = res.user;
      if (res.session == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'Account created. Check your email inbox to confirm your address before signing in.',
        );
        return false;
      }
      await LocalCacheService.instance.setPrefBool(_localPreviewPrefKey, false);
      state = AuthState(
        isAuthenticated: true,
        userId: user?.id,
        email: user?.email,
      );
      return true;
    } on sb.AuthException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Registration failed: $e',
      );
      return false;
    }
  }

  Future<void> enterLocalPreviewMode() async {
    await LocalCacheService.instance.setPrefBool(_localPreviewPrefKey, true);
    state = const AuthState(
      isLocalPreview: true,
      userId: localPreviewUserId,
      email: 'local-preview@ps-tracker.app',
    );
  }

  Future<void> signOut() async {
    state = state.copyWith(isLoading: true, clearError: true);
    await LocalCacheService.instance.setPrefBool(_localPreviewPrefKey, false);
    final client = SupabaseService.instance.client;
    if (client != null && state.isAuthenticated) {
      await client.auth.signOut();
    }
    state = const AuthState();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController();
});
