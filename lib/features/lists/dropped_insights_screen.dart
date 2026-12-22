import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../services/supabase_service.dart';

class _LastTrophyInfo {
  const _LastTrophyInfo({required this.name, this.earnedAt});
  final String name;
  final DateTime? earnedAt;
}

class DroppedInsightsScreen extends ConsumerStatefulWidget {
  const DroppedInsightsScreen({super.key});

  @override
  ConsumerState<DroppedInsightsScreen> createState() =>
      _DroppedInsightsScreenState();
}

class _DroppedInsightsScreenState extends ConsumerState<DroppedInsightsScreen> {
  final Map<String, _LastTrophyInfo?> _lastTrophyCache = {};
  bool _fetchedTrophies = false;
  int _tabIndex = 0; // 0 = Needs Review, 1 = Logged Reasons

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_fetchedTrophies) {
      _fetchedTrophies = true;
      _fetchLastEarnedTrophies();
    }
  }

  Future<void> _fetchLastEarnedTrophies() async {
    final client = SupabaseService.instance.client;
    if (client == null) return;
    final candidates = ref
        .read(libraryProvider)
        .games
        .where((g) => g.isDropInsightCandidate)
        .toList();
    if (candidates.isEmpty) return;

    final gameIds = candidates.map((c) => c.gameId).toList();
    try {
      final rows = await client
          .from('user_trophies')
          .select('game_id, earned_at, game_trophies(name)')
          .inFilter('game_id', gameIds)
          .eq('earned', true)
          .order('earned_at', ascending: false);

      final found = <String, _LastTrophyInfo>{};
      for (final raw in (rows as List<dynamic>)) {
        final m = raw as Map<String, dynamic>;
        final gid = m['game_id']?.toString();
        if (gid == null || found.containsKey(gid)) continue;
        final nested = m['game_trophies'] as Map<String, dynamic>?;
        final name = nested?['name']?.toString();
        if (name != null && name.isNotEmpty) {
          found[gid] = _LastTrophyInfo(
            name: name,
            earnedAt: m['earned_at'] != null
                ? DateTime.tryParse(m['earned_at'].toString())
                : null,
          );
        }
      }
      if (mounted && found.isNotEmpty) {
        setState(() => _lastTrophyCache.addAll(found));
      }
    } catch (_) {
      // Fallback honestly to last_played_at + "Last trophy date unavailable".
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final prompts = library.games
        .where((g) => g.shouldShowDropPrompt)
        .toList()
      ..sort((a, b) => (a.lastPlayedAt ?? DateTime(1990))
          .compareTo(b.lastPlayedAt ?? DateTime(1990)));
    final logged = library.games
        .where((g) => g.parsedDropReason != null)
        .toList()
      ..sort((a, b) => (b.updatedAt ?? DateTime(1990))
          .compareTo(a.updatedAt ?? DateTime(1990)));

    final reasonCounts = <DropReason, int>{
      for (final r in DropReason.values)
        r: logged.where((g) => g.parsedDropReason == r).length,
    };
    final totalLogged = logged.length;

    return Scaffold(
      appBar: AppBar(title: const Text('Where Did You Drop It?')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xxl,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (totalLogged > 0) ...[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.bgSecondary,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'COMMON REASONS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final r in DropReason.values) ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 86,
                                  child: Text(
                                    r.label,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(2),
                                    child: LinearProgressIndicator(
                                      value: totalLogged == 0
                                          ? 0
                                          : (reasonCounts[r] ?? 0) /
                                              totalLogged,
                                      minHeight: 6,
                                      backgroundColor: AppColors.bgElevated,
                                      color: AppColors.psBlueBright,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 24,
                                  child: Text(
                                    '${reasonCounts[r] ?? 0}',
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                Row(
                  children: [
                    _FilterTab(
                      label: 'Needs Review (${prompts.length})',
                      selected: _tabIndex == 0,
                      onTap: () => setState(() => _tabIndex = 0),
                    ),
                    const SizedBox(width: 8),
                    _FilterTab(
                      label: 'Logged (${logged.length})',
                      selected: _tabIndex == 1,
                      onTap: () => setState(() => _tabIndex = 1),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (_tabIndex == 0)
                  prompts.isEmpty
                      ? const PsEmptyState(
                          icon: Icons.check_circle_outline_rounded,
                          title: 'All caught up',
                          message:
                              'No started, unfinished games have been inactive for 30+ days without a reason or dismissal.',
                        )
                      : Column(
                          children: [
                            for (final ug in prompts) ...[
                              _DropPromptCard(
                                ug: ug,
                                lastTrophy: _lastTrophyCache[ug.gameId],
                                onSelectReason: (r) => ref
                                    .read(libraryProvider.notifier)
                                    .saveDropReason(
                                      userGame: ug,
                                      reason: r.value,
                                    ),
                                onDismiss: () => ref
                                    .read(libraryProvider.notifier)
                                    .saveDropReason(
                                      userGame: ug,
                                      reason: null,
                                      dismissPrompt: true,
                                    ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                          ],
                        )
                else
                  logged.isEmpty
                      ? const PsEmptyState(
                          icon: Icons.insights_outlined,
                          title: 'No reasons logged yet',
                          message:
                              'Pick why you paused or dropped a game to spot patterns over time.',
                        )
                      : Column(
                          children: [
                            for (final ug in logged) ...[
                              _DropPromptCard(
                                ug: ug,
                                lastTrophy: _lastTrophyCache[ug.gameId],
                                onSelectReason: (r) => ref
                                    .read(libraryProvider.notifier)
                                    .saveDropReason(
                                      userGame: ug,
                                      reason: r.value,
                                    ),
                                onDismiss: null,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                          ],
                        ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DropPromptCard extends StatelessWidget {
  const _DropPromptCard({
    required this.ug,
    required this.lastTrophy,
    required this.onSelectReason,
    required this.onDismiss,
  });

  final UserGame ug;
  final _LastTrophyInfo? lastTrophy;
  final ValueChanged<DropReason> onSelectReason;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final daysInactive = ug.lastPlayedAt != null
        ? DateTime.now().difference(ug.lastPlayedAt!).inDays
        : null;
    final trophyLine = lastTrophy != null
        ? 'Last trophy: ${lastTrophy!.name}'
            '${lastTrophy!.earnedAt != null ? ' (${DateFormatters.shortDate(lastTrophy!.earnedAt)})' : ''}'
        : 'Last trophy date unavailable';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => context.push('/game/${ug.gameId}', extra: ug),
                child: GameCoverImage(
                  title: ug.game.title,
                  coverUrl: ug.game.coverUrl,
                  width: 52,
                  height: 70,
                  borderRadius: AppSpacing.radiusSm,
                  trophyBorder: ug.trophyBorderTier,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ug.game.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${ug.trophyProgress}% progress'
                      '${daysInactive != null ? ' · Last played ${DateFormatters.shortDate(ug.lastPlayedAt)} (${daysInactive}d ago)' : ''}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      trophyLine,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (onDismiss != null)
                IconButton(
                  tooltip: 'Dismiss prompt',
                  onPressed: onDismiss,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final reason in DropReason.values)
                ChoiceChip(
                  label: Text(reason.label),
                  selected: ug.parsedDropReason == reason,
                  onSelected: (_) => onSelectReason(reason),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterTab extends StatelessWidget {
  const _FilterTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.psBlueSubtle : AppColors.bgSecondary,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: Border.all(
            color: selected ? AppColors.psBlueBright : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
