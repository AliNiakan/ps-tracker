import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../features/auth/auth_controller.dart';
import '../models/profile.dart';
import '../services/local_cache_service.dart';
import '../services/psn_service.dart';
import '../services/supabase_service.dart';

class ProfileState extends Equatable {
  const ProfileState({
    this.isLoading = false,
    this.profile,
    this.privacy,
    this.psnAccount,
    this.autoSyncPsn = false,
    this.syncIntervalHours = 12,
    this.errorMessage,
  });

  final bool isLoading;
  final UserProfile? profile;
  final PrivacySettings? privacy;
  final ConnectedPsnAccount? psnAccount;
  final bool autoSyncPsn;
  final int syncIntervalHours;
  final String? errorMessage;

  ProfileState copyWith({
    bool? isLoading,
    UserProfile? profile,
    PrivacySettings? privacy,
    ConnectedPsnAccount? psnAccount,
    bool clearPsnAccount = false,
    bool? autoSyncPsn,
    int? syncIntervalHours,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ProfileState(
      isLoading: isLoading ?? this.isLoading,
      profile: profile ?? this.profile,
      privacy: privacy ?? this.privacy,
      psnAccount: clearPsnAccount ? null : (psnAccount ?? this.psnAccount),
      autoSyncPsn: autoSyncPsn ?? this.autoSyncPsn,
      syncIntervalHours: syncIntervalHours ?? this.syncIntervalHours,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        isLoading,
        profile,
        privacy,
        psnAccount,
        autoSyncPsn,
        syncIntervalHours,
        errorMessage,
      ];
}

class ProfileController extends StateNotifier<ProfileState> {
  ProfileController(this._auth) : super(const ProfileState(isLoading: true)) {
    if (_auth.isSignedIn) {
      load();
    } else {
      state = const ProfileState();
    }
  }

  final AuthState _auth;
  final _cache = LocalCacheService.instance;
  final _psnService = PsnService();
  Future<void>? _loadInFlight;

  String get _uid => _auth.userId ?? AuthController.localPreviewUserId;
  String get _cacheKey => 'profile_bundle_$_uid';

  Future<void> load() {
    return _loadInFlight ??= _performLoad().whenComplete(() {
      _loadInFlight = null;
    });
  }

  Future<void> _performLoad() async {
    state = state.copyWith(isLoading: state.profile == null, clearError: true);

    final cached = await _cache.readJson(_cacheKey);
    if (!mounted) return;
    if (cached is Map<String, dynamic>) {
      state = state.copyWith(
        isLoading: false,
        profile: cached['profile'] is Map<String, dynamic>
            ? UserProfile.fromJson(cached['profile'] as Map<String, dynamic>)
            : _defaultProfile(),
        privacy: cached['privacy'] is Map<String, dynamic>
            ? PrivacySettings.fromJson(cached['privacy'] as Map<String, dynamic>)
            : PrivacySettings(userId: _uid),
        psnAccount: cached['psn'] is Map<String, dynamic>
            ? ConnectedPsnAccount.fromJson(cached['psn'] as Map<String, dynamic>)
            : null,
        autoSyncPsn: cached['auto_sync_psn'] == true,
        syncIntervalHours: (cached['sync_interval_hours'] as num?)?.toInt() ?? 12,
      );
    }

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      try {
        final profRes = await client
            .from('profiles')
            .select()
            .eq('id', _uid)
            .maybeSingle();
        final privRes = await client
            .from('privacy_settings')
            .select()
            .eq('user_id', _uid)
            .maybeSingle();
        final psnRes = await client
            .from('connected_accounts')
            .select()
            .eq('user_id', _uid)
            .eq('provider', 'psn')
            .maybeSingle();
        final prefsRes = await client
            .from('user_preferences')
            .select()
            .eq('user_id', _uid)
            .maybeSingle();

        final profile = profRes != null
            ? UserProfile.fromJson(profRes)
            : _defaultProfile();
        if (profRes == null) {
          await client.from('profiles').upsert(profile.toJson());
        }
        final privacy = privRes != null
            ? PrivacySettings.fromJson(privRes)
            : PrivacySettings(userId: _uid);
        if (privRes == null) {
          await client.from('privacy_settings').upsert(privacy.toJson());
        }
        if (prefsRes == null) {
          await client.from('user_preferences').upsert({'user_id': _uid});
        }
        final psn = psnRes != null ? ConnectedPsnAccount.fromJson(psnRes) : null;
        final autoSync = prefsRes?['auto_sync_psn'] == true;
        final interval = (prefsRes?['sync_interval_hours'] as num?)?.toInt() ?? 12;

        if (!mounted) return;
        state = ProfileState(
          isLoading: false,
          profile: profile,
          privacy: privacy,
          psnAccount: psn,
          autoSyncPsn: autoSync,
          syncIntervalHours: interval,
        );
        await _persistCache();
        return;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          profile: state.profile ?? _defaultProfile(),
          privacy: state.privacy ?? PrivacySettings(userId: _uid),
          errorMessage: 'Loaded cached profile (cloud sync error: $e)',
        );
        return;
      }
    }

    // Local Device Mode
    state = state.copyWith(
      isLoading: false,
      profile: state.profile ?? _defaultProfile(),
      privacy: state.privacy ?? PrivacySettings(userId: _uid),
    );
    await _persistCache();
  }

