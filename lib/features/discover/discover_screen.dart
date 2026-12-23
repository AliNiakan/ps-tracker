import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../services/game_metadata_provider.dart';

enum _PlatformFilter {
  modern('PS5 & PS4'),
  all('All PS'),
  classic('PS3 & Classic');

  const _PlatformFilter(this.label);
  final String label;
}

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  final _searchCtrl = TextEditingController();
  final _metadataProvider = CompositeGameMetadataProvider();

  DiscoverCategory _category = DiscoverCategory.popular;
  _PlatformFilter _platformFilter = _PlatformFilter.modern;
  bool _loading = true;
  String? _error;
  MetadataSearchResult? _result;

  @override
  void initState() {
    super.initState();
    _loadCategory(DiscoverCategory.popular);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCategory(DiscoverCategory category) async {
    setState(() {
      _category = category;
      _loading = true;
      _error = null;
    });
    try {
      final res = await _metadataProvider.fetchCategory(category);
      if (mounted) {
        setState(() {
          _result = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to fetch discovery catalog: $e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _metadataProvider.searchGames(query);
      if (mounted) {
        setState(() {
          _result = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Search failed: $e';
          _loading = false;
        });
      }
    }
  }

  List<Game> _filterByPlatform(List<Game> raw) {
    return switch (_platformFilter) {
      _PlatformFilter.all => raw,
      _PlatformFilter.modern => raw
          .where((g) => g.platforms.any((p) => p == 'PS5' || p == 'PS4'))
          .toList(),
      _PlatformFilter.classic => raw
          .where(
            (g) => g.platforms.any(
              (p) => p == 'PS3' || p == 'PS2' || p == 'PS1' || p == 'PSP' || p == 'PS Vita',
            ),
          )
          .toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final allGames = _result?.games ?? const <Game>[];
    final games = _filterByPlatform(allGames);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Discover'),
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
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: TextField(
                              controller: _searchCtrl,
                              textInputAction: TextInputAction.search,
                              onSubmitted: _search,
                              decoration: InputDecoration(
                                hintText: 'Search PlayStation games...',
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                prefixIcon: const Icon(
                                  Icons.search_rounded,
                                  size: 20,
                                ),
                                suffixIcon: _searchCtrl.text.isNotEmpty
                                    ? IconButton(
                                        tooltip: 'Clear search',
                                        icon: const Icon(
                                          Icons.clear_rounded,
                                          size: 18,
                                        ),
                                        onPressed: () {
                                          _searchCtrl.clear();
                                          _loadCategory(_category);
                                        },
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => _search(_searchCtrl.text),
                          child: const Text('Search'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final cat in DiscoverCategory.values) ...[
                            ChoiceChip(
                              label: Text(cat.label),
                              selected: _searchCtrl.text.isEmpty &&
                                  _category == cat,
                              onSelected: (_) {
                                _searchCtrl.clear();
                                _loadCategory(cat);
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final pf in _PlatformFilter.values) ...[
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                pf.label,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              selected: _platformFilter == pf,
                              onSelected: (_) =>
                                  setState(() => _platformFilter = pf),
                            ),
                            const SizedBox(width: 6),
                          ],
                          if (_result != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              _result!.sourceLabel,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () => context.push('/upcoming'),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.bgSecondary,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.event_available_rounded,
                              size: 19,
                              color: AppColors.psBlueBright,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Upcoming Releases & Metascore Predictions',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  const Text(
                                    'Predict critics\' Metascore (0–100) before release',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: AppColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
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
                          onRetry: () => _loadCategory(_category),
                        ),
                      )
                    : games.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: PsEmptyState(
                              icon: Icons.search_off_rounded,
                              title: allGames.isEmpty
                                  ? 'No matching games found'
                                  : 'No games for ${_platformFilter.label}',
                              message: allGames.isEmpty
                                  ? 'Try another title or add the game manually in your Library.'
                                  : 'Switch platform filter to All PS to see every PlayStation generation.',
                              actionLabel: allGames.isEmpty
                                  ? 'Reset Search'
                                  : 'Show All PS',
                              onAction: () {
                                if (allGames.isEmpty) {
                                  _searchCtrl.clear();
                                  _loadCategory(DiscoverCategory.popular);
                                } else {
                                  setState(
                                    () => _platformFilter = _PlatformFilter.all,
                                  );
                                }
                              },
                            ),
                          )
                        : Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: AppSpacing.maxContentWidth,
                              ),
                              child: GridView.builder(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                cacheExtent: 600,
                                itemCount: games.length,
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 210,
                                  mainAxisSpacing: AppSpacing.lg,
                                  crossAxisSpacing: AppSpacing.md,
                                  childAspectRatio: 0.56,
                                ),
                                itemBuilder: (context, index) {
                                  final game = games[index];
                                  return _DiscoverPosterTile(game: game);
                                },
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

/// Borderless editorial poster tile: puts game artwork front and center without
/// nested card-inside-card chrome.
class _DiscoverPosterTile extends ConsumerWidget {
  const _DiscoverPosterTile({required this.game});
  final Game game;

  Color _metacriticColor(int score) {
    if (score >= 75) return AppColors.success;
    if (score >= 50) return AppColors.warning;
    return AppColors.error;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inLibrary = ref.watch(libraryProvider).games.any(
          (g) => g.game.title.toLowerCase() == game.title.toLowerCase(),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: game.title,
            child: InkWell(
              onTap: () => context.push('/game/${game.id}', extra: game),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GameCoverImage(
                      title: game.title,
                      coverUrl: game.coverUrl,
                      width: double.infinity,
                      borderRadius: AppSpacing.radiusMd,
                    ),
                  ),
                  if (game.metacriticScore != null)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: PsBadge(
                        label: '${game.metacriticScore}',
                        color: _metacriticColor(game.metacriticScore!),
                        compact: true,
                        overlay: true,
                      ),
                    ),
                  Positioned(
                    top: 6,
                    left: 6,
                    child: PsBadge(
                      label: game.platforms.isEmpty
                          ? 'PS'
                          : game.platforms.first,
                      color: AppColors.textPrimary,
                      compact: true,
                      overlay: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: () => context.push('/game/${game.id}', extra: game),
          borderRadius: BorderRadius.circular(4),
          child: Text(
            game.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          game.releaseDate != null
              ? '${game.platforms.take(2).join(' · ')} · ${DateFormatters.shortDate(game.releaseDate)}'
              : game.platforms.take(2).join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 34,
                child: inLibrary
                    ? OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          side: const BorderSide(color: AppColors.border),
                        ),
                        onPressed: () =>
                            context.push('/game/${game.id}', extra: game),
                        child: const Text(
                          'In Library',
                          style: TextStyle(fontSize: 12),
                        ),
                      )
                    : FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.bgElevated,
                          foregroundColor: AppColors.textPrimary,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm),
                            side: const BorderSide(color: AppColors.border),
                          ),
                        ),
                        onPressed: () async {
                          await ref
                              .read(libraryProvider.notifier)
                              .addOrUpdateGame(
                                game: game,
                                status: GameStatus.backlog,
                                platform: game.platforms.isEmpty
                                    ? 'PS5'
                                    : game.platforms.first,
                              );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Added ${game.title} to your Library',
                                ),
                              ),
                            );
                          }
                        },
                        child: const Text(
                          '+ Library',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'More lists',
              padding: EdgeInsets.zero,
              iconSize: 18,
              onSelected: (action) async {
                if (action == 'want') {
                  await ref.read(libraryProvider.notifier).addWantToPlay(
                        game: game,
                        platform: game.platforms.isEmpty
                            ? 'PS5'
                            : game.platforms.first,
                      );
                } else if (action == 'wait') {
                  await ref.read(libraryProvider.notifier).addAnticipatedGame(
                        title: game.title,
                        gameId: game.id,
                        coverUrl: game.coverUrl,
                        expectedReleaseDate: game.releaseDate,
                        platform: game.platforms.isEmpty
                            ? 'PS5'
                            : game.platforms.first,
                      );
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Saved ${game.title}')),
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'want',
                  child: Text('Add to Want to Play'),
                ),
                PopupMenuItem(
                  value: 'wait',
                  child: Text("Add to Can't Wait For"),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
