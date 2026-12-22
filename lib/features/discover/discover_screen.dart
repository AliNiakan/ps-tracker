import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../services/game_metadata_provider.dart';

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  final _searchCtrl = TextEditingController();
  final _metadataProvider = CompositeGameMetadataProvider();

  DiscoverCategory _category = DiscoverCategory.popular;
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

  @override
  Widget build(BuildContext context) {
    final games = _result?.games ?? const <Game>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Discover PlayStation Games'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.sm,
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
                          child: TextField(
                            controller: _searchCtrl,
                            textInputAction: TextInputAction.search,
                            onSubmitted: _search,
                            decoration: InputDecoration(
                              hintText: 'Search PlayStation titles or genres...',
                              prefixIcon:
                                  const Icon(Icons.search_rounded, size: 20),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear_rounded,
                                          size: 18),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        _loadCategory(_category);
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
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
                    if (_result != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          PsBadge(
                            label: 'Source: ${_result!.sourceLabel}',
                            color: _result!.isFallback
                                ? AppColors.textSecondary
                                : AppColors.psBlueBright,
                            compact: true,
                          ),
                          if (_result!.isFallback) ...[
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Configure RAWG_API_KEY for expanded live search across thousands of titles.',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    PsCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      borderColor: AppColors.psBlue.withValues(alpha: 0.45),
                      onTap: () => context.push('/upcoming'),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.event_available_rounded,
                            size: 20,
                            color: AppColors.psBlueBright,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Upcoming Games',
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  'Track announced PS releases & Metascore Prediction Arena',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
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
                              title: 'No matching games found',
                              message:
                                  'Try another title or add the game manually in your Library.',
                              actionLabel: 'Reset Search',
                              onAction: () {
                                _searchCtrl.clear();
                                _loadCategory(DiscoverCategory.popular);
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
                                itemCount: games.length,
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 230,
                                  mainAxisSpacing: AppSpacing.md,
                                  crossAxisSpacing: AppSpacing.md,
                                  childAspectRatio: 0.62,
                                ),
                                itemBuilder: (context, index) {
                                  final game = games[index];
                                  return _DiscoverGameCard(game: game);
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

class _DiscoverGameCard extends ConsumerWidget {
  const _DiscoverGameCard({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inLibrary = ref.watch(libraryProvider).games.any(
          (g) => g.game.title.toLowerCase() == game.title.toLowerCase(),
        );

    return PsCard(
      padding: const EdgeInsets.all(10),
      onTap: () => context.push('/game/${game.id}', extra: game),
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
                    width: double.infinity,
                  ),
                ),
                if (game.metacriticScore != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: PsBadge(
                      label: '${game.metacriticScore}',
                      color: AppColors.success,
                      compact: true,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            game.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            '${game.platforms.take(2).join(', ')}'
            '${game.releaseDate != null ? ' • ${DateFormatters.shortDate(game.releaseDate)}' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                  onPressed: inLibrary
                      ? () => context.push('/game/${game.id}', extra: game)
                      : () async {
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
                                content:
                                    Text('Added ${game.title} to your Library'),
                              ),
                            );
                          }
                        },
                  child: Text(inLibrary ? 'In Library' : '+ Library'),
                ),
              ),
              const SizedBox(width: 4),
              PopupMenuButton<String>(
                tooltip: 'More Lists',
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
      ),
    );
  }
}
