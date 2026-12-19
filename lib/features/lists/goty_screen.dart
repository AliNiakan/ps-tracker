import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/rating_display.dart';
import '../../models/lists.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

class GotyScreen extends ConsumerWidget {
  const GotyScreen({super.key});

  /// Generates pre-created yearly GOTY slots (at least 2023..currentYear)
  /// merged with any older saved GOTY years.
  static List<int> buildYearList(
    List<GameOfTheYear> saved, {
    int? currentYear,
  }) {
    final nowYear = currentYear ?? DateTime.now().year;
    final years = <int>{
      for (var y = 2023; y <= nowYear; y++) y,
      for (final g in saved) g.year,
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    return years;
  }

  /// Filters candidates to [year] releases when [onlyReleaseYear] is true.
  static List<UserGame> filterCandidatesForYear(
    List<UserGame> games,
    int year, {
    required bool onlyReleaseYear,
  }) {
    if (!onlyReleaseYear) return games;
    return games.where((g) => g.game.releaseDate?.year == year).toList();
  }

  Future<void> _openGotyPicker(
    BuildContext context,
    WidgetRef ref, {
    required int year,
    GameOfTheYear? existing,
  }) async {
    final games = ref.read(libraryProvider).games;
    if (games.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add games to your library first.')),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        side: BorderSide(color: AppColors.borderStrong),
      ),
      builder: (ctx) => _GotyVisualPickerSheet(
        year: year,
        games: games,
        existing: existing,
        onSave: (picked, notes) async {
          await ref.read(libraryProvider.notifier).setGoty(
                year: year,
                game: picked.game,
                notes: notes,
              );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final years = buildYearList(library.gotyList);
    final byYear = <int, GameOfTheYear>{
      for (final g in library.gotyList) g.year: g,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Game of the Year'),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xxl,
        ),
        itemCount: years.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final year = years[index];
          final entry = byYear[year];

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: _GotyYearCard(
                year: year,
                entry: entry,
                userGame: entry == null
                    ? null
                    : library.games.cast<UserGame?>().firstWhere(
                          (g) => g?.gameId == entry.gameId,
                          orElse: () => null,
                        ),
                onSelectOrEdit: () => _openGotyPicker(
                  context,
                  ref,
                  year: year,
                  existing: entry,
                ),
                onOpenGame: entry == null
                    ? null
                    : () => context.push(
                          '/game/${entry.gameId}',
                          extra: entry.game,
                        ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GotyYearCard extends StatelessWidget {
  const _GotyYearCard({
    required this.year,
    required this.onSelectOrEdit,
    this.entry,
    this.userGame,
    this.onOpenGame,
  });

  final int year;
  final GameOfTheYear? entry;
  final UserGame? userGame;
  final VoidCallback onSelectOrEdit;
  final VoidCallback? onOpenGame;

  static const _tgaTeal = Color(0xFF28B5A1);

  @override
  Widget build(BuildContext context) {
    if (entry == null) {
      return PsCard(
        onTap: onSelectOrEdit,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 76,
              decoration: BoxDecoration(
                color: AppColors.bgElevated,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.borderStrong),
              ),
              child: const Icon(
                Icons.emoji_events_outlined,
                color: AppColors.textMuted,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PsBadge(
                    label: 'GOTY $year',
                    color: _tgaTeal,
                    compact: true,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Select your $year Game of the Year',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Choose visually from your game covers',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.add_circle_outline_rounded,
              color: AppColors.psBlueBright,
            ),
          ],
        ),
      );
    }

    return PsCard(
      borderColor: _tgaTeal.withValues(alpha: 0.55),
      onTap: onOpenGame,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GameCoverImage(
            title: entry!.game.title,
            coverUrl: entry!.game.coverUrl,
            width: 74,
            height: 102,
            borderRadius: 6,
            trophyBorder: userGame?.trophyBorderTier ?? TrophyBorderTier.none,
            isGoty: true,
            gotyYear: year,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PsBadge(
                      label: 'PERSONAL GOTY $year',
                      color: _tgaTeal,
                      icon: Icons.emoji_events_outlined,
                      compact: true,
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: onSelectOrEdit,
                      child: const Text('Change'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  entry!.game.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (userGame?.numericRating != null) ...[
                  const SizedBox(height: 6),
                  RatingBadge(rating: userGame!.numericRating!, compact: true),
                ],
                if (entry!.notes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    entry!.notes,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GotyVisualPickerSheet extends StatefulWidget {
  const _GotyVisualPickerSheet({
    required this.year,
    required this.games,
    required this.onSave,
    this.existing,
  });

  final int year;
  final List<UserGame> games;
  final GameOfTheYear? existing;
  final Future<void> Function(UserGame picked, String notes) onSave;

  @override
  State<_GotyVisualPickerSheet> createState() => _GotyVisualPickerSheetState();
}

class _GotyVisualPickerSheetState extends State<_GotyVisualPickerSheet> {
  final _searchCtrl = TextEditingController();
  late final TextEditingController _notesCtrl;
  late bool _filterByReleaseYear;
  UserGame? _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _notesCtrl = TextEditingController(text: widget.existing?.notes ?? '');
    final hasYearMatches = widget.games
        .any((g) => g.game.releaseDate?.year == widget.year);
    _filterByReleaseYear = hasYearMatches;
    if (widget.existing != null) {
      for (final g in widget.games) {
        if (g.gameId == widget.existing!.gameId) {
          _selected = g;
          break;
        }
      }
    }
    _selected ??= hasYearMatches
        ? widget.games
            .firstWhere((g) => g.game.releaseDate?.year == widget.year)
        : widget.games.first;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasYearMatches = widget.games
        .any((g) => g.game.releaseDate?.year == widget.year);
    final base = GotyScreen.filterCandidatesForYear(
      widget.games,
      widget.year,
      onlyReleaseYear: _filterByReleaseYear,
    );
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? base
        : base
            .where((g) => g.game.title.toLowerCase().contains(q))
            .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.55,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollCtrl) => Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Choose ${widget.year} Personal GOTY',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        'Tap a cover to select your winner',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 13.5),
                      decoration: const InputDecoration(
                        hintText: 'Filter by game title...',
                        contentPadding: EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                      ),
                    ),
                  ),
                ),
                if (hasYearMatches) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => setState(
                      () => _filterByReleaseYear = !_filterByReleaseYear,
                    ),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: _filterByReleaseYear
                            ? AppColors.psBlueSubtle
                            : AppColors.bgElevated,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                        border: Border.all(
                          color: _filterByReleaseYear
                              ? AppColors.psBlueBright
                              : AppColors.border,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          _filterByReleaseYear
                              ? '${widget.year} Releases'
                              : 'All Games',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: filtered.isEmpty
                  ? PsEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No matching games',
                      message: _filterByReleaseYear
                          ? 'No library games have a ${widget.year} release date. Switch to All Games to pick any title.'
                          : 'Try another search query.',
                      actionLabel: _filterByReleaseYear ? 'Show All Games' : null,
                      onAction: _filterByReleaseYear
                          ? () => setState(() => _filterByReleaseYear = false)
                          : null,
                    )
                  : GridView.builder(
                      controller: scrollCtrl,
                      itemCount: filtered.length,
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 140,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 0.63,
                      ),
                      itemBuilder: (context, index) {
                        final ug = filtered[index];
                        final isSelected = _selected?.gameId == ug.gameId;
                        final releaseYear = ug.game.releaseDate?.year;
                        return InkWell(
                          onTap: () => setState(() => _selected = ug),
                          borderRadius: BorderRadius.circular(8),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.psBlueSubtle
                                  : AppColors.bgElevated,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF28B5A1)
                                    : AppColors.border,
                                width: isSelected ? 2 : 1,
                              ),
                            ),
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
                                          borderRadius: 5,
                                          trophyBorder: ug.trophyBorderTier,
                                        ),
                                      ),
                                      if (isSelected)
                                        const Positioned(
                                          top: 5,
                                          right: 5,
                                          child: CircleAvatar(
                                            radius: 11,
                                            backgroundColor: Color(0xFF28B5A1),
                                            child: Icon(
                                              Icons.check_rounded,
                                              size: 14,
                                              color: Color(0xFF061210),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  ug.game.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                if (releaseYear != null)
                                  Text(
                                    '$releaseYear',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Why this game won your year (optional)',
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: (_selected == null || _saving)
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      await widget.onSave(_selected!, _notesCtrl.text);
                      if (context.mounted) Navigator.pop(context);
                    },
              icon: const Icon(Icons.emoji_events_outlined, size: 18),
              label: Text(_saving
                  ? 'Saving...'
                  : 'Save ${widget.year} GOTY (${_selected?.game.title ?? ''})'),
            ),
          ],
        ),
      ),
    );
  }
}
