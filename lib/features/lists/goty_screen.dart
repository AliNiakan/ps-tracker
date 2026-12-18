import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

class GotyScreen extends ConsumerWidget {
  const GotyScreen({super.key});

  Future<void> _selectGotyDialog(BuildContext context, WidgetRef ref) async {
    final games = ref.read(libraryProvider).games;
    if (games.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add games to your library first.')),
      );
      return;
    }

    var year = DateTime.now().year;
    UserGame selected = games.first;
    final notesCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Select Game of the Year'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                value: year,
                decoration: const InputDecoration(labelText: 'Year'),
                items: List.generate(12, (i) => DateTime.now().year - i)
                    .map((y) => DropdownMenuItem(value: y, child: Text('$y')))
                    .toList(),
                onChanged: (v) =>
                    setModalState(() => year = v ?? DateTime.now().year),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<UserGame>(
                value: selected,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Library Game'),
                items: games
                    .map((g) => DropdownMenuItem(
                          value: g,
                          child: Text(
                            g.game.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setModalState(() => selected = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Why this game won your year',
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
              child: const Text('Save GOTY'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await ref.read(libraryProvider.notifier).setGoty(
            year: year,
            game: selected.game,
            notes: notesCtrl.text,
          );
    }
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gotyList = ref.watch(libraryProvider).gotyList;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Game of the Year'),
        actions: [
          IconButton(
            onPressed: () => _selectGotyDialog(context, ref),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: gotyList.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.workspace_premium_outlined,
                title: 'Crown your personal GOTY',
                message:
                    'Pick your favorite game for each year from your library and showcase it on your profile.',
                actionLabel: 'Select GOTY',
                onAction: () => _selectGotyDialog(context, ref),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: gotyList.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final entry = gotyList[index];
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: PsCard(
                      borderColor: AppColors.gold.withValues(alpha: 0.45),
                      onTap: () => context.push(
                        '/game/${entry.gameId}',
                        extra: entry.game,
                      ),
                      child: Row(
                        children: [
                          GameCoverImage(
                            title: entry.game.title,
                            coverUrl: entry.game.coverUrl,
                            width: 68,
                            height: 92,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                PsBadge(
                                  label: '${entry.year} GOTY',
                                  color: AppColors.gold,
                                  icon: Icons.workspace_premium_rounded,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  entry.game.title,
                                  style:
                                      Theme.of(context).textTheme.titleLarge,
                                ),
                                if (entry.notes.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    entry.notes,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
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
    );
  }
}
