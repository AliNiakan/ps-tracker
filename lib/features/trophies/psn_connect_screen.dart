import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../features/auth/auth_controller.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/psn_service.dart';

class PsnConnectScreen extends ConsumerStatefulWidget {
  const PsnConnectScreen({super.key});

  @override
  ConsumerState<PsnConnectScreen> createState() => _PsnConnectScreenState();
}

class _PsnConnectScreenState extends ConsumerState<PsnConnectScreen> {
  final _quickFormKey = GlobalKey<FormState>();
  final _advancedFormKey = GlobalKey<FormState>();
  final _quickOnlineIdCtrl = TextEditingController();
  final _npssoCtrl = TextEditingController();
  final _advOnlineIdCtrl = TextEditingController();

  bool _busy = false;
  PsnSyncResult? _lastResult;

  @override
  void dispose() {
    _quickOnlineIdCtrl.dispose();
    _npssoCtrl.dispose();
    _advOnlineIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _connectQuick() async {
    if (!(_quickFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _lastResult = null;
    });
    final res = await ref
        .read(profileProvider.notifier)
        .connectByOnlineId(_quickOnlineIdCtrl.text);
    if (res.success) {
      await ref.read(libraryProvider.notifier).load();
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _lastResult = res;
      });
    }
  }

  Future<void> _verifyOwnership() async {
    setState(() {
      _busy = true;
      _lastResult = null;
    });
    final res = await ref.read(profileProvider.notifier).verifyAboutMe();
    if (res.success) {
      await ref.read(libraryProvider.notifier).load();
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _lastResult = res;
      });
    }
  }

  Future<void> _connectAdvanced() async {
    if (!(_advancedFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _lastResult = null;
    });
    final res = await ref.read(profileProvider.notifier).connectPsn(
          npsso: _npssoCtrl.text,
          onlineIdHint: _advOnlineIdCtrl.text,
        );
    if (res.success) {
      await ref.read(libraryProvider.notifier).load();
      _npssoCtrl.clear();
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _lastResult = res;
      });
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _busy = true;
      _lastResult = null;
    });
    final res = await ref.read(profileProvider.notifier).refreshPsn();
    if (res.success) {
      await ref.read(libraryProvider.notifier).load();
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _lastResult = res;
      });
    }
  }

  Future<void> _disconnect() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Disconnect PSN Account?'),
        content: const Text(
          'This removes your PSN link and server credentials. Your ratings, reviews, and manual library entries will remain intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _busy = true);
    final res = await ref.read(profileProvider.notifier).disconnectPsn();
    if (mounted) {
      setState(() {
        _busy = false;
        _lastResult = res;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final profileState = ref.watch(profileProvider);
    final psn = profileState.psnAccount;
    final psnService = PsnService();
    final backendReady = psnService.isBackendAvailable;
    final verifyCode = auth.userId != null
        ? psnService.verificationCodeForUser(auth.userId!)
        : 'PST-VERIFY';

    return Scaffold(
      appBar: AppBar(title: const Text('PlayStation Account')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (profileState.errorMessage != null) ...[
                  PsCard(
                    borderColor: AppColors.error.withValues(alpha: 0.5),
                    child: Text(
                      profileState.errorMessage!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (!backendReady) ...[
                  PsCard(
                    borderColor: AppColors.warning.withValues(alpha: 0.5),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PsBadge(
                          label: 'Supabase Not Connected',
                          color: AppColors.warning,
                          icon: Icons.cloud_off_rounded,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Sign in with a configured Supabase account and deployed psn-sync Edge Function to sync PlayStation profiles and trophies.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (psn != null) ...[
                  PsCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: AppColors.psBlueSubtle,
                              backgroundImage: psn.avatarUrl != null
                                  ? NetworkImage(psn.avatarUrl!)
                                  : null,
                              child: psn.avatarUrl == null
                                  ? const Icon(Icons.person_rounded,
                                      color: AppColors.psBlueBright)
                                  : null,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        psn.onlineId,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                      const SizedBox(width: 8),
                                      PsBadge(
                                        label: psn.isVerified
                                            ? 'PSN Verified'
                                            : 'Public Lookup',
                                        color: psn.isVerified
                                            ? AppColors.psBlueBright
                                            : AppColors.textSecondary,
                                        icon: psn.isVerified
                                            ? Icons.verified_rounded
                                            : Icons.public_rounded,
                                        compact: true,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Trophy Level ${psn.trophyLevel} (${psn.trophyProgress}%) • Synced ${DateFormatters.relativeTime(psn.lastSyncedAt)}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TrophyCountsRow(
                          platinum: psn.platinumCount,
                          gold: psn.goldCount,
                          silver: psn.silverCount,
                          bronze: psn.bronzeCount,
                        ),
                        if (!psn.isVerified) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.bgElevated,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Optional: Verify Account Ownership',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Add "$verifyCode" anywhere in your PlayStation "About Me" bio temporarily, then tap Verify Ownership (you can remove it afterward).',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        await Clipboard.setData(
                                          ClipboardData(text: verifyCode),
                                        );
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                  'Copied $verifyCode to clipboard'),
                                            ),
                                          );
                                        }
                                      },
                                      icon: const Icon(Icons.copy_rounded,
                                          size: 16),
                                      label: Text('Copy $verifyCode'),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed:
                                          _busy ? null : _verifyOwnership,
                                      icon: const Icon(Icons.verified_outlined,
                                          size: 16),
                                      label: const Text('Verify Ownership'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (psn.syncError != null &&
                            psn.syncError!.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Note: ${psn.syncError}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.warning,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              onPressed: _busy ? null : _refresh,
                              icon: const Icon(Icons.sync_rounded, size: 18),
                              label: const Text('Refresh PSN Data'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _disconnect,
                              icon: const Icon(Icons.link_off_rounded, size: 18),
                              label: const Text('Disconnect'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],

                // Primary 1-Step Quick Connect
                PsCard(
                  borderColor: AppColors.psBlue.withValues(alpha: 0.45),
                  child: Form(
                    key: _quickFormKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.sports_esports_rounded,
                                color: AppColors.psBlueBright, size: 22),
                            const SizedBox(width: 8),
                            Text(
                              psn == null
                                  ? 'Connect with Your PSN Online ID'
                                  : 'Switch Connected PSN Online ID',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Enter your PlayStation Online ID (Gamertag) to import your avatar, trophy level, and public trophy list. No PlayStation password required.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _quickOnlineIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'PSN Online ID',
                            hintText: 'e.g. AliNiakan',
                            prefixIcon: Icon(Icons.alternate_email_rounded),
                          ),
                          validator: (v) => Validators.requiredField(v,
                              label: 'PSN Online ID'),
                        ),
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerRight,
                          child: ElevatedButton.icon(
                            onPressed:
                                (_busy || !backendReady) ? null : _connectQuick,
                            icon: _busy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.link_rounded, size: 18),
                            label: Text(_busy
                                ? 'Syncing...'
                                : 'Connect & Import Trophies'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (_lastResult != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  PsCard(
                    borderColor: (_lastResult!.success
                            ? AppColors.success
                            : AppColors.error)
                        .withValues(alpha: 0.5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _lastResult!.message,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _lastResult!.success
                                ? AppColors.success
                                : AppColors.error,
                          ),
                        ),
                        if (_lastResult!.syncedGames > 0)
                          Text(
                            'Synced ${_lastResult!.syncedGames} PlayStation titles.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        for (final w in _lastResult!.warnings)
                          Text(
                            '• $w',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.warning,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.md),
                PsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Automatic Sync Preferences',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable scheduled PSN refresh'),
                        subtitle: const Text(
                          'Refresh trophy progress when opening PS Tracker after the selected interval.',
                        ),
                        value: profileState.autoSyncPsn,
                        onChanged: (v) => ref
                            .read(profileProvider.notifier)
                            .updateSyncPreferences(
                              autoSyncPsn: v,
                              syncIntervalHours: profileState.syncIntervalHours,
                            ),
                      ),
                      DropdownButtonFormField<int>(
                        value: profileState.syncIntervalHours,
                        decoration:
                            const InputDecoration(labelText: 'Sync Interval'),
                        items: const [
                          DropdownMenuItem(value: 6, child: Text('Every 6 hours')),
                          DropdownMenuItem(
                              value: 12, child: Text('Every 12 hours')),
                          DropdownMenuItem(
                              value: 24, child: Text('Every 24 hours')),
                          DropdownMenuItem(
                              value: 72, child: Text('Every 3 days')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            ref
                                .read(profileProvider.notifier)
                                .updateSyncPreferences(
                                  autoSyncPsn: profileState.autoSyncPsn,
                                  syncIntervalHours: v,
                                );
                          }
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.md),
                // Collapsible Advanced NPSSO Sync for Private Accounts
                PsCard(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    title: const Text(
                      'Advanced: Private Profile NPSSO Sync',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Only needed if your PlayStation privacy settings hide trophies from public lookup.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: [
                      const Text(
                        '1. Sign into playstation.com in your browser.\n'
                        '2. Open https://ca.account.sony.com/api/v1/ssocookie and copy the 64-character npsso value.\n'
                        '3. Paste below (stored strictly server-side).',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Form(
                        key: _advancedFormKey,
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _advOnlineIdCtrl,
                              decoration: const InputDecoration(
                                labelText: 'PSN Online ID (optional)',
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              controller: _npssoCtrl,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'NPSSO Token',
                              ),
                              validator: (v) {
                                final req = Validators.requiredField(v,
                                    label: 'NPSSO token');
                                if (req != null) return req;
                                if (v!.trim().length < 20) {
                                  return 'NPSSO token appears too short';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton(
                                onPressed: (_busy || !backendReady)
                                    ? null
                                    : _connectAdvanced,
                                child: const Text('Connect with NPSSO'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
