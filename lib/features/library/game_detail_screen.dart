import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/game.dart';
import '../../models/review.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

class GameDetailScreen extends ConsumerStatefulWidget {
  const GameDetailScreen({
    super.key,
    required this.gameId,
    this.initialUserGame,
    this.initialGame,
  });

  final String gameId;
  final UserGame? initialUserGame;
  final Game? initialGame;

  @override
  ConsumerState<GameDetailScreen> createState() => _GameDetailScreenState();
}

class _GameDetailScreenState extends ConsumerState<GameDetailScreen> {
  final _notesCtrl = TextEditingController();
  bool _notesInitialized = false;

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _showReviewDialog(
    Game game,
    UserGame? ug,
    GameReview? existing,
  ) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final bodyCtrl = TextEditingController(text: existing?.body ?? '');
    var hasSpoilers = existing?.hasSpoilers ?? false;
    var rating = existing?.numericRating ?? ug?.numericRating ?? 8.0;
    var tier = existing?.tier ?? ug?.tier;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(existing == null ? 'Write Review' : 'Edit Review'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Review Headline',
                        hintText: 'Summarize your experience',
                      ),
                      validator: (v) =>
                          Validators.requiredField(v, label: 'Headline'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: bodyCtrl,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Review',
                        hintText: 'Thoughts on gameplay, story, trophies...',
                      ),
                      validator: (v) =>
                          Validators.requiredField(v, label: 'Review text'),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          'Rating: ${rating.toStringAsFixed(1)} / 10',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        DropdownButton<TierRank?>(
                          value: tier,
                          hint: const Text('Tier'),
                          items: [
                            const DropdownMenuItem<TierRank?>(
                              value: null,
                              child: Text('No Tier'),
                            ),
                            ...TierRank.values.map(
                              (t) => DropdownMenuItem<TierRank?>(
                                value: t,
                                child: Text(t.label),
                              ),
                            ),
                          ],
                          onChanged: (v) => setModalState(() => tier = v),
                        ),
                      ],
                    ),
                    Slider(
                      value: rating,
                      min: 1.0,
                      max: 10.0,
                      divisions: 18,
                      activeColor: AppColors.psBlueBright,
                      label: rating.toStringAsFixed(1),
                      onChanged: (v) => setModalState(
                        () => rating = (v * 2).round() / 2.0,
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: hasSpoilers,
                      onChanged: (v) =>
                          setModalState(() => hasSpoilers = v ?? false),
                      title: const Text('Contains Story Spoilers'),
                    ),
                  ],
                ),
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
              child: const Text('Save Review'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      await ref.read(libraryProvider.notifier).saveReview(
            game: game,
            title: titleCtrl.text,
            body: bodyCtrl.text,
            numericRating: rating,
            tier: tier,
            hasSpoilers: hasSpoilers,
          );
      await ref.read(libraryProvider.notifier).addOrUpdateGame(
            game: game,
            status: ug?.status ?? GameStatus.completed,
            platform: ug?.platform ??
                (game.platforms.isEmpty ? 'PS5' : game.platforms.first),
            numericRating: rating,
            tier: tier,
          );
    }

    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final libraryState = ref.watch(libraryProvider);
    final userGame = libraryState.games.cast<UserGame?>().firstWhere(
          (g) => g?.gameId == widget.gameId,
          orElse: () => widget.initialUserGame,
        );
    final game = userGame?.game ??
        widget.initialGame ??
        Game(id: widget.gameId, title: 'Game Details');

    if (!_notesInitialized && userGame != null) {
      _notesCtrl.text = userGame.notes;
      _notesInitialized = true;
    }

    final review = libraryState.reviews.cast<GameReview?>().firstWhere(
          (r) => r?.gameId == game.id,
          orElse: () => null,
        );
    final isFeatured = libraryState.featuredTrophies.any(
      (f) => f.gameId == game.id || f.gameTitle == game.title,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(game.title),
        actions: [
          if (userGame != null)
            IconButton(
              tooltip: 'Remove from Library',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Remove from Library?'),
                    content: Text(
                      'Remove ${game.title} from your personal library? Your reviews remain until deleted.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Remove'),
                      ),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  await ref
                      .read(libraryProvider.notifier)
                      .removeGame(userGame.id, userGame.gameId);
                  if (context.mounted) context.pop();
                }
              },
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header card
                PsCard(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 600;
                      final cover = GameCoverImage(
                        title: game.title,
                        coverUrl: game.coverUrl,
                        width: wide ? 155 : 112,
                        height: wide ? 210 : 152,
                      );
                      final details = Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final p in game.platforms)
                                  PsBadge(
                                    label: p,
                                    color: AppColors.psBlueBright,
                                    compact: true,
                                  ),
                                VerificationSourceBadge(
                                  isPsnVerified: userGame?.isPsnVerified ?? false,
                                  compact: true,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              game.title,
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            if (game.developer != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                '${game.developer}${game.publisher != null ? ' • ${game.publisher}' : ''}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                            const SizedBox(height: 6),
                            Text(
                              'Release: ${DateFormatters.shortDate(game.releaseDate)}'
                              '${game.metacriticScore != null ? ' • Metascore: ${game.metacriticScore}' : ''}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (game.genres.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: game.genres
                                    .map((g) => PsBadge(
                                          label: g,
                                          color: AppColors.textSecondary,
                                          compact: true,
                                        ))
                                    .toList(),
                              ),
                            ],
                            if (game.summary != null &&
                                game.summary!.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text(
                                game.summary!,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ],
                        ),
                      );
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          cover,
                          const SizedBox(width: AppSpacing.md),
                          details,
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Library tracking & rating
                PsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            userGame != null
                                ? 'Personal Tracking'
                                : 'Add to Your Library',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const Spacer(),
                          if (userGame == null)
                            ElevatedButton.icon(
                              onPressed: () => ref
                                  .read(libraryProvider.notifier)
                                  .addOrUpdateGame(
                                    game: game,
                                    status: GameStatus.playing,
                                    platform: game.platforms.isEmpty
                                        ? 'PS5'
                                        : game.platforms.first,
                                  ),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Add to Library'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: 190,
                            child: DropdownButtonFormField<GameStatus>(
                              value: userGame?.status ?? GameStatus.backlog,
                              decoration:
                                  const InputDecoration(labelText: 'Status'),
                              items: GameStatus.values
                                  .map((s) => DropdownMenuItem(
                                      value: s, child: Text(s.label)))
                                  .toList(),
                              onChanged: (s) async {
                                if (s == null) return;
                                await ref
                                    .read(libraryProvider.notifier)
                                    .addOrUpdateGame(
                                      game: game,
                                      status: s,
                                      platform: userGame?.platform ??
                                          (game.platforms.isEmpty
                                              ? 'PS5'
                                              : game.platforms.first),
                                      numericRating: userGame?.numericRating,
                                      tier: userGame?.tier,
                                      notes: _notesCtrl.text,
                                    );
                              },
                            ),
                          ),
                          SizedBox(
                            width: 150,
                            child: DropdownButtonFormField<String>(
                              value: userGame?.platform ??
                                  (game.platforms.isEmpty
                                      ? 'PS5'
                                      : game.platforms.first),
                              decoration:
                                  const InputDecoration(labelText: 'Platform'),
                              items: const ['PS5', 'PS4', 'PS3', 'PS Vita', 'PSP']
                                  .map((p) =>
                                      DropdownMenuItem(value: p, child: Text(p)))
                                  .toList(),
                              onChanged: (p) async {
                                if (p == null) return;
                                await ref
                                    .read(libraryProvider.notifier)
                                    .addOrUpdateGame(
                                      game: game,
                                      status:
                                          userGame?.status ?? GameStatus.backlog,
                                      platform: p,
                                      numericRating: userGame?.numericRating,
                                      tier: userGame?.tier,
                                      notes: _notesCtrl.text,
                                    );
                              },
                            ),
                          ),
                          SizedBox(
                            width: 160,
                            child: DropdownButtonFormField<TierRank?>(
                              value: userGame?.tier,
                              decoration:
                                  const InputDecoration(labelText: 'Tier Rank'),
                              items: [
                                const DropdownMenuItem<TierRank?>(
                                  value: null,
                                  child: Text('Unranked'),
                                ),
                                ...TierRank.values.map((t) =>
                                    DropdownMenuItem<TierRank?>(
                                        value: t, child: Text(t.label))),
                              ],
                              onChanged: (t) async {
                                await ref
                                    .read(libraryProvider.notifier)
                                    .addOrUpdateGame(
                                      game: game,
                                      status:
                                          userGame?.status ?? GameStatus.backlog,
                                      platform: userGame?.platform ??
                                          (game.platforms.isEmpty
                                              ? 'PS5'
                                              : game.platforms.first),
                                      numericRating: userGame?.numericRating,
                                      tier: t,
                                      clearTier: t == null,
                                      notes: _notesCtrl.text,
                                    );
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text(
                            'Numeric Rating: ${userGame?.numericRating?.toStringAsFixed(1) ?? 'Unrated'}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          if (userGame?.numericRating != null)
                            TextButton(
                              onPressed: () => ref
                                  .read(libraryProvider.notifier)
                                  .addOrUpdateGame(
                                    game: game,
                                    status:
                                        userGame?.status ?? GameStatus.backlog,
                                    platform: userGame?.platform ?? 'PS5',
                                    clearRating: true,
                                    tier: userGame?.tier,
                                    notes: _notesCtrl.text,
                                  ),
                              child: const Text('Clear'),
                            ),
                        ],
                      ),
                      Slider(
                        value: userGame?.numericRating ?? 7.0,
                        min: 1.0,
                        max: 10.0,
                        divisions: 18,
                        activeColor: AppColors.gold,
                        label: (userGame?.numericRating ?? 7.0).toStringAsFixed(1),
                        onChanged: (val) async {
                          final snapped = (val * 2).round() / 2.0;
                          await ref
                              .read(libraryProvider.notifier)
                              .addOrUpdateGame(
                                game: game,
                                status: userGame?.status ?? GameStatus.playing,
                                platform: userGame?.platform ??
                                    (game.platforms.isEmpty
                                        ? 'PS5'
                                        : game.platforms.first),
                                numericRating: snapped,
                                tier: userGame?.tier,
                                notes: _notesCtrl.text,
                              );
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Personal Notes',
                          hintText: 'Trophy tips, build notes, or thoughts...',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              await ref
                                  .read(libraryProvider.notifier)
                                  .addOrUpdateGame(
                                    game: game,
                                    status:
                                        userGame?.status ?? GameStatus.backlog,
                                    platform: userGame?.platform ??
                                        (game.platforms.isEmpty
                                            ? 'PS5'
                                            : game.platforms.first),
                                    numericRating: userGame?.numericRating,
                                    tier: userGame?.tier,
                                    notes: _notesCtrl.text,
                                  );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Notes saved to library.')),
                                );
                              }
                            },
                            icon: const Icon(Icons.save_outlined, size: 17),
                            label: const Text('Save Notes'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await ref
                                  .read(libraryProvider.notifier)
                                  .addWantToPlay(
                                    game: game,
                                    platform: game.platforms.isEmpty
                                        ? 'PS5'
                                        : game.platforms.first,
                                  );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Added to Want to Play')),
                                );
                              }
                            },
                            icon: const Icon(Icons.bookmark_add_outlined,
                                size: 17),
                            label: const Text('Want to Play'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await ref
                                  .read(libraryProvider.notifier)
                                  .addReplayItem(game: game);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Added to Replay List')),
                                );
                              }
                            },
                            icon: const Icon(Icons.replay_rounded, size: 17),
                            label: const Text('Replay List'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await ref.read(libraryProvider.notifier).setGoty(
                                    year: DateTime.now().year,
                                    game: game,
                                  );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Selected as ${DateTime.now().year} Game of the Year',
                                    ),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.workspace_premium_outlined,
                                size: 17),
                            label: Text('Set ${DateTime.now().year} GOTY'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Trophy Summary Card
                if (userGame != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  PsCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Trophy Progress',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const Spacer(),
                            if (userGame.playtimeMinutes != null)
                              Text(
                                'Playtime: ${DateFormatters.formatPlaytime(userGame.playtimeMinutes)}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TrophyCountsRow(
                          platinum: userGame.earnedPlatinum,
                          gold: userGame.earnedGold,
                          silver: userGame.earnedSilver,
                          bronze: userGame.earnedBronze,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: LinearProgressIndicator(
                                value: userGame.trophyProgress / 100,
                                minHeight: 7,
                                backgroundColor: AppColors.bgElevated,
                                color: AppColors.psBlueBright,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '${userGame.trophyProgress}%',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        if (userGame.status == GameStatus.platinumed ||
                            userGame.earnedPlatinum > 0) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => ref
                                .read(libraryProvider.notifier)
                                .toggleFeaturedTrophy(userGame),
                            icon: Icon(
                              isFeatured
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 18,
                              color: AppColors.platinum,
                            ),
                            label: Text(
                              isFeatured
                                  ? 'Featured on Profile Showcase'
                                  : 'Feature Platinum on Profile',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                // Personal Review Section
                const SizedBox(height: AppSpacing.md),
                PsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Personal Review',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const Spacer(),
                          ElevatedButton.icon(
                            onPressed: () =>
                                _showReviewDialog(game, userGame, review),
                            icon: Icon(
                              review == null
                                  ? Icons.rate_review_outlined
                                  : Icons.edit_outlined,
                              size: 17,
                            ),
                            label: Text(
                                review == null ? 'Write Review' : 'Edit Review'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (review == null)
                        Text(
                          'You have not reviewed ${game.title} yet.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        )
                      else ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                review.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            if (review.hasSpoilers)
                              const PsBadge(
                                label: 'Spoilers',
                                color: AppColors.warning,
                                compact: true,
                              ),
                            if (review.numericRating != null) ...[
                              const SizedBox(width: 8),
                              PsBadge(
                                label:
                                    '${review.numericRating!.toStringAsFixed(1)}/10',
                                color: AppColors.gold,
                                compact: true,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Reviewed ${DateFormatters.shortDate(review.reviewedAt)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          review.body,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => ref
                                .read(libraryProvider.notifier)
                                .deleteReview(review.id),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 17,
                              color: AppColors.error,
                            ),
                            label: const Text(
                              'Delete Review',
                              style: TextStyle(color: AppColors.error),
                            ),
                          ),
                        ),
                      ],
                    ],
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
