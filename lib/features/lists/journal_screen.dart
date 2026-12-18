import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../providers/library_provider.dart';
import '../../services/supabase_service.dart';
import '../auth/auth_controller.dart';

class JournalScreen extends ConsumerWidget {
  const JournalScreen({super.key});

  Future<void> _showNewEntryDialog(BuildContext context, WidgetRef ref) async {
    final formKey = GlobalKey<FormState>();
    final gameCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    final imageUrlCtrl = TextEditingController();
    var entryDate = DateTime.now();
    var uploading = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('New Journal Entry'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: gameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Game Title',
                        hintText: 'e.g. Elden Ring',
                      ),
                      validator: (v) =>
                          Validators.requiredField(v, label: 'Game title'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Memory Title',
                        hintText: 'e.g. Finally defeated Malenia!',
                      ),
                      validator: (v) =>
                          Validators.requiredField(v, label: 'Memory title'),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Date'),
                      subtitle: Text(DateFormatters.shortDate(entryDate)),
                      trailing: TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: entryDate,
                            firstDate: DateTime(1994),
                            lastDate: DateTime.now(),
                          );
                          if (picked != null) {
                            setModalState(() => entryDate = picked);
                          }
                        },
                        child: const Text('Change'),
                      ),
                    ),
                    TextFormField(
                      controller: contentCtrl,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Journal Entry',
                        hintText: 'Capture the moment, strategy, or story beat...',
                      ),
                      validator: (v) =>
                          Validators.requiredField(v, label: 'Entry content'),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: imageUrlCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Screenshot / Image URL (optional)',
                            ),
                            validator: Validators.optionalUrl,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Upload Image',
                          onPressed: uploading
                              ? null
                              : () async {
                                  final picker = ImagePicker();
                                  final picked = await picker.pickImage(
                                    source: ImageSource.gallery,
                                    maxWidth: 1600,
                                    imageQuality: 82,
                                  );
                                  if (picked == null) return;
                                  final client = SupabaseService.instance.client;
                                  final uid = ref
                                      .read(authControllerProvider)
                                      .userId;
                                  if (client == null || uid == null) {
                                    if (ctx.mounted) {
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Image upload requires Supabase Storage; paste an image URL in Local Mode.',
                                          ),
                                        ),
                                      );
                                    }
                                    return;
                                  }
                                  setModalState(() => uploading = true);
                                  try {
                                    final bytes = await picked.readAsBytes();
                                    if (bytes.length > 3 * 1024 * 1024) {
                                      throw Exception('Image must be under 3 MB.');
                                    }
                                    final path =
                                        '$uid/${DateTime.now().millisecondsSinceEpoch}_${picked.name}';
                                    await client.storage
                                        .from('journal-images')
                                        .uploadBinary(
                                          path,
                                          bytes,
                                          fileOptions: const FileOptions(
                                            upsert: true,
                                          ),
                                        );
                                    final signedUrl = await client.storage
                                        .from('journal-images')
                                        .createSignedUrl(path, 60 * 60 * 24 * 365);
                                    imageUrlCtrl.text = signedUrl;
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        SnackBar(
                                            content: Text('Upload failed: $e')),
                                      );
                                    }
                                  } finally {
                                    setModalState(() => uploading = false);
                                  }
                                },
                          icon: uploading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Icon(Icons.upload_file_rounded),
                        ),
                      ],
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
              child: const Text('Save Entry'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await ref.read(libraryProvider.notifier).addJournalEntry(
            gameTitle: gameCtrl.text,
            title: titleCtrl.text,
            content: contentCtrl.text,
            entryDate: entryDate,
            imageUrl: imageUrlCtrl.text.trim().isEmpty
                ? null
                : imageUrlCtrl.text.trim(),
          );
    }

    gameCtrl.dispose();
    titleCtrl.dispose();
    contentCtrl.dispose();
    imageUrlCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(libraryProvider).journal;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gaming Journal'),
        actions: [
          IconButton(
            onPressed: () => _showNewEntryDialog(context, ref),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: entries.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.menu_book_outlined,
                title: 'Start your gaming journal',
                message:
                    'Log memorable boss fights, Platinum moments, co-op sessions, and story reflections.',
                actionLabel: 'Write First Entry',
                onAction: () => _showNewEntryDialog(context, ref),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: PsCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${entry.gameTitle} • ${DateFormatters.shortDate(entry.entryDate)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.psBlueBright,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: AppColors.textMuted,
                                ),
                                onPressed: () => ref
                                    .read(libraryProvider.notifier)
                                    .deleteJournalEntry(entry.id),
                              ),
                            ],
                          ),
                          Text(
                            entry.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            entry.content,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          if (entry.imageUrl != null &&
                              entry.imageUrl!.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                              child: CachedNetworkImage(
                                imageUrl: entry.imageUrl!,
                                height: 220,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showNewEntryDialog(context, ref),
        backgroundColor: AppColors.psBlue,
        foregroundColor: AppColors.textPrimary,
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('New Entry'),
      ),
    );
  }
}
