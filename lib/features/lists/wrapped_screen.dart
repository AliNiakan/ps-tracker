import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';

class WrappedScreen extends ConsumerStatefulWidget {
  const WrappedScreen({super.key});

  @override
  ConsumerState<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends ConsumerState<WrappedScreen> {
  final _captureKey = GlobalKey();
  int _selectedYear = DateTime.now().year;
  bool _exporting = false;

  Future<void> _exportRecapImage() async {
    setState(() => _exporting = true);
    try {
      final boundary = _captureKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();
      final xFile = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: 'ps_tracker_wrapped_$_selectedYear.png',
      );
      await Share.shareXFiles(
        [xFile],
        subject: 'My $_selectedYear PlayStation Wrapped',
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

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final profile = ref.watch(profileProvider).profile;

    final yearGames = library.games.where((g) {
      final d = g.lastPlayedAt ?? g.completedAt ?? g.updatedAt;
      return d == null || d.year == _selectedYear;
    }).toList();

    final completed = yearGames
        .where((g) =>
            g.status == GameStatus.completed ||
            g.status == GameStatus.platinumed)
        .length;
    final platinums =
        yearGames.fold<int>(0, (acc, g) => acc + g.earnedPlatinum);

    final withPlaytime =
        yearGames.where((g) => g.playtimeMinutes != null).toList()
          ..sort((a, b) =>
              (b.playtimeMinutes ?? 0).compareTo(a.playtimeMinutes ?? 0));
    final mostPlayed = withPlaytime.isEmpty ? null : withPlaytime.first;

    final rated = yearGames.where((g) => g.numericRating != null).toList()
      ..sort((a, b) => b.numericRating!.compareTo(a.numericRating!));
    final highestRated = rated.isEmpty ? null : rated.first;

    final genreCounts = <String, int>{};
    for (final g in yearGames) {
      for (final genre in g.game.genres) {
        genreCounts[genre] = (genreCounts[genre] ?? 0) + 1;
      }
    }
    final topGenreEntry = genreCounts.entries.isEmpty
        ? null
        : (genreCounts.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value)))
            .first;

    final gotyMatches = library.gotyList.where((g) => g.year == _selectedYear);
    final goty = gotyMatches.isEmpty ? null : gotyMatches.first;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gaming Wrapped'),
        actions: [
          DropdownButton<int>(
            value: _selectedYear,
            underline: const SizedBox.shrink(),
            items: List.generate(5, (i) => DateTime.now().year - i)
                .map((y) => DropdownMenuItem(value: y, child: Text('$y')))
                .toList(),
            onChanged: (y) {
              if (y != null) setState(() => _selectedYear = y);
            },
          ),
          IconButton(
            tooltip: 'Export Recap Image',
            onPressed: _exporting ? null : _exportRecapImage,
            icon: const Icon(Icons.ios_share_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RepaintBoundary(
                  key: _captureKey,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: AppColors.bgSecondary,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      border: Border.all(color: AppColors.psBlue, width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            PsBadge(
                              label: '$_selectedYear GAMING WRAPPED',
                              color: AppColors.psBlueBright,
                            ),
                            const Spacer(),
                            Text(
                              profile?.displayName ?? 'PS Player',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Your PlayStation Year in Review',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            _WrappedStat(
                              label: 'Games Tracked',
                              value: '${yearGames.length}',
                            ),
                            _WrappedStat(
                              label: 'Completed',
                              value: '$completed',
                            ),
                            _WrappedStat(
                              label: 'Platinums',
                              value: '$platinums',
                            ),
                            _WrappedStat(
                              label: 'Top Genre',
                              value: topGenreEntry?.key ?? 'Insufficient data',
                            ),
                          ],
                        ),
                        if (mostPlayed != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          PsCard(
                            backgroundColor: AppColors.bgElevated,
                            child: Row(
                              children: [
                                GameCoverImage(
                                  title: mostPlayed.game.title,
                                  coverUrl: mostPlayed.game.coverUrl,
                                  width: 48,
                                  height: 64,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'MOST PLAYED (VERIFIED / RECORDED)',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.psBlueBright,
                                        ),
                                      ),
                                      Text(
                                        mostPlayed.game.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      Text(
                                        DateFormatters.formatPlaytime(
                                            mostPlayed.playtimeMinutes),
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
                        if (highestRated != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          PsCard(
                            backgroundColor: AppColors.bgElevated,
                            child: Row(
                              children: [
                                GameCoverImage(
                                  title: highestRated.game.title,
                                  coverUrl: highestRated.game.coverUrl,
                                  width: 48,
                                  height: 64,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'HIGHEST RATED',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.gold,
                                        ),
                                      ),
                                      Text(
                                        highestRated.game.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      Text(
                                        '${highestRated.numericRating!.toStringAsFixed(1)} / 10',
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
                        if (goty != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          PsCard(
                            backgroundColor: AppColors.bgElevated,
                            borderColor: AppColors.gold.withValues(alpha: 0.45),
                            child: Row(
                              children: [
                                GameCoverImage(
                                  title: goty.game.title,
                                  coverUrl: goty.game.coverUrl,
                                  width: 48,
                                  height: 64,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$_selectedYear GAME OF THE YEAR',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.gold,
                                        ),
                                      ),
                                      Text(
                                        goty.game.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        const Text(
                          'Metrics reflect your recorded library and synced PSN entries only. Unrecorded playtime or genres are never estimated.',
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

class _WrappedStat extends StatelessWidget {
  const _WrappedStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgElevated,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ],
      ),
    );
  }
}
