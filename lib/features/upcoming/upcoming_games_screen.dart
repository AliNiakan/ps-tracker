import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../models/upcoming_game.dart';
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
  });

  final UpcomingGamesDataSource? dataSource;

  @override
  State<UpcomingGamesScreen> createState() => _UpcomingGamesScreenState();
}

class _UpcomingGamesScreenState extends State<UpcomingGamesScreen> {
  late final UpcomingGamesDataSource _dataSource;
  _UpcomingFilter _filter = _UpcomingFilter.all;
  bool _loading = true;
  String? _error;
  UpcomingGamesResult? _result;

  @override
  void initState() {
    super.initState();
    _dataSource = widget.dataSource ?? RawgEdgeUpcomingDataSource();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _dataSource.fetchUpcoming();
      if (mounted) {
        setState(() {
          _result = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load upcoming games: $e';
          _loading = false;
        });
      }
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
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
      body: Column(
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
                          PsBadge(
                            label: 'Source: ${_result!.sourceLabel}',
                            color: _result!.note == null
                                ? AppColors.psBlueBright
                                : AppColors.textSecondary,
                            compact: true,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _result!.note ??
                                  'Metascore Prediction Arena opens in Phase 3',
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
                                  childAspectRatio: 0.62,
                                ),
                                itemBuilder: (context, index) {
                                  final game = filtered[index];
                                  return _UpcomingGameCard(
                                    game: game,
                                    statusColor:
                                        _statusColor(game.predictionStatus),
                                    onTap: () => _showGameSheet(context, game),
                                  );
                                },
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  void _showGameSheet(BuildContext context, UpcomingGame game) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.bgSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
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
                    width: 64,
                    height: 86,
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
                        const SizedBox(height: 6),
                        PsBadge(
                          label: game.predictionStatus.label,
                          color: _statusColor(game.predictionStatus),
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
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bgElevated,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  game.actualMetascore != null
                      ? 'Verified Metascore: ${game.actualMetascore} (${game.scoreSource ?? 'Metacritic'})'
                      : 'Community 0–100 Metascore predictions will be enabled in Phase 3. Predictions stay open until a verified critic score is recorded.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => context.pop(),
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

class _UpcomingGameCard extends StatelessWidget {
  const _UpcomingGameCard({
    required this.game,
    required this.statusColor,
    required this.onTap,
  });

  final UpcomingGame game;
  final Color statusColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
              const SizedBox(height: 4),
              Text(
                game.releaseDisplayLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              PsBadge(
                label: game.actualMetascore != null
                    ? 'Metascore ${game.actualMetascore}'
                    : game.predictionStatus.label,
                color: statusColor,
                compact: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
