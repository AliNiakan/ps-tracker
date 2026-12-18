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
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

class WantToPlayScreen extends ConsumerWidget {
  const WantToPlayScreen({super.key});

  Future<void> _showAddDialog(BuildContext context, WidgetRef ref) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var platform = 'PS5';
    var priority = 3;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Add to Want to Play'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Game Title'),
                  validator: (v) => Validators.requiredField(v, label: 'Title'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: platform,
                  decoration: const InputDecoration(labelText: 'Platform'),
                  items: const ['PS5', 'PS4', 'PS3', 'PS Vita']
                      .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                      .toList(),
                  onChanged: (v) => setModalState(() => platform = v ?? 'PS5'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: const [
                    DropdownMenuItem(value: 5, child: Text('5 — Play Next')),
                    DropdownMenuItem(value: 4, child: Text('4 — High')),
                    DropdownMenuItem(value: 3, child: Text('3 — Medium')),
                    DropdownMenuItem(value: 2, child: Text('2 — Low')),
                    DropdownMenuItem(value: 1, child: Text('1 — Someday')),
                  ],
                  onChanged: (v) => setModalState(() => priority = v ?? 3),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
              ],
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
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await ref.read(libraryProvider.notifier).addWantToPlay(
            game: Game(
              id: const Uuid().v4(),
              title: titleCtrl.text.trim(),
              platforms: [platform],
            ),
            platform: platform,
            priority: priority,
            notes: notesCtrl.text,
          );
    }

    titleCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(libraryProvider).wantToPlay;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Want to Play'),
        actions: [
          IconButton(
            onPressed: () => _showAddDialog(context, ref),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.bookmark_border_rounded,
                title: 'Your Want to Play list is empty',
                message:
                    'Save released PlayStation games you plan to pick up and play soon.',
                actionLabel: 'Browse Discover',
                onAction: () => context.go('/discover'),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: PsCard(
                      child: Row(
                        children: [
                          GameCoverImage(
                            title: item.game.title,
                            coverUrl: item.game.coverUrl,
                            width: 56,
                            height: 76,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.game.title,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    PsBadge(
                                      label: item.platform,
                                      color: AppColors.psBlueBright,
                                      compact: true,
                                    ),
                                    PsBadge(
                                      label: 'Priority ${item.priority}/5',
                                      color: AppColors.gold,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                if (item.notes.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    item.notes,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    ElevatedButton.icon(
                                      onPressed: () => ref
                                          .read(libraryProvider.notifier)
                                          .moveWantToPlayToLibrary(
                                            item,
                                            targetStatus: GameStatus.playing,
                                          ),
                                      icon: const Icon(
                                        Icons.play_arrow_rounded,
                                        size: 17,
                                      ),
                                      label: const Text('Start Playing'),
                                    ),
                                    OutlinedButton(
                                      onPressed: () => ref
                                          .read(libraryProvider.notifier)
                                          .moveWantToPlayToLibrary(
                                            item,
                                            targetStatus: GameStatus.backlog,
                                          ),
                                      child: const Text('Move to Backlog'),
                                    ),
                                    TextButton(
                                      onPressed: () => ref
                                          .read(libraryProvider.notifier)
                                          .removeWantToPlay(item.id),
                                      child: const Text('Remove'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddDialog(context, ref),
        backgroundColor: AppColors.psBlue,
        foregroundColor: AppColors.textPrimary,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Game'),
      ),
    );
  }
}
