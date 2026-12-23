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
import '../../models/game.dart';
import '../../models/goty_nominee.dart';
import '../../models/lists.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../services/goty_nominees_service.dart';

class GotyScreen extends ConsumerStatefulWidget {
  const GotyScreen({
    super.key,
    this.nomineesOverride,
  });

  /// Optional override for widget tests.
  final List<GotyNominee>? nomineesOverride;

  /// Generates yearly GOTY slots from 2014 onwards (extendable for future years),
  /// merged with any saved personal GOTY years and official dataset years.
  static List<int> buildYearList(
    List<GameOfTheYear> saved, {
    List<GotyNominee> nominees = kOfficialGotyNominees,
    int? currentYear,
  }) {
    final nowYear = currentYear ?? DateTime.now().year;
    final maxNomineeYear = nominees.isEmpty
        ? nowYear
        : nominees.map((n) => n.year).reduce((a, b) => a > b ? a : b);
    final endYear = nowYear > maxNomineeYear ? nowYear : maxNomineeYear;
    final years = <int>{
      for (var y = GotyHistoryHelper.firstHistoricalYear; y <= endYear; y++) y,
      for (final g in saved) g.year,
      for (final n in nominees) n.year,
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

  @override
  ConsumerState<GotyScreen> createState() => _GotyScreenState();
}

class _GotyScreenState extends ConsumerState<GotyScreen> {
  int? _selectedYear;
  List<GotyNominee> _nominees = kOfficialGotyNominees;

  @override
  void initState() {
    super.initState();
    if (widget.nomineesOverride != null) {
      _nominees = widget.nomineesOverride!;
    } else {
      _loadNominees();
    }
  }

  Future<void> _loadNominees() async {
    final loaded = await GotyNomineesService.instance.fetchAllNominees();
    if (mounted) {
      setState(() => _nominees = loaded);
    }
  }

  Future<void> _openGotyPicker(
    BuildContext context, {
    required int year,
    GameOfTheYear? existing,
  }) async {
    final games = ref.read(libraryProvider).games;
    final yearNominees =
        GotyHistoryHelper.nomineesForYear(year, dataset: _nominees);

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
        nominees: yearNominees,
        games: games,
        existing: existing,
        onSave: (pickedGame, notes) async {
          await ref.read(libraryProvider.notifier).setGoty(
                year: year,
                game: pickedGame,
                notes: notes,
              );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final allYears = GotyScreen.buildYearList(
      library.gotyList,
      nominees: _nominees,
    );
    final visibleYears = _selectedYear == null
        ? allYears
        : allYears.where((y) => y == _selectedYear).toList();
    final byYear = <int, GameOfTheYear>{
      for (final g in library.gotyList) g.year: g,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Game of the Year'),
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
                constraints: const BoxConstraints(maxWidth: 820),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All Years'),
                        selected: _selectedYear == null,
                        onSelected: (_) =>
                            setState(() => _selectedYear = null),
                      ),
                      const SizedBox(width: 8),
                      for (final year in allYears) ...[
                        ChoiceChip(
                          label: Text('$year'),
                          selected: _selectedYear == year,
                          onSelected: (_) =>
                              setState(() => _selectedYear = year),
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
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xxl,
              ),
              itemCount: visibleYears.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final year = visibleYears[index];
                final entry = byYear[year];
                final yearNominees =
                    GotyHistoryHelper.nomineesForYear(year, dataset: _nominees);
                final officialWinner = GotyHistoryHelper.officialWinnerForYear(
                  year,
                  dataset: _nominees,
                );

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: _GotyYearCard(
                      year: year,
                      entry: entry,
                      officialWinner: officialWinner,
                      nomineeCount: yearNominees.length,
                      userGame: entry == null
                          ? null
                          : library.games.cast<UserGame?>().firstWhere(
                                (g) => g?.gameId == entry.gameId,
                                orElse: () => null,
                              ),
                      onSelectOrEdit: () => _openGotyPicker(
                        context,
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
          ),
        ],
      ),
    );
  }
}

class _OfficialWinnerBadge extends StatelessWidget {
  const _OfficialWinnerBadge({this.overlay = false});

  final bool overlay;

  @override
  Widget build(BuildContext context) {
    return PsBadge(
      label: 'OFFICIAL WINNER',
      color: AppColors.gold,
      icon: Icons.emoji_events_rounded,
      compact: true,
      overlay: overlay,
    );
  }
}

class _GotyYearCard extends StatelessWidget {
  const _GotyYearCard({
    required this.year,
    required this.onSelectOrEdit,
    this.entry,
    this.officialWinner,
    this.nomineeCount = 0,
    this.userGame,
    this.onOpenGame,
  });

  final int year;
  final GameOfTheYear? entry;
  final GotyNominee? officialWinner;
  final int nomineeCount;
  final UserGame? userGame;
  final VoidCallback onSelectOrEdit;
  final VoidCallback? onOpenGame;

  static const _tgaTeal = Color(0xFF28B5A1);

  @override
  Widget build(BuildContext context) {
    final subtitleParts = <String>[
      if (nomineeCount > 0) '$nomineeCount official nominees',
      'Tap to choose your Personal GOTY',
    ];

    if (entry == null) {
      return PsCard(
        onTap: onSelectOrEdit,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                        'Select your $year Personal GOTY',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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
            if (officialWinner != null) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.bgElevated,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const _OfficialWinnerBadge(),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        officialWinner!.gameTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }

    final matchesOfficial = officialWinner != null &&
        GotyNominee.normalizeTitle(officialWinner!.gameTitle) ==
            GotyNominee.normalizeTitle(entry!.game.title);

    return PsCard(
      borderColor: _tgaTeal.withValues(alpha: 0.55),
      onTap: onOpenGame,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GameCoverImage(
                title: entry!.game.title,
                coverUrl: entry!.game.coverUrl,
                width: 74,
                height: 102,
                borderRadius: 6,
                trophyBorder:
                    userGame?.trophyBorderTier ?? TrophyBorderTier.none,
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
                        Flexible(
                          child: PsBadge(
                            label: 'PERSONAL GOTY $year',
                            color: _tgaTeal,
                            icon: Icons.emoji_events_outlined,
                            compact: true,
                          ),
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
                    if (userGame?.numericRating != null || matchesOfficial) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (userGame?.numericRating != null)
                            RatingBadge(
                              rating: userGame!.numericRating!,
                              compact: true,
                            ),
                          if (matchesOfficial) const _OfficialWinnerBadge(),
                        ],
                      ),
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
          if (officialWinner != null && !matchesOfficial) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.bgElevated,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const _OfficialWinnerBadge(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      officialWinner!.gameTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GotyVisualPickerSheet extends StatefulWidget {
  const _GotyVisualPickerSheet({
    required this.year,
    required this.nominees,
    required this.games,
    required this.onSave,
    this.existing,
  });

  final int year;
  final List<GotyNominee> nominees;
  final List<UserGame> games;
  final GameOfTheYear? existing;
  final Future<void> Function(Game picked, String notes) onSave;

  @override
  State<_GotyVisualPickerSheet> createState() => _GotyVisualPickerSheetState();
}

class _GotyVisualPickerSheetState extends State<_GotyVisualPickerSheet>
    with SingleTickerProviderStateMixin {
  final _searchCtrl = TextEditingController();
  late final TextEditingController _notesCtrl;
  late final TabController _tabCtrl;
  final Map<String, ValueNotifier<ResolvedGotyNominee?>> _nomineeNotifiers = {};
  late bool _filterByReleaseYear;
  Game? _selectedGame;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _notesCtrl = TextEditingController(text: widget.existing?.notes ?? '');
    final hasNominees = widget.nominees.isNotEmpty;
    _tabCtrl = TabController(
      length: hasNominees ? 2 : 1,
      vsync: this,
    );
    final hasYearMatches = widget.games
        .any((g) => g.game.releaseDate?.year == widget.year);
    _filterByReleaseYear = hasYearMatches;

    // IMPORTANT: Never auto-select the official winner.
    // Only pre-select the user's existing personal GOTY choice, if any.
    if (widget.existing != null) {
      _selectedGame = widget.existing!.game;
    }

    if (hasNominees) {
      final localGames = widget.games.map((ug) => ug.game).toList();
      final pending = <GotyNominee>[];
      for (final n in widget.nominees) {
        final instant =
            GotyNomineesService.instance.matchInstantSync(n, localGames);
        _nomineeNotifiers[n.gameId] = ValueNotifier<ResolvedGotyNominee?>(instant);
        if (instant == null) {
          pending.add(n);
        }
      }
      if (pending.isNotEmpty) {
        _resolveMissingNominees(pending, localGames);
      }
    }
  }

  /// Resolves uncached nominees concurrently (bounded inside service) and
  /// updates each card's ValueNotifier independently without rebuilding the grid.
  Future<void> _resolveMissingNominees(
    List<GotyNominee> pending,
    List<Game> localGames,
  ) async {
    await Future.wait(
      pending.map((nominee) async {
        final resolved = await GotyNomineesService.instance.resolveNominee(
          nominee,
          localGames: localGames,
        );
        if (!mounted) return;
        final notifier = _nomineeNotifiers[nominee.gameId];
        if (notifier != null &&
            (resolved.coverUrl != null || resolved.matchedGame != null)) {
          notifier.value = resolved;
        }
      }),
    );
  }

  @override
  void dispose() {
    for (final n in _nomineeNotifiers.values) {
      n.dispose();
    }
    _searchCtrl.dispose();
    _notesCtrl.dispose();
    _tabCtrl.dispose();
    super.dispose();
  }

  bool _isGameSelected(String title, String id) {
    final sel = _selectedGame;
    if (sel == null) return false;
    return sel.id == id ||
        GotyNominee.normalizeTitle(sel.title) ==
            GotyNominee.normalizeTitle(title);
  }

  @override
  Widget build(BuildContext context) {
    final hasNominees = widget.nominees.isNotEmpty;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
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
                        'Pick any nominee or library game — independent of the official winner',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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
            if (hasNominees) ...[
              const SizedBox(height: 6),
              TabBar(
                controller: _tabCtrl,
                tabs: [
                  Tab(text: 'Official Nominees (${widget.nominees.length})'),
                  const Tab(text: 'My Library'),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: hasNominees
                  ? TabBarView(
                      controller: _tabCtrl,
                      children: [
                        _buildNomineesGrid(scrollCtrl),
                        _buildLibraryGrid(scrollCtrl),
                      ],
                    )
                  : _buildLibraryGrid(scrollCtrl),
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
              onPressed: (_selectedGame == null || _saving)
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      await widget.onSave(_selectedGame!, _notesCtrl.text);
                      if (context.mounted) Navigator.pop(context);
                    },
              icon: const Icon(Icons.emoji_events_outlined, size: 18),
              label: Text(
                _saving
                    ? 'Saving...'
                    : _selectedGame == null
                        ? 'Select a Game Above'
                        : 'Save ${widget.year} GOTY (${_selectedGame!.title})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNomineesGrid(ScrollController scrollCtrl) {
    return GridView.builder(
      controller: scrollCtrl,
      itemCount: widget.nominees.length,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 170,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.62,
      ),
      itemBuilder: (context, index) {
        final nominee = widget.nominees[index];
        final notifier = _nomineeNotifiers[nominee.gameId] ??
            ValueNotifier<ResolvedGotyNominee?>(null);
        final isSelected = _isGameSelected(nominee.gameTitle, nominee.gameId);

        return ValueListenableBuilder<ResolvedGotyNominee?>(
          valueListenable: notifier,
          builder: (context, resolved, _) {
            final coverUrl = resolved?.coverUrl ?? nominee.coverUrl;
            return InkWell(
              onTap: () {
                setState(() {
                  // Reuse canonical matched game record (library / persistent / DB / RAWG / curated)
                  // whenever available so IDs and artwork stay consistent.
                  _selectedGame = resolved?.matchedGame ??
                      Game(
                        id: nominee.canonicalGameId ?? nominee.gameId,
                        title: nominee.gameTitle,
                        coverUrl: coverUrl,
                        releaseDate: DateTime(nominee.year),
                        source: nominee.externalProvider ?? 'tga_nominee',
                        externalId: nominee.externalGameId ?? nominee.gameId,
                      );
                });
              },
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
                        : nominee.isOfficialWinner
                            ? AppColors.gold.withValues(alpha: 0.7)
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
                              title: nominee.gameTitle,
                              coverUrl: coverUrl,
                              borderRadius: 5,
                            ),
                          ),
                          if (nominee.isOfficialWinner)
                            const Positioned(
                              top: 5,
                              left: 5,
                              right: 5,
                              child: Align(
                                alignment: Alignment.topLeft,
                                child: _OfficialWinnerBadge(overlay: true),
                              ),
                            ),
                          if (isSelected)
                            const Positioned(
                              bottom: 5,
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
                    const SizedBox(height: 6),
                    Text(
                      nominee.gameTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLibraryGrid(ScrollController scrollCtrl) {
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

    return Column(
      children: [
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
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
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
        const SizedBox(height: 10),
        Expanded(
          child: filtered.isEmpty
              ? PsEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No matching games',
                  message: widget.games.isEmpty
                      ? 'Add games to your library or pick from the Official Nominees tab.'
                      : _filterByReleaseYear
                          ? 'No library games have a ${widget.year} release date. Switch to All Games to pick any title.'
                          : 'Try another search query.',
                  actionLabel:
                      _filterByReleaseYear ? 'Show All Games' : null,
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
                    final isSelected =
                        _isGameSelected(ug.game.title, ug.gameId);
                    final isOfficial = GotyHistoryHelper.isOfficialWinnerTitle(
                      widget.year,
                      ug.game.title,
                      dataset: widget.nominees,
                    );
                    final releaseYear = ug.game.releaseDate?.year;
                    return InkWell(
                      onTap: () => setState(() => _selectedGame = ug.game),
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
                                : isOfficial
                                    ? AppColors.gold.withValues(alpha: 0.7)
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
                                  if (isOfficial)
                                    const Positioned(
                                      top: 5,
                                      left: 5,
                                      right: 5,
                                      child: Align(
                                        alignment: Alignment.topLeft,
                                        child: _OfficialWinnerBadge(
                                          overlay: true,
                                        ),
                                      ),
                                    ),
                                  if (isSelected)
                                    const Positioned(
                                      bottom: 5,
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
      ],
    );
  }
}
