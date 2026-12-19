import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/rating_display.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/lists.dart';
import '../../models/review.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';

class WrappedRecapData {
  const WrappedRecapData({
    required this.games,
    required this.platinumGames,
    required this.totalPlaytimeMinutes,
    required this.totalTrophies,
    required this.mostPlayedGames,
    required this.highestRatedGames,
    required this.topGenres,
    required this.completedGoals,
    this.goty,
  });

  final List<UserGame> games;
  final List<UserGame> platinumGames;
  final int totalPlaytimeMinutes;
  final int totalTrophies;
  final List<UserGame> mostPlayedGames;
  final List<UserGame> highestRatedGames;
  final List<MapEntry<String, int>> topGenres;
  final List<GamingGoal> completedGoals;
  final GameOfTheYear? goty;

  static DateTime? _activityDate(UserGame g) =>
      g.lastPlayedAt ?? g.completedAt ?? g.updatedAt;

  static bool _matchesReviewPeriod(
    GameReview review, {
    required int year,
    int? month,
  }) {
    if (review.reviewedAt.year != year) return false;
    if (month != null && review.reviewedAt.month != month) return false;
    return true;
  }

  static WrappedRecapData forYear(LibraryState library, int year) {
    final games = library.games.where((g) {
      final d = _activityDate(g);
      return d != null && d.year == year;
    }).toList();

    final reviewedIdsInYear = library.reviews
        .where((r) => _matchesReviewPeriod(r, year: year))
        .map((r) => r.gameId)
        .toSet();

    final completedGoals = library.goals
        .where((g) => g.isCompleted && g.completedAt?.year == year)
        .toList();

    GameOfTheYear? goty;
    for (final entry in library.gotyList) {
      if (entry.year == year) {
        goty = entry;
        break;
      }
    }

    return _buildFromSubset(
      games: games,
      completedGoals: completedGoals,
      goty: goty,
      reviewedIdsInPeriod: reviewedIdsInYear,
      year: year,
    );
  }

  static WrappedRecapData forMonth(
    LibraryState library,
    int year,
    int month,
  ) {
    final games = library.games.where((g) {
      final d = _activityDate(g);
      return d != null && d.year == year && d.month == month;
    }).toList();

    final reviewedIdsInMonth = library.reviews
        .where((r) => _matchesReviewPeriod(r, year: year, month: month))
        .map((r) => r.gameId)
        .toSet();

    final completedGoals = library.goals
        .where((g) =>
            g.isCompleted &&
            g.completedAt?.year == year &&
            g.completedAt?.month == month)
        .toList();

    return _buildFromSubset(
      games: games,
      completedGoals: completedGoals,
      reviewedIdsInPeriod: reviewedIdsInMonth,
      year: year,
      month: month,
    );
  }

  static WrappedRecapData _buildFromSubset({
    required List<UserGame> games,
    required List<GamingGoal> completedGoals,
    required Set<String> reviewedIdsInPeriod,
    required int year,
    int? month,
    GameOfTheYear? goty,
  }) {
    final sortedRecent = [...games]..sort((a, b) {
        final da = _activityDate(a) ?? DateTime(1990);
        final db = _activityDate(b) ?? DateTime(1990);
        return db.compareTo(da);
      });

    final platinumGames = sortedRecent.where((g) => g.isPlatinum).toList();
    final totalPlaytimeMinutes = games.fold<int>(
      0,
      (acc, g) => acc + (g.playtimeMinutes ?? 0),
    );
    final totalTrophies = games.fold<int>(
      0,
      (acc, g) => acc + g.totalEarnedTrophies,
    );

    final withPlaytime = games
        .where((g) => (g.playtimeMinutes ?? 0) > 0)
        .toList()
      ..sort(
        (a, b) => (b.playtimeMinutes ?? 0).compareTo(a.playtimeMinutes ?? 0),
      );

    // Strictly include ratings recorded inside the selected Wrapped period:
    // either reviewed during this period, or updated/played solely inside it.
    final rated = games.where((g) {
      if (g.numericRating == null) return false;
      if (reviewedIdsInPeriod.contains(g.gameId)) return true;
      final d = g.updatedAt ?? g.lastPlayedAt;
      if (d == null || d.year != year) return false;
      if (month != null && d.month != month) return false;
      return true;
    }).toList()
      ..sort((a, b) {
        final cmp = b.numericRating!.compareTo(a.numericRating!);
        return cmp != 0 ? cmp : a.game.title.compareTo(b.game.title);
      });

    final genreCounts = <String, int>{};
    for (final g in games) {
      for (final genre in g.game.genres) {
        if (genre.trim().isNotEmpty) {
          genreCounts[genre] = (genreCounts[genre] ?? 0) + 1;
        }
      }
    }
    final topGenres = genreCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return WrappedRecapData(
      games: sortedRecent,
      platinumGames: platinumGames,
      totalPlaytimeMinutes: totalPlaytimeMinutes,
      totalTrophies: totalTrophies,
      mostPlayedGames: withPlaytime,
      highestRatedGames: rated,
      topGenres: topGenres.take(4).toList(),
      completedGoals: completedGoals,
      goty: goty,
    );
  }
}

