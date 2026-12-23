import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../models/upcoming_game.dart';
import '../../services/metascore_predictions_service.dart';
import '../../services/upcoming_games_service.dart';

enum _UpcomingFilter {
  all('All'),
  open('Predictions Open'),
  scored('Metascore Available'),
  tba('TBA');

  const _UpcomingFilter(this.label);
  final String label;
}

class UpcomingGamesScreen extends StatefulWidget {
  const UpcomingGamesScreen({
    super.key,
    this.dataSource,
    this.predictionsRepository,
  });

  final UpcomingGamesDataSource? dataSource;
  final MetascorePredictionsRepository? predictionsRepository;

  @override
  State<UpcomingGamesScreen> createState() => _UpcomingGamesScreenState();
}

class _UpcomingGamesScreenState extends State<UpcomingGamesScreen>
    with SingleTickerProviderStateMixin {
  late final UpcomingGamesDataSource _dataSource;
  late final MetascorePredictionsRepository _predictionsRepo;
  late final TabController _tabController;

  _UpcomingFilter _filter = _UpcomingFilter.all;
  bool _loading = true;
  bool _loadingLeaderboard = false;
  String? _error;
  UpcomingGamesResult? _result;
  Map<String, MetascorePrediction> _myPredictions = const {};
  Map<String, CommunityGameSummary> _communitySummaries = const {};
  List<LeaderboardEntry> _leaderboard = const [];
  int? _leaderboardPeriodDays;

  @override
  void initState() {
    super.initState();
    _dataSource = widget.dataSource ?? RawgEdgeUpcomingDataSource();
    _predictionsRepo = widget.predictionsRepository ??
        const SupabaseMetascorePredictionsRepository();
    _tabController = TabController(length: 2, vsync: this);
    _load();
    _loadLeaderboard();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        _dataSource.fetchUpcoming(),
        _predictionsRepo.fetchMyPredictions(),
        _predictionsRepo.fetchCommunitySummaries(),
      ]);
      if (!mounted) return;
      setState(() {
        _result = results[0] as UpcomingGamesResult;
        _myPredictions = results[1] as Map<String, MetascorePrediction>;
        _communitySummaries = results[2] as Map<String, CommunityGameSummary>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load upcoming games: $e';
        _loading = false;
      });
    }
  }

  Future<void> _loadLeaderboard({int? periodDays}) async {
    setState(() {
      _leaderboardPeriodDays = periodDays;
      _loadingLeaderboard = true;
    });
    try {
      final rows = await _predictionsRepo.fetchLeaderboard(
        periodDays: periodDays,
      );
      if (!mounted) return;
      setState(() {
        _leaderboard = rows;
        _loadingLeaderboard = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingLeaderboard = false);
    }
  }

  List<UpcomingGame> _applyFilter(List<UpcomingGame> games) {
    return switch (_filter) {
      _UpcomingFilter.all => games,
      _UpcomingFilter.open =>
        games.where((g) => g.arePredictionsOpen).toList(),
      _UpcomingFilter.scored =>
        games.where((g) => g.actualMetascore != null).toList(),
      _UpcomingFilter.tba =>
        games.where((g) => g.releaseDateKind == ReleaseDateKind.tba).toList(),
    };
  }

  Color _statusColor(PredictionStatus status) => switch (status) {
        PredictionStatus.open => AppColors.psBlueBright,
        PredictionStatus.metascoreAvailable => AppColors.success,
        PredictionStatus.closed => AppColors.textMuted,
      };

  static Color _scoreColor(num score) {
    if (score >= 75) return AppColors.success;
    if (score >= 50) return const Color(0xFFD99A26);
    return AppColors.error;
  }

  Future<void> _openPredictionSheet(UpcomingGame game) async {
    final existing = _myPredictions[game.id];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => _PredictionSheet(
        game: game,
        initialPrediction: existing,
        repository: _predictionsRepo,
        statusColor: _statusColor(game.predictionStatus),
        onSaved: (pred) {
          if (!mounted) return;
          setState(() {
            _myPredictions = {
              ..._myPredictions,
              game.id: pred,
            };
          });
          _predictionsRepo.fetchCommunitySummaries().then((summaries) {
            if (mounted) {
              setState(() => _communitySummaries = summaries);
            }
          });
        },
        onDeleted: () {
          if (!mounted) return;
          final copy = Map<String, MetascorePrediction>.from(_myPredictions);
          copy.remove(game.id);
          setState(() => _myPredictions = copy);
          _predictionsRepo.fetchCommunitySummaries().then((summaries) {
            if (mounted) {
              setState(() => _communitySummaries = summaries);
            }
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _result?.games ?? const <UpcomingGame>[];
    final filtered = _applyFilter(all);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Upcoming Games'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : () {
              _load();
              _loadLeaderboard(periodDays: _leaderboardPeriodDays);
            },
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Upcoming'),
            Tab(text: 'Leaderboard'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildUpcomingTab(all, filtered),
          _buildLeaderboardTab(),
        ],
      ),
    );
  }

  Widget _buildUpcomingTab(
    List<UpcomingGame> all,
    List<UpcomingGame> filtered,
  ) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in _UpcomingFilter.values) ...[
                          ChoiceChip(
                            label: Text(f.label),
                            selected: _filter == f,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  if (_result != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Flexible(
                          child: PsBadge(
                            label: 'Source: ${_result!.sourceLabel}',
                            color: _result!.note == null
                                ? AppColors.psBlueBright
                                : AppColors.textSecondary,
                            compact: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _result!.note ??
                                'Predict the critics\' Metascore (0–100). Locks once verified.',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: PsGridSkeleton(),
                )
              : _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: PsErrorState(
                        message: _error!,
                        onRetry: _load,
                      ),
                    )
                  : filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: PsEmptyState(
                            icon: Icons.event_outlined,
                            title: all.isEmpty
                                ? 'No upcoming releases loaded yet'
                                : 'No games match this filter',
                            message: _result?.note ??
                                'Try another filter or refresh after configuring the RAWG Edge Function secret.',
                            actionLabel: all.isEmpty ? 'Retry' : 'Show All',
                            onAction: all.isEmpty
                                ? _load
                                : () => setState(
                                      () => _filter = _UpcomingFilter.all,
                                    ),
                          ),
                        )
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: AppSpacing.maxContentWidth,
                            ),
                            child: GridView.builder(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              cacheExtent: 500,
                              itemCount: filtered.length,
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 230,
                                mainAxisSpacing: AppSpacing.md,
                                crossAxisSpacing: AppSpacing.md,
                                childAspectRatio: 0.59,
                              ),
                              itemBuilder: (context, index) {
                                final game = filtered[index];
                                final myPred = _myPredictions[game.id];
                                final summary = _communitySummaries[game.id];
                                return _UpcomingGameCard(
                                  game: game,
                                  statusColor:
                                      _statusColor(game.predictionStatus),
                                  myPrediction: myPred,
                                  communitySummary: summary,
                                  onTap: () => _openPredictionSheet(game),
                                );
                              },
                            ),
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildLeaderboardTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final option in const <(String, int?)>[
                      ('All Time', null),
                      ('30 Days', 30),
                      ('This Year', 365),
                    ]) ...[
                      ChoiceChip(
                        label: Text(option.$1),
                        selected: _leaderboardPeriodDays == option.$2,
                        onSelected: (_) =>
                            _loadLeaderboard(periodDays: option.$2),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: _loadingLeaderboard
              ? const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: PsGridSkeleton(itemCount: 4),
                )
              : _leaderboard.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: PsEmptyState(
                        icon: Icons.leaderboard_outlined,
                        title: 'No completed predictions yet',
                        message:
                            'Once games receive a verified Metacritic critic score, predictors with at least 3 completed results are ranked by lowest average error.',
                      ),
                    )
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: _leaderboard.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final entry = _leaderboard[index];
                            final qualifiedRank = entry.qualified
                                ? _leaderboard
                                        .where((e) => e.qualified)
                                        .toList()
                                        .indexOf(entry) +
                                    1
                                : null;
                            return _LeaderboardRow(
                              entry: entry,
                              rank: qualifiedRank,
                            );
                          },
                        ),
                      ),
                    ),
        ),
      ],
    );
  }
}

