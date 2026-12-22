import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/rating_display.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import 'game_duels_engine.dart';

class GameDuelsScreen extends ConsumerStatefulWidget {
  const GameDuelsScreen({super.key});

  @override
  ConsumerState<GameDuelsScreen> createState() => _GameDuelsScreenState();
}

class _GameDuelsScreenState extends ConsumerState<GameDuelsScreen> {
  final Set<String> _seenKeys = {};
  final List<DuelHistoryEntry> _history = [];
  TierRank? _filterTier;
  DuelPair? _currentPair;
  bool _sessionComplete = false;
  bool _initialized = false;
  bool _busy = false;

  int get _completedCount => _history.where((h) => !h.wasSkipped).length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _loadNextPair();
    }
  }

  void _loadNextPair() {
    if (_history.length >= GameDuelsEngine.defaultSessionLimit) {
      setState(() {
        _currentPair = null;
        _sessionComplete = true;
      });
      return;
    }

    final lib = ref.read(libraryProvider);
    final next = GameDuelsEngine.pickNextPair(
      games: lib.games,
      tierOrder: lib.tierOrder,
      seenKeys: _seenKeys,
      filterTier: _filterTier,
    );

    setState(() {
      _currentPair = next;
      _sessionComplete = next == null && _history.isNotEmpty;
    });
  }

  Future<void> _chooseWinner({
    required UserGame winner,
    required UserGame loser,
  }) async {
    final pair = _currentPair;
    if (pair == null || _busy) return;
    setState(() => _busy = true);

    final lib = ref.read(libraryProvider);
    final previousOrder = Map<String, int>.from(lib.tierOrder);
    final tierGames = lib.gamesForTier(pair.tier);
    final nextOrder = GameDuelsEngine.computeWinnerOrder(
      tierGames: tierGames,
      currentOrder: lib.tierOrder,
      winnerGameId: winner.gameId,
      loserGameId: loser.gameId,
    );

    _seenKeys.add(pair.key);
    _history.add(
      DuelHistoryEntry(
        pair: pair,
        previousOrder: previousOrder,
        wasSkipped: false,
        winnerGameId: winner.gameId,
      ),
    );

    if (nextOrder != null) {
      await ref.read(libraryProvider.notifier).applyDuelWinnerOrder(
            tier: pair.tier,
            nextOrder: nextOrder,
          );
    }

    if (mounted) {
      setState(() => _busy = false);
      _loadNextPair();
    }
  }

  void _skipCurrent() {
    final pair = _currentPair;
    if (pair == null || _busy) return;
    _seenKeys.add(pair.key);
    _history.add(
      DuelHistoryEntry(
        pair: pair,
        previousOrder: Map<String, int>.from(ref.read(libraryProvider).tierOrder),
        wasSkipped: true,
      ),
    );
    _loadNextPair();
  }

  Future<void> _undoLast() async {
    if (_history.isEmpty || _busy) return;
    setState(() => _busy = true);
    final last = _history.removeLast();
    _seenKeys.remove(last.pair.key);

    if (!last.wasSkipped) {
      await ref.read(libraryProvider.notifier).applyDuelWinnerOrder(
            tier: last.pair.tier,
            nextOrder: last.previousOrder,
          );
    }

    if (mounted) {
      setState(() {
        _busy = false;
        _sessionComplete = false;
        _currentPair = last.pair;
      });
    }
  }

  void _startNewSession() {
    setState(() {
      _history.clear();
      _sessionComplete = false;
    });
    _loadNextPair();
  }

  void _changeFilter(TierRank? tier) {
    setState(() {
      _filterTier = tier;
      _history.clear();
      _sessionComplete = false;
    });
    _loadNextPair();
  }

  @override
  Widget build(BuildContext context) {
    final progress =
        (_history.length / GameDuelsEngine.defaultSessionLimit).clamp(0.0, 1.0);
    final pair = _currentPair;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Game Duels'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Center(
              child: Text(
                '${_history.length}/${GameDuelsEngine.defaultSessionLimit}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 3,
            backgroundColor: AppColors.bgElevated,
            color: AppColors.psBlueBright,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xxl,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _TierFilterChip(
                        label: 'All Tiers',
                        selected: _filterTier == null,
                        onTap: () => _changeFilter(null),
                      ),
                      const SizedBox(width: 6),
                      for (final t in TierRank.values) ...[
                        _TierFilterChip(
                          label: t.value,
                          selected: _filterTier == t,
                          onTap: () => _changeFilter(t),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_sessionComplete)
                  _SessionCompleteCard(
                    decidedCount: _completedCount,
                    skippedCount: _history.length - _completedCount,
                    onPlayAgain: _startNewSession,
                    onOpenRankings: () => context.pop(),
                  )
                else if (pair == null)
                  PsEmptyState(
                    icon: Icons.compare_arrows_rounded,
                    title: _filterTier == null
                        ? 'No duel pairs available'
                        : 'No pairs left in ${_filterTier!.value}',
                    message: _seenKeys.isNotEmpty
                        ? 'You compared every eligible pair in this filter. Reset or switch tiers to continue.'
                        : 'Rate or rank at least two games in the same tier to order them with duels.',
                    actionLabel: _seenKeys.isNotEmpty
                        ? 'Reset Seen Pairs'
                        : 'Open Rankings',
                    onAction: _seenKeys.isNotEmpty
                        ? () {
                            _seenKeys.clear();
                            _startNewSession();
                          }
                        : () => context.pop(),
                  )
                else ...[
                  Text(
                    'Which game is better?',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${pair.tier.value} Tier • Refines order only — ratings stay unchanged',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isCompact = constraints.maxWidth < 460;
                      return AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeIn,
                        child: Row(
                          key: ValueKey(pair.key),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _DuelChoiceCard(
                                userGame: pair.left,
                                compact: isCompact,
                                disabled: _busy,
                                onPick: () => _chooseWinner(
                                  winner: pair.left,
                                  loser: pair.right,
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: isCompact ? 6 : 14,
                                vertical: isCompact ? 72 : 112,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.bgElevated,
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusSm,
                                  ),
                                  border: Border.all(
                                    color: AppColors.borderStrong,
                                  ),
                                ),
                                child: const Text(
                                  'VS',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textSecondary,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: _DuelChoiceCard(
                                userGame: pair.right,
                                compact: isCompact,
                                disabled: _busy,
                                onPick: () => _chooseWinner(
                                  winner: pair.right,
                                  loser: pair.left,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed:
                            (_history.isEmpty || _busy) ? null : _undoLast,
                        icon: const Icon(Icons.undo_rounded, size: 17),
                        label: const Text('Undo'),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _skipCurrent,
                        icon: const Icon(Icons.skip_next_rounded, size: 17),
                        label: const Text('Skip'),
                      ),
                    ],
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

class _DuelChoiceCard extends StatelessWidget {
  const _DuelChoiceCard({
    required this.userGame,
    required this.compact,
    required this.disabled,
    required this.onPick,
  });

  final UserGame userGame;
  final bool compact;
  final bool disabled;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bgSecondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: const BorderSide(color: AppColors.borderStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled ? null : onPick,
        hoverColor: AppColors.bgHover.withValues(alpha: 0.5),
        child: Padding(
          padding: EdgeInsets.all(compact ? 10 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 3 / 4,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: GameCoverImage(
                        title: userGame.game.title,
                        coverUrl: userGame.game.coverUrl,
                        fit: BoxFit.cover,
                        borderRadius: AppSpacing.radiusSm,
                        trophyBorder: userGame.trophyBorderTier,
                      ),
                    ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: PsBadge(
                        label: userGame.platform,
                        color: AppColors.textPrimary,
                        compact: true,
                        overlay: true,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: compact ? 36 : 42,
                child: Text(
                  userGame.game.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: compact ? 13 : 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (userGame.isPlatinum) ...[
                    const TrophySvgIcon(type: TrophyType.platinum, size: 16),
                    const SizedBox(width: 6),
                  ],
                  if (userGame.numericRating != null)
                    RatingBadge(rating: userGame.numericRating!, compact: true),
                  const Spacer(),
                  if (userGame.effectiveTier != null)
                    TierBadge(tier: userGame.effectiveTier!, compact: true),
                ],
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: disabled ? null : onPick,
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.symmetric(vertical: compact ? 8 : 10),
                  minimumSize: const Size(0, 36),
                ),
                child: const Text('Pick'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionCompleteCard extends StatelessWidget {
  const _SessionCompleteCard({
    required this.decidedCount,
    required this.skippedCount,
    required this.onPlayAgain,
    required this.onOpenRankings,
  });

  final int decidedCount;
  final int skippedCount;
  final VoidCallback onPlayAgain;
  final VoidCallback onOpenRankings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderStrong),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.check_circle_outline_rounded,
            size: 36,
            color: AppColors.psBlueBright,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Session complete',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            '$decidedCount duels decided · $skippedCount skipped. Manual drag-and-drop in Rankings always stays final authority.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ElevatedButton(
                onPressed: onOpenRankings,
                child: const Text('View Rankings'),
              ),
              OutlinedButton(
                onPressed: onPlayAgain,
                child: const Text('Another Session'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TierFilterChip extends StatelessWidget {
  const _TierFilterChip({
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