class WrappedScreen extends ConsumerStatefulWidget {
  const WrappedScreen({super.key});

  @override
  ConsumerState<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends ConsumerState<WrappedScreen> {
  final _captureKey = GlobalKey();
  int _modeIndex = 0; // 0 = Yearly, 1 = Monthly
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;
  bool _exporting = false;

  Future<void> _exportRecapImage() async {
    setState(() => _exporting = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary = _captureKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();
      final suffix = _modeIndex == 0
          ? '$_selectedYear'
          : '${_selectedYear}_${_selectedMonth.toString().padLeft(2, '0')}';
      final xFile = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: 'ps_tracker_wrapped_$suffix.png',
      );
      await Share.shareXFiles(
        [xFile],
        subject: _modeIndex == 0
            ? 'My $_selectedYear PlayStation Wrapped'
            : 'My ${DateFormat('MMMM y').format(DateTime(_selectedYear, _selectedMonth))} Wrapped',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not export recap image: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _stepMonth(int delta) {
    final next = DateTime(_selectedYear, _selectedMonth + delta);
    setState(() {
      _selectedYear = next.year;
      _selectedMonth = next.month;
    });
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final profileState = ref.watch(profileProvider);
    final ownerName = profileState.psnAccount?.onlineId ??
        profileState.profile?.displayName ??
        'PS Player';

    final isYearly = _modeIndex == 0;
    final recap = isYearly
        ? WrappedRecapData.forYear(library, _selectedYear)
        : WrappedRecapData.forMonth(library, _selectedYear, _selectedMonth);
    final periodTitle = isYearly
        ? '$_selectedYear Year in Review'
        : DateFormat('MMMM y').format(DateTime(_selectedYear, _selectedMonth));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gaming Wrapped'),
        actions: [
          IconButton(
            tooltip: 'Export Recap Image',
            onPressed: (_exporting || recap.games.isEmpty)
                ? null
                : _exportRecapImage,
            icon: const Icon(Icons.ios_share_rounded, size: 20),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                _WrappedModeToggle(
                  selectedIndex: _modeIndex,
                  onChanged: (i) => setState(() => _modeIndex = i),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: isYearly
                          ? _PeriodPillDropdown(
                              value: _selectedYear,
                              years: List.generate(
                                  6, (i) => DateTime.now().year - i),
                              onChanged: (y) =>
                                  setState(() => _selectedYear = y),
                            )
                          : _MonthStepper(
                              label: DateFormat('MMM y').format(
                                  DateTime(_selectedYear, _selectedMonth)),
                              onPrev: () => _stepMonth(-1),
                              onNext: () => _stepMonth(1),
                            ),
                    ),
                  ),
                ),
              ],
            ),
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
            constraints: const BoxConstraints(maxWidth: 820),
            child: recap.games.isEmpty
                ? PsEmptyState(
                    icon: Icons.auto_awesome_outlined,
                    title: 'No recorded activity for $periodTitle',
                    message: isYearly
                        ? 'Play, rate, or sync PlayStation games in $_selectedYear to unlock your annual recap.'
                        : 'No library or PSN activity was recorded in $periodTitle.',
                    actionLabel: isYearly ? 'Browse Library' : 'View Yearly',
                    onAction: isYearly
                        ? () => context.go('/library')
                        : () => setState(() => _modeIndex = 0),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RepaintBoundary(
                        key: _captureKey,
                        child: Container(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          decoration: BoxDecoration(
                            color: AppColors.bgSecondary,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                            border: Border.all(
                              color: isYearly
                                  ? AppColors.psBlue.withValues(alpha: 0.75)
                                  : AppColors.borderStrong,
                              width: 1.3,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Editorial Recap Header
                              Row(
                                children: [
                                  PsBadge(
                                    label: isYearly
                                        ? '$_selectedYear YEARLY WRAPPED'
                                        : '${DateFormat('MMM y').format(DateTime(_selectedYear, _selectedMonth)).toUpperCase()} RECAP',
                                    color: AppColors.psBlueBright,
                                    compact: true,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      ownerName,
                                      textAlign: TextAlign.right,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                periodTitle,
                                style:
                                    Theme.of(context).textTheme.headlineMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isYearly
                                    ? 'Verified PSN & recorded personal library highlights for $_selectedYear.'
                                    : 'Recorded activity and trophy progress for $periodTitle.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: AppSpacing.md),

                              // Typographic Metrics Ledger
                              _WrappedLedger(
                                gamesCount: recap.games.length,
                                platinumCount: recap.platinumGames.length,
                                trophiesCount: recap.totalTrophies,
                                playtimeMinutes: recap.totalPlaytimeMinutes,
                              ),

                              // Platinum Achievements Shelf
                              if (recap.platinumGames.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.lg),
                                _RecapSectionTitle(
                                  label: isYearly
                                      ? 'PLATINUM MILESTONES (${recap.platinumGames.length})'
                                      : 'PLATINUM ACHIEVEMENTS (${recap.platinumGames.length})',
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  height: 132,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: recap.platinumGames.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(width: 10),
                                    itemBuilder: (context, idx) {
                                      final ug = recap.platinumGames[idx];
                                      return InkWell(
                                        onTap: () => context.push(
                                          '/game/${ug.gameId}',
                                          extra: ug,
                                        ),
                                        child: SizedBox(
                                          width: 78,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              GameCoverImage(
                                                title: ug.game.title,
                                                coverUrl: ug.game.coverUrl,
                                                width: 78,
                                                height: 104,
                                                borderRadius: 6,
                                                trophyBorder:
                                                    TrophyBorderTier.platinum,
                                                isGoty: library.gotyYearFor(
                                                        ug.gameId) !=
                                                    null,
                                                gotyYear: library.gotyYearFor(
                                                    ug.gameId),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                ug.game.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: AppColors
                                                          .textPrimary,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],

                              // Most Played Games (only when playtime is recorded)
                              if (recap.mostPlayedGames.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.lg),
                                _RecapSectionTitle(
                                  label: isYearly
                                      ? 'MOST PLAYED GAMES'
                                      : 'TOP PLAYED THIS MONTH',
                                ),
                                const SizedBox(height: 6),
                                for (final ug in recap.mostPlayedGames
                                    .take(isYearly ? 3 : 1))
                                  _RecapGameRow(
                                    ug: ug,
                                    gotyYear: library.gotyYearFor(ug.gameId),
                                    trailingText: DateFormatters.formatPlaytime(
                                      ug.playtimeMinutes,
                                    ),
                                    trailingColor: AppColors.psBlueBright,
                                    onTap: () => context.push(
                                      '/game/${ug.gameId}',
                                      extra: ug,
                                    ),
                                  ),
                              ],

                              // Highest Rated Games
                              if (recap.highestRatedGames.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.lg),
                                _RecapSectionTitle(
                                  label: isYearly
                                      ? 'HIGHEST RATED ($_selectedYear)'
                                      : 'TOP RATED THIS MONTH',
                                ),
                                const SizedBox(height: 6),
                                for (final ug
                                    in recap.highestRatedGames.take(3))
                                  _RecapGameRow(
                                    ug: ug,
                                    gotyYear: library.gotyYearFor(ug.gameId),
                                    trailingBadge: RatingBadge(
                                      rating: ug.numericRating!,
                                      compact: true,
                                    ),
                                    onTap: () => context.push(
                                      '/game/${ug.gameId}',
                                      extra: ug,
                                    ),
                                  ),
                              ],

                              // Yearly Favorite Genres (only when reliable genres exist)
                              if (isYearly && recap.topGenres.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.lg),
                                const _RecapSectionTitle(
                                  label: 'FAVORITE GENRES',
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final entry in recap.topGenres)
                                      PsBadge(
                                        label: '${entry.key} (${entry.value})',
                                        color: AppColors.psBlueBright,
                                      ),
                                  ],
                                ),
                              ],

                              // Personal GOTY Highlight (Yearly)
                              if (isYearly && recap.goty != null) ...[
                                const SizedBox(height: AppSpacing.lg),
                                const _RecapSectionTitle(
                                  label: 'PERSONAL GAME OF THE YEAR',
                                ),
                                const SizedBox(height: 8),
                                PsCard(
                                  backgroundColor: AppColors.bgElevated,
                                  borderColor: const Color(0xFF28B5A1)
                                      .withValues(alpha: 0.55),
                                  onTap: () => context.push(
                                    '/game/${recap.goty!.gameId}',
                                    extra: recap.goty!.game,
                                  ),
                                  child: Row(
                                    children: [
                                      GameCoverImage(
                                        title: recap.goty!.game.title,
                                        coverUrl: recap.goty!.game.coverUrl,
                                        width: 52,
                                        height: 70,
                                        isGoty: true,
                                        gotyYear: recap.goty!.year,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              recap.goty!.game.title,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                            if (recap.goty!.notes.isNotEmpty)
                                              Text(
                                                recap.goty!.notes,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              // Completed Gaming Milestones
                              if (recap.completedGoals.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.lg),
                                const _RecapSectionTitle(
                                  label: 'GOALS ACHIEVED',
                                ),
                                const SizedBox(height: 6),
                                for (final goal in recap.completedGoals)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.check_circle_outline_rounded,
                                          size: 16,
                                          color: AppColors.success,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            goal.title,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],

                              // Monthly games timeline (Monthly view)
                              if (!isYearly) ...[
                                const SizedBox(height: AppSpacing.lg),
                                const _RecapSectionTitle(
                                  label: 'GAMES ACTIVE THIS MONTH',
                                ),
                                const SizedBox(height: 6),
                                for (final ug in recap.games)
                                  _RecapGameRow(
                                    ug: ug,
                                    gotyYear: library.gotyYearFor(ug.gameId),
                                    trailingText: '${ug.trophyProgress}%',
                                    trailingColor: ug.isPlatinum
                                        ? AppColors.platinum
                                        : AppColors.textSecondary,
                                    onTap: () => context.push(
                                      '/game/${ug.gameId}',
                                      extra: ug,
                                    ),
                                  ),
                              ],

                              const SizedBox(height: AppSpacing.md),
                              const Text(
                                'All metrics reflect recorded library entries and synced PSN data only.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      ElevatedButton.icon(
                        onPressed: _exporting ? null : _exportRecapImage,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: Text(
                          _exporting
                              ? 'Rendering PNG...'
                              : 'Export Shareable Recap Image',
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

class _WrappedModeToggle extends StatelessWidget {
  const _WrappedModeToggle({
    required this.selectedIndex,
    required this.onChanged,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModePill(
            label: 'Yearly',
            selected: selectedIndex == 0,
            onTap: () => onChanged(0),
          ),
          const SizedBox(width: 4),
          _ModePill(
            label: 'Monthly',
            selected: selectedIndex == 1,
            onTap: () => onChanged(1),
          ),
        ],
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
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
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.psBlueSubtle : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? AppColors.psBlueBright : Colors.transparent,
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

class _PeriodPillDropdown extends StatelessWidget {
  const _PeriodPillDropdown({
    required this.value,
    required this.years,
    required this.onChanged,
  });

  final int value;
  final List<int> years;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      initialValue: value,
      onSelected: onChanged,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.bgElevated,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$value',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
      itemBuilder: (_) =>
          years.map((y) => PopupMenuItem(value: y, child: Text('$y'))).toList(),
    );
  }
}

class _MonthStepper extends StatelessWidget {
  const _MonthStepper({
    required this.label,
    required this.onPrev,
    required this.onNext,
  });

  final String label;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgElevated,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onPrev,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              child: Icon(Icons.chevron_left_rounded, size: 18),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          InkWell(
            onTap: onNext,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              child: Icon(Icons.chevron_right_rounded, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

class _WrappedLedger extends StatelessWidget {
  const _WrappedLedger({
    required this.gamesCount,
    required this.platinumCount,
    required this.trophiesCount,
    required this.playtimeMinutes,
  });

  final int gamesCount;
  final int platinumCount;
  final int trophiesCount;
  final int playtimeMinutes;

  @override
  Widget build(BuildContext context) {
    final playtimeLabel = playtimeMinutes > 0
        ? DateFormatters.formatPlaytimeCompact(playtimeMinutes)
        : '—';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.border),
          bottom: BorderSide(color: AppColors.border),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 460) {
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _WrappedCell(value: '$gamesCount', label: 'Played'),
                    ),
                    Container(width: 1, height: 28, color: AppColors.border),
                    Expanded(
                      child: _WrappedCell(
                        value: '$platinumCount',
                        label: 'Platinums',
                        color: AppColors.platinum,
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: AppColors.border),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _WrappedCell(
                        value: '$trophiesCount',
                        label: 'Trophies',
                        color: AppColors.gold,
                      ),
                    ),
                    Container(width: 1, height: 28, color: AppColors.border),
                    Expanded(
                      child: _WrappedCell(
                        value: playtimeLabel,
                        label: 'Playtime',
                        color: AppColors.psBlueBright,
                      ),
                    ),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(
                child: _WrappedCell(value: '$gamesCount', label: 'Played'),
              ),
              Container(width: 1, height: 26, color: AppColors.border),
              Expanded(
                child: _WrappedCell(
                  value: '$platinumCount',
                  label: 'Platinums',
                  color: AppColors.platinum,
                ),
              ),
              Container(width: 1, height: 26, color: AppColors.border),
              Expanded(
                child: _WrappedCell(
                  value: '$trophiesCount',
                  label: 'Trophies',
                  color: AppColors.gold,
                ),
              ),
              Container(width: 1, height: 26, color: AppColors.border),
              Expanded(
                child: _WrappedCell(
                  value: playtimeLabel,
                  label: 'Playtime',
                  color: AppColors.psBlueBright,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WrappedCell extends StatelessWidget {
  const _WrappedCell({
    required this.value,
    required this.label,
    this.color,
  });

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: color ?? AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecapSectionTitle extends StatelessWidget {
  const _RecapSectionTitle({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.9,
        color: AppColors.textMuted,
      ),
    );
  }
}

class _RecapGameRow extends StatelessWidget {
  const _RecapGameRow({
    required this.ug,
    required this.onTap,
    this.gotyYear,
    this.trailingText,
    this.trailingColor,
    this.trailingBadge,
  });

  final UserGame ug;
  final int? gotyYear;
  final String? trailingText;
  final Color? trailingColor;
  final Widget? trailingBadge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            GameCoverImage(
              title: ug.game.title,
              coverUrl: ug.game.coverUrl,
              width: 44,
              height: 60,
              borderRadius: 5,
              trophyBorder: ug.trophyBorderTier,
              isGoty: gotyYear != null,
              gotyYear: gotyYear,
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
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 3),
                  GameMetaIconsRow(
                    platform: ug.platform,
                    isPlatinum: ug.isPlatinum,
                  ),
                ],
              ),
            ),
            if (trailingBadge != null) trailingBadge!,
            if (trailingText != null)
              Text(
                trailingText!,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: trailingColor ?? AppColors.textPrimary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