class _UpcomingGameCard extends StatelessWidget {
  const _UpcomingGameCard({
    required this.game,
    required this.statusColor,
    required this.onTap,
    this.myPrediction,
    this.communitySummary,
  });

  final UpcomingGame game;
  final Color statusColor;
  final VoidCallback onTap;
  final MetascorePrediction? myPrediction;
  final CommunityGameSummary? communitySummary;

  @override
  Widget build(BuildContext context) {
    final avg = communitySummary?.average;
    final count = communitySummary?.count ?? 0;

    return Material(
      color: AppColors.bgSecondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: GameCoverImage(
                        title: game.title,
                        coverUrl: game.coverUrl,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: PsBadge(
                        label: game.platforms.first,
                        color: AppColors.textPrimary,
                        compact: true,
                        overlay: true,
                      ),
                    ),
                    if (myPrediction != null)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: PsBadge(
                          label: 'You: ${myPrediction!.predictedScore}',
                          color: _UpcomingGamesScreenState._scoreColor(
                            myPrediction!.predictedScore,
                          ),
                          compact: true,
                          overlay: true,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                game.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 3),
              Text(
                game.releaseDisplayLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  PsBadge(
                    label: game.actualMetascore != null
                        ? 'Metascore ${game.actualMetascore}'
                        : game.predictionStatus.label,
                    color: statusColor,
                    compact: true,
                  ),
                  if (avg != null && count > 0)
                    PsBadge(
                      label: 'Avg ${avg.toStringAsFixed(0)} ($count)',
                      color: AppColors.textSecondary,
                      compact: true,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PredictionSheet extends StatefulWidget {
  const _PredictionSheet({
    required this.game,
    required this.repository,
    required this.statusColor,
    required this.onSaved,
    required this.onDeleted,
    this.initialPrediction,
  });

  final UpcomingGame game;
  final MetascorePrediction? initialPrediction;
  final MetascorePredictionsRepository repository;
  final Color statusColor;
  final ValueChanged<MetascorePrediction> onSaved;
  final VoidCallback onDeleted;

  @override
  State<_PredictionSheet> createState() => _PredictionSheetState();
}

class _PredictionSheetState extends State<_PredictionSheet> {
  late int _score;
  MetascorePrediction? _savedPrediction;
  bool _saving = false;
  bool _loadingStats = true;
  String? _error;
  UpcomingGameStats _stats = UpcomingGameStats.empty;
  List<GamePredictionResultRow> _results = const [];

  @override
  void initState() {
    super.initState();
    _savedPrediction = widget.initialPrediction;
    _score = _savedPrediction?.predictedScore ?? 80;
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() => _loadingStats = true);
    try {
      final stats = await widget.repository.fetchGameStats(widget.game.id);
      List<GamePredictionResultRow> results = const [];
      if (widget.game.actualMetascore != null) {
        results = await widget.repository.fetchGameResults(widget.game.id);
      }
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _results = results;
        _loadingStats = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingStats = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final pred = await widget.repository.upsertPrediction(
        upcomingGameId: widget.game.id,
        score: _score,
      );
      widget.onSaved(pred);
      await _loadDetails();
      if (!mounted) return;
      setState(() {
        _savedPrediction = pred;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Prediction saved: $_score / 100'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _delete() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.deletePrediction(widget.game.id);
      widget.onDeleted();
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final actual = game.actualMetascore;
    final isLocked =
        !game.arePredictionsOpen || (_savedPrediction?.isLocked ?? false);
    final userError = _savedPrediction?.errorAgainst(actual);
    final scoreColor = _UpcomingGamesScreenState._scoreColor(_score);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.md,
          right: AppSpacing.md,
          top: AppSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GameCoverImage(
                    title: game.title,
                    coverUrl: game.coverUrl,
                    width: 68,
                    height: 92,
                    fit: BoxFit.cover,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          game.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${game.platforms.join(' · ')} · ${game.releaseDisplayLabel}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if ((game.developer?.isNotEmpty ?? false) ||
                            (game.publisher?.isNotEmpty ?? false)) ...[
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (game.developer?.isNotEmpty ?? false)
                                game.developer!,
                              if (game.publisher?.isNotEmpty ?? false)
                                game.publisher!,
                            ].join(' · '),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        PsBadge(
                          label: actual != null
                              ? 'Metascore $actual'
                              : game.predictionStatus.label,
                          color: widget.statusColor,
                          compact: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (game.summary?.isNotEmpty ?? false) ...[
                const SizedBox(height: 12),
                Text(
                  game.summary!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 14),
              if (actual != null) ...[
                _ResultsComparisonCard(
                  actual: actual,
                  userPrediction: _savedPrediction?.predictedScore,
                  userError: userError,
                  stats: _stats,
                  scoreSource: game.scoreSource,
                ),
                const SizedBox(height: 12),
              ] else if (isLocked) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.bgElevated,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.lock_outline, size: 18, color: AppColors.textMuted),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Predictions are closed for this title and can no longer be edited.',
                          style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.bgElevated,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Predict Critics\' Metascore',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Professional critic score (0–100), not user score.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 56,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: scoreColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: scoreColor.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Text(
                              '$_score',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: scoreColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Decrease score',
                            onPressed: _score > 0
                                ? () => setState(() => _score--)
                                : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Expanded(
                            child: Slider(
                              value: _score.toDouble(),
                              min: 0,
                              max: 100,
                              divisions: 100,
                              activeColor: scoreColor,
                              label: '$_score',
                              onChanged: (v) =>
                                  setState(() => _score = v.round()),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Increase score',
                            onPressed: _score < 100
                                ? () => setState(() => _score++)
                                : null,
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _error!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: _saving ? null : _save,
                              child: _saving
                                  ? const SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      _savedPrediction != null
                                          ? 'Update Prediction'
                                          : 'Submit Prediction',
                                    ),
                            ),
                          ),
                          if (_savedPrediction != null) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Remove prediction',
                              onPressed: _saving ? null : _delete,
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppColors.error,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              _CommunityDistributionCard(
                stats: _stats,
                loading: _loadingStats,
              ),
              if (actual != null && _results.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Closest Predictions',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                for (final row in _results.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            row.displayName,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          '${row.predictedScore} · ',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          row.error == 0 ? 'Exact!' : '±${row.error} pts',
                          style: TextStyle(
                            fontSize: 12,
                            color: row.error == 0
                                ? AppColors.success
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultsComparisonCard extends StatelessWidget {
  const _ResultsComparisonCard({
    required this.actual,
    required this.stats,
    this.userPrediction,
    this.userError,
    this.scoreSource,
  });

  final int actual;
  final int? userPrediction;
  final int? userError;
  final UpcomingGameStats stats;
  final String? scoreSource;

  @override
  Widget build(BuildContext context) {
    final actualColor = _UpcomingGamesScreenState._scoreColor(actual);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgElevated,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: actualColor.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_outlined, size: 16, color: AppColors.success),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Verified Metascore Results',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (scoreSource != null) ...[
                const SizedBox(width: 8),
                Text(
                  scoreSource == 'rawg_metacritic' ? 'via RAWG' : scoreSource!,
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _StatPill(label: 'Actual', value: '$actual', color: actualColor),
              const SizedBox(width: 8),
              _StatPill(
                label: 'Yours',
                value: userPrediction != null ? '$userPrediction' : '—',
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              _StatPill(
                label: 'Error',
                value: userError != null ? '±$userError' : '—',
                color: userError == 0 ? AppColors.success : AppColors.textSecondary,
              ),
            ],
          ),
          if (stats.count > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Community Avg: ${stats.average?.toStringAsFixed(1) ?? '—'} (diff ${stats.average != null ? (stats.average! - actual).abs().toStringAsFixed(1) : '—'}) · Median: ${stats.median?.toStringAsFixed(1) ?? '—'}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: AppColors.bgSecondary,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommunityDistributionCard extends StatelessWidget {
  const _CommunityDistributionCard({
    required this.stats,
    required this.loading,
  });

  final UpcomingGameStats stats;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final maxBucket = stats.maxBucketCount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgElevated,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Community Predictions',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${stats.count} total',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (loading)
            const LinearProgressIndicator(minHeight: 2)
          else if (stats.count == 0)
            const Text(
              'No predictions submitted yet. Be the first to call it.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            )
          else ...[
            Row(
              children: [
                _StatPill(
                  label: 'Average',
                  value: stats.average?.toStringAsFixed(1) ?? '—',
                  color: AppColors.psBlueBright,
                ),
                const SizedBox(width: 8),
                _StatPill(
                  label: 'Median',
                  value: stats.median?.toStringAsFixed(1) ?? '—',
                  color: AppColors.textPrimary,
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final bucket in kPredictionBuckets) ...[
              Builder(builder: (context) {
                final count = stats.distribution[bucket] ?? 0;
                final fraction = maxBucket > 0 ? count / maxBucket : 0.0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: Text(
                          bucket,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: fraction,
                            minHeight: 8,
                            backgroundColor: AppColors.bgSecondary,
                            color: AppColors.psBlueBright,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 24,
                        child: Text(
                          '$count',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ],
      ),
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  const _LeaderboardRow({
    required this.entry,
    this.rank,
  });

  final LeaderboardEntry entry;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(
          color: entry.qualified ? AppColors.border : AppColors.bgElevated,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              rank != null ? '#$rank' : '—',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: rank == 1
                    ? const Color(0xFFD99A26)
                    : entry.qualified
                        ? AppColors.textPrimary
                        : AppColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  entry.qualified
                      ? '${entry.completedCount} completed · ${entry.perfectCount} exact'
                      : '${entry.completedCount}/${entry.minRequired} completed to qualify',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '±${entry.avgError.toStringAsFixed(1)}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: entry.qualified
                      ? AppColors.psBlueBright
                      : AppColors.textMuted,
                ),
              ),
              const Text(
                'avg error',
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
