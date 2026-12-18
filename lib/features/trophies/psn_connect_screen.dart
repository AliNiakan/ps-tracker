import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/psn_service.dart';

class PsnConnectScreen extends ConsumerStatefulWidget {
  const PsnConnectScreen({super.key});

  @override
  ConsumerState<PsnConnectScreen> createState() => _PsnConnectScreenState();
}

class _PsnConnectScreenState extends ConsumerState<PsnConnectScreen> {
  final _formKey = GlobalKey<FormState>();
  final _npssoCtrl = TextEditingController();
  final _onlineIdCtrl = TextEditingController();
  bool _busy = false;
  PsnSyncResult? _lastResult;

  @override
  void dispose() {
    _npssoCtrl.dispose();
    _onlineIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _lastResult = null;
    });
    final res = await ref.read(profileProvider.notifier).connectPsn(
          npsso: _npssoCtrl.text,
          onlineIdHint: _onlineIdCtrl.text,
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
          'This removes your PSN session credentials from the server. Your ratings, reviews, and manual library entries will remain intact.',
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
    final profileState = ref.watch(profileProvider);
    final psn = profileState.psnAccount;
    final backendReady = PsnService().isBackendAvailable;

    return Scaffold(
      appBar: AppBar(title: const Text('PlayStation Network Integration')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PsCard(
                  borderColor: AppColors.psBlue.withValues(alpha: 0.45),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.security_rounded,
                              color: AppColors.psBlueBright, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'Security & Official API Notice',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text(
                        '• PS Tracker NEVER asks for your PlayStation password.\n'
                        '• PSN relies on unofficial Sony endpoints via the psn-api Edge Function. Tokens are exchanged and stored strictly server-side in Supabase (never in client code).\n'
                        '• PlayStation privacy settings control whether profile details, playtime, or trophies can be accessed. Unsupported or restricted fields are never fabricated.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (!backendReady)
                  PsCard(
                    borderColor: AppColors.warning.withValues(alpha: 0.5),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PsBadge(
                          label: 'Edge Function Not Configured',
                          color: AppColors.warning,
                          icon: Icons.cloud_off_rounded,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Configure SUPABASE_URL and SUPABASE_ANON_KEY and deploy supabase/functions/psn-sync on Supabase Free Tier to enable live PSN sync.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (psn != null) ...[
                  const SizedBox(height: AppSpacing.md),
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
                                      VerificationSourceBadge(
                                        isPsnVerified: psn.isVerified,
                                        compact: true,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Trophy Level ${psn.trophyLevel} (${psn.trophyProgress}%) • Last synced ${DateFormatters.relativeTime(psn.lastSyncedAt)}',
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
                ],
                const SizedBox(height: AppSpacing.md),
                PsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        psn == null
                            ? 'Connect PlayStation Account'
                            : 'Reconnect / Update NPSSO Token',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '1. Sign into playstation.com in your browser.\n'
                        '2. Visit https://ca.account.sony.com/api/v1/ssocookie while signed in to obtain your temporary 64-character npsso code.\n'
                        '3. Paste the NPSSO code below; the server exchanges it immediately and discards the raw code.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _onlineIdCtrl,
                              decoration: const InputDecoration(
                                labelText: 'PSN Online ID (optional hint)',
                                hintText: 'e.g. YourPSNID',
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _npssoCtrl,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'NPSSO Session Code',
                                hintText: '64-character token from ca.account.sony.com',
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
                            const SizedBox(height: 14),
                            Align(
                              alignment: Alignment.centerRight,
                              child: ElevatedButton.icon(
                                onPressed: (_busy || !backendReady)
                                    ? null
                                    : _connect,
                                icon: _busy
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.link_rounded, size: 18),
                                label: Text(
                                    _busy ? 'Syncing...' : 'Connect & Sync'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
