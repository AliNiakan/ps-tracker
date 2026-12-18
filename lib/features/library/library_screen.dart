import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../core/widgets/rating_display.dart';
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

enum LibrarySort {
  recentlyPlayed('Recently Played'),
  highestRated('Highest Rated'),
  titleAsc('Title A–Z'),
  trophyProgress('Trophy Progress');

  const LibrarySort(this.label);
  final String label;
}

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _searchCtrl = TextEditingController();
  GameStatus? _statusFilter;
  String? _platformFilter;
  LibrarySort _sort = LibrarySort.recentlyPlayed;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<UserGame> _applyFilters(List<UserGame> items) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = items.where((ug) {
      if (_statusFilter != null && ug.effectiveStatus != _statusFilter) {
        return false;
      }
      if (_platformFilter != null && ug.platform != _platformFilter) return false;
      if (q.isNotEmpty && !ug.game.title.toLowerCase().contains(q)) return false;
      return true;
    }).toList();

    switch (_sort) {
      case LibrarySort.recentlyPlayed:
        filtered.sort((a, b) {
          final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
          final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
          return db.compareTo(da);
        });
      case LibrarySort.highestRated:
        filtered.sort((a, b) =>
            (b.numericRating ?? -1).compareTo(a.numericRating ?? -1));
      case LibrarySort.titleAsc:
        filtered.sort((a, b) => a.game.title.compareTo(b.game.title));
      case LibrarySort.trophyProgress:
        filtered.sort((a, b) => b.trophyProgress.compareTo(a.trophyProgress));
    }
    return filtered;
  }

  Future<void> _showAddGameDialog() async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final coverCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var platform = 'PS5';
    var status = GameStatus.wantToPlay;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Add Game to Library'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Game Title',
                      hintText: "e.g. Demon's Souls",
                    ),
                    validator: (v) =>
                        Validators.requiredField(v, label: 'Game title'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: platform,
                    decoration: const InputDecoration(labelText: 'Platform'),
                    items: const ['PS5', 'PS4', 'PS3', 'PS Vita', 'PSP']
                        .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                        .toList(),
                    onChanged: (v) => setModalState(() => platform = v ?? 'PS5'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<GameStatus>(
                    value: status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: GameStatus.values
                        .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                        .toList(),
                    onChanged: (v) =>
                        setModalState(() => status = v ?? GameStatus.backlog),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: coverCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Cover Image URL (optional)',
                      hintText: 'https://...',
                    ),
                    validator: Validators.optionalUrl,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Personal Notes (optional)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Add Game'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final game = Game(
        id: const Uuid().v4(),
        title: titleCtrl.text.trim(),
        coverUrl: coverCtrl.text.trim().isEmpty ? null : coverCtrl.text.trim(),
        platforms: [platform],
        source: 'manual',
      );
      await ref.read(libraryProvider.notifier).addOrUpdateGame(
            game: game,
            status: status,
            platform: platform,
            notes: notesCtrl.text.trim(),
          );
    }

    titleCtrl.dispose();
    coverCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final libraryState = ref.watch(libraryProvider);
    final items = _applyFilters(libraryState.games);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Game Library'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              onPressed: () => context.push('/tier-list'),
              icon: const Icon(Icons.view_list_rounded,
                  size: 18, color: AppColors.tierGoat),
              label: const Text('Tier Table'),
            ),
          ),
          IconButton(
            tooltip: 'Add Game Manually',
            onPressed: _showAddGameDialog,
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 4),
        ],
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
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: 'Search your library...',
                              prefixIcon: const Icon(Icons.search_rounded, size: 20),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear_rounded, size: 18),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PopupMenuButton<LibrarySort>(
                          tooltip: 'Sort library',
                          initialValue: _sort,
                          onSelected: (s) => setState(() => _sort = s),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.bgElevated,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.sort_rounded, size: 18),
                                const SizedBox(width: 6),
                                Text(
                                  _sort.label,
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: AppColors.textPrimary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          itemBuilder: (_) => LibrarySort.values
                              .map((s) => PopupMenuItem(
                                    value: s,
                                    child: Text(s.label),
                                  ))
                              .toList(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          FilterChip(
                            label: Text('All (${libraryState.games.length})'),
                            selected: _statusFilter == null,
                            onSelected: (_) =>
                                setState(() => _statusFilter = null),
                          ),
                          const SizedBox(width: 8),
                          for (final status in GameStatus.values) ...[
                            FilterChip(
                              label: Text(status.label),
                              selected: _statusFilter == status,
                              onSelected: (_) => setState(() {
                                _statusFilter =
                                    _statusFilter == status ? null : status;
                              }),
                            ),
                            const SizedBox(width: 8),
                          ],
                          DropdownButton<String?>(
                            value: _platformFilter,
                            hint: const Text('Platform'),
                            underline: const SizedBox.shrink(),
                            items: const [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text('All Platforms'),
                              ),
                              DropdownMenuItem(value: 'PS5', child: Text('PS5')),
                              DropdownMenuItem(value: 'PS4', child: Text('PS4')),
                              DropdownMenuItem(value: 'PS3', child: Text('PS3')),
                              DropdownMenuItem(
                                value: 'PS Vita',
                                child: Text('PS Vita'),
                              ),
                            ],
                            onChanged: (v) =>
                                setState(() => _platformFilter = v),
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
            child: libraryState.isLoading && libraryState.games.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: PsGridSkeleton(),
                  )
                : items.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: PsEmptyState(
                          icon: Icons.collections_bookmark_outlined,
                          title: libraryState.games.isEmpty
                              ? 'Your PlayStation library is empty'
                              : 'No matching games',
                          message: libraryState.games.isEmpty
                              ? 'Add games manually, search in Discover, or connect your PSN account to import played titles.'
                              : 'Adjust your search query or status filters.',
                          actionLabel: libraryState.games.isEmpty
                              ? 'Add First Game'
                              : 'Clear Filters',
                          onAction: libraryState.games.isEmpty
                              ? _showAddGameDialog
                              : () {
                                  _searchCtrl.clear();
                                  setState(() {
                                    _statusFilter = null;
                                    _platformFilter = null;
                                  });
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
                            itemCount: items.length,
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 215,
                              mainAxisSpacing: AppSpacing.md,
                              crossAxisSpacing: AppSpacing.md,
                              childAspectRatio: 0.64,
                            ),
                            itemBuilder: (context, index) {
                              final ug = items[index];
                              return _LibraryGameCard(ug: ug);
                            },
                          ),
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddGameDialog,
        backgroundColor: AppColors.psBlue,
        foregroundColor: AppColors.textPrimary,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Game'),
      ),
    );
  }
}