  UserProfile _defaultProfile() {
    final prefix = (_auth.email ?? 'player').split('@').first;
    return UserProfile(
      id: _uid,
      username: prefix.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_'),
      displayName: prefix.isEmpty ? 'PS Player' : prefix,
      favoriteGenre: 'Action RPG',
    );
  }

  Future<void> _persistCache() async {
    await _cache.writeJson(_cacheKey, {
      if (state.profile != null) 'profile': state.profile!.toJson(),
      if (state.privacy != null) 'privacy': state.privacy!.toJson(),
      if (state.psnAccount != null) 'psn': state.psnAccount!.toJson(),
      'auto_sync_psn': state.autoSyncPsn,
      'sync_interval_hours': state.syncIntervalHours,
    });
  }

  Future<void> updateProfile(UserProfile updated) async {
    state = state.copyWith(profile: updated);
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('profiles').upsert(updated.toJson());
    }
  }

  Future<void> updatePrivacy(PrivacySettings updated) async {
    state = state.copyWith(privacy: updated);
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('privacy_settings').upsert(updated.toJson());
    }
  }

  Future<void> updateSyncPreferences({
    required bool autoSyncPsn,
    required int syncIntervalHours,
  }) async {
    state = state.copyWith(
      autoSyncPsn: autoSyncPsn,
      syncIntervalHours: syncIntervalHours,
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('user_preferences').upsert({
        'user_id': _uid,
        'auto_sync_psn': autoSyncPsn,
        'sync_interval_hours': syncIntervalHours,
      });
    }
  }

  Future<PsnSyncResult> connectByOnlineId(String onlineId) async {
    final result = await _psnService.connectByOnlineId(onlineId);
    if (result.success) {
      await load();
    }
    return result;
  }

  Future<PsnSyncResult> verifyAboutMe() async {
    final result = await _psnService.verifyAboutMe(
      onlineId: state.psnAccount?.onlineId,
    );
    if (result.success) {
      await load();
    }
    return result;
  }

  Future<PsnSyncResult> connectPsn({
    required String npsso,
    String? onlineIdHint,
  }) async {
    final result = await _psnService.connectWithNpsso(
      npsso: npsso,
      onlineIdHint: onlineIdHint,
    );
    if (result.success) {
      await load();
    }
    return result;
  }

  Future<PsnSyncResult> refreshPsn() async {
    final result = await _psnService.refreshSync(
      onlineIdHint: state.psnAccount?.onlineId,
    );
    if (result.success) {
      await load();
    }
    return result;
  }

  Future<PsnSyncResult> disconnectPsn() async {
    final result = await _psnService.disconnect();
    if (result.success) {
      state = state.copyWith(clearPsnAccount: true);
      await _persistCache();
    }
    return result;
  }
}

final profileProvider =
    StateNotifierProvider<ProfileController, ProfileState>((ref) {
  final auth = ref.watch(authControllerProvider);
  return ProfileController(auth);
});
