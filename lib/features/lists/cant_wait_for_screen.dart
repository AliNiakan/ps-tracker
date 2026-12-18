import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../providers/library_provider.dart';

class CantWaitForScreen extends ConsumerWidget {
  const CantWaitForScreen({super.key});

  Future<void> _showAddDialog(BuildContext context, WidgetRef ref) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final coverCtrl = TextEditingController();
    final windowCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var platform = 'PS5';
    var priority = 5;
    DateTime? selectedDate;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text("Add to Can't Wait For"),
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
                      hintText: 'e.g. Ghost of Yōtei',
                    ),
                    validator: (v) =>
                        Validators.requiredField(v, label: 'Title'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: platform,
                    decoration: const InputDecoration(labelText: 'Platform'),
                    items: const ['PS5', 'PS4', 'PS VR2']
                        .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                        .toList(),
                    onChanged: (v) => setModalState(() => platform = v ?? 'PS5'),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Expected Release Date'),
                    subtitle: Text(
                      selectedDate != null
                          ? DateFormatters.shortDate(selectedDate)
                          : 'Optional — enables countdown',
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate:
                              DateTime.now().add(const Duration(days: 90)),
                          firstDate: DateTime.now(),
                          lastDate: DateTime(2032),
                        );
                        if (picked != null) {
                          setModalState(() => selectedDate = picked);
                        }
                      },
                      child: const Text('Pick Date'),
                    ),
                  ),
                  TextFormField(
                    controller: windowCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Release Window (if no exact date)',
                      hintText: 'e.g. Fall 2026',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: priority,
                    decoration:
                        const InputDecoration(labelText: 'Anticipation Priority'),
                    items: const [
                      DropdownMenuItem(value: 5, child: Text('5 — Day One Must-Play')),
                      DropdownMenuItem(value: 4, child: Text('4 — Very Excited')),
                      DropdownMenuItem(value: 3, child: Text('3 — Looking Forward')),
                      DropdownMenuItem(value: 2, child: Text('2 — Curious')),
                      DropdownMenuItem(value: 1, child: Text('1 — On Radar')),
                    ],
                    onChanged: (v) => setModalState(() => priority = v ?? 3),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: coverCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Cover URL (optional)',
                    ),
                    validator: Validators.optionalUrl,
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

    if (confirmed == true) {
      await ref.read(libraryProvider.notifier).addAnticipatedGame(
            title: titleCtrl.text,
            coverUrl: coverCtrl.text,
            expectedReleaseDate: selectedDate,
            releaseWindowLabel: windowCtrl.text.trim().isEmpty
                ? null
                : windowCtrl.text.trim(),
            platform: platform,
            priority: priority,
            notes: notesCtrl.text,
          );
    }

    titleCtrl.dispose();
    coverCtrl.dispose();
    windowCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(libraryProvider).anticipated;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Can't Wait For"),
        actions: [
          IconButton(
            tooltip: 'Add Anticipated Game',
            onPressed: () => _showAddDialog(context, ref),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.upcoming_outlined,
                title: 'Track upcoming PlayStation releases',
                message:
                    "Keep unreleased games you're genuinely excited for separate from your playable backlog.",
                actionLabel: 'Add Anticipated Game',
                onAction: () => _showAddDialog(context, ref),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                final releaseLabel = item.expectedReleaseDate != null
                    ? DateFormatters.countdownLabel(item.expectedReleaseDate)
                    : (item.releaseWindowLabel ?? 'Release window TBA');
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: PsCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GameCoverImage(
                            title: item.title,
                            coverUrl: item.coverUrl,
                            width: 64,
                            height: 86,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    PsBadge(
                                      label: item.platform,
                                      color: AppColors.psBlueBright,
                                      compact: true,
                                    ),
                                    PsBadge(
                                      label: releaseLabel,
                                      color: AppColors.violet,
                                      icon: Icons.schedule_rounded,
                                      compact: true,
                                    ),
                                    PsBadge(
                                      label: 'Hype ${item.priority}/5',
                                      color: AppColors.gold,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                if (item.notes.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    item.notes,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => ref
                                          .read(libraryProvider.notifier)
                                          .moveAnticipatedToLibrary(item),
                                      icon: const Icon(
                                        Icons.drive_file_move_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Move to Library'),
                                    ),
                                    TextButton(
                                      onPressed: () => ref
                                          .read(libraryProvider.notifier)
                                          .removeAnticipatedGame(item.id),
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