class _LibraryGameCard extends StatelessWidget {
  const _LibraryGameCard({required this.ug});
  final UserGame ug;

  @override
  Widget build(BuildContext context) {
    final effStatus = ug.effectiveStatus;
    return PsCard(
      padding: const EdgeInsets.all(10),
      isPlatinum: ug.isPlatinum,
      onTap: () => context.push('/game/${ug.gameId}', extra: ug),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: GameCoverImage(
                    title: ug.game.title,
                    coverUrl: ug.game.coverUrl,
                    width: double.infinity,
                    isPlatinum: ug.isPlatinum,
                  ),
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: PsBadge(
                    label: ug.platform,
                    color: AppColors.textPrimary,
                    compact: true,
                    overlay: true,
                  ),
                ),
                if (ug.effectiveTier != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: TierBadge(tier: ug.effectiveTier!, compact: true),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            ug.game.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: PsBadge(
                  label: effStatus.label,
                  color: statusColor(effStatus),
                  compact: true,
                ),
              ),
              if (ug.numericRating != null) ...[
                const SizedBox(width: 6),
                RatingBadge(rating: ug.numericRating!, compact: true),
              ],
            ],
          ),
          if (ug.isPsnVerified || ug.trophyProgress > 0) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                if (ug.isPsnVerified)
                  const Icon(
                    Icons.verified_rounded,
                    size: 13,
                    color: AppColors.psBlueBright,
                  ),
                if (ug.isPsnVerified) const SizedBox(width: 4),
                Expanded(
                  child: LinearProgressIndicator(
                    value: ug.trophyProgress / 100,
                    minHeight: 4,
                    backgroundColor: AppColors.bgElevated,
                    color: ug.trophyProgress == 100
                        ? AppColors.platinum
                        : AppColors.psBlueBright,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${ug.trophyProgress}%',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
