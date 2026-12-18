import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

class ReplayListScreen extends ConsumerWidget {
  const ReplayListScreen({super.key});

  Future<void> _pickFromLibrary(BuildContext context, WidgetRef ref) async {
    final games = ref.read(libraryProvider).games;
    if (games.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add games to your library first.')),
      );
      return;
    }

    UserGame? selected = games.first;
    final reasonCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Add to Replay List'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<UserGame>(
                value: selected,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Select Game'),
                items: games
                    .map((g) => DropdownMenuItem(
                          value: g,
                          child: Text(
                            g.game.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (v) => setModalState(() => selected = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Why replay?',
                  hintText: 'e.g. New Game+, PS5 Pro patch, Platinum cleanup',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && selected != null) {
      await ref.read(libraryProvider.notifier).addReplayItem(
            game: selected!.game,
            reason: reasonCtrl.text,
          );
    }
    reasonCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(libraryProvider).replayList;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Replay List'),
        actions: [
          IconButton(
            onPressed: () => _pickFromLibrary(context, ref),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.replay_rounded,
                title: 'No replay candidates yet',
                message:
                    'Queue favorite games for New Game+, harder difficulty runs, or Platinum cleanup.',
                actionLabel: 'Add From Library',
                onAction: () => _pickFromLibrary(context, ref),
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
                      onTap: () => context.push(
                        '/game/${item.gameId}',
                        extra: item.game,
                      ),
                      child: Row(
                        children: [
                          GameCoverImage(
                            title: item.game.title,
                            coverUrl: item.game.coverUrl,
                            width: 52,
                            height: 70,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.game.title,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                if (item.reason.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    item.reason,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove from Replay List',
                            icon: const Icon(
                              Icons.close_rounded,
                              color: AppColors.textMuted,
                            ),
                            onPressed: () => ref
                                .read(libraryProvider.notifier)
                                .removeReplayItem(item.id),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
