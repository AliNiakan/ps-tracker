import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/ps_card.dart';
import '../../providers/library_provider.dart';
import '../../services/export_import_service.dart';
import '../auth/auth_controller.dart';

class BackupRestoreScreen extends ConsumerStatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  ConsumerState<BackupRestoreScreen> createState() =>
      _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends ConsumerState<BackupRestoreScreen> {
  final _service = ExportImportService();
  ImportValidationResult? _validation;
  String? _statusMessage;
  bool _busy = false;

  Future<void> _exportJson() async {
    setState(() => _busy = true);
    try {
      final lib = ref.read(libraryProvider);
      final uid = ref.read(authControllerProvider).userId ?? 'local';
      final json = _service.buildExportJson(
        userId: uid,
        library: lib.games,
        reviews: lib.reviews,
        goals: lib.goals,
        journal: lib.journal,
        anticipated: lib.anticipated,
        wantToPlay: lib.wantToPlay,
        replayList: lib.replayList,
        gotyList: lib.gotyList,
      );
      await _service.shareExportFile(json);
      if (mounted) {
        setState(() {
          _statusMessage =
              'Exported ${lib.games.length} games, ${lib.reviews.length} reviews, and ${lib.goals.length} goals.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Export failed: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAndValidateBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final bytes = result.files.first.bytes;
    if (bytes == null) return;

    final rawJson = utf8.decode(bytes);
    final lib = ref.read(libraryProvider);
    final uid = ref.read(authControllerProvider).userId ??
        AuthController.localPreviewUserId;

    final validated = _service.validateImportJson(
      rawJson: rawJson,
      existingLibrary: lib.games,
      targetUserId: uid,
    );
    setState(() {
      _validation = validated;
      _statusMessage = null;
    });
  }

  Future<void> _confirmImport() async {
    final validated = _validation;
    if (validated == null || !validated.isValid) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Backup Import'),
        content: Text(
          'Import ${validated.newGames.length} new games, ${validated.newGoals.length} goals, and ${validated.newJournalEntries.length} journal entries? '
          'Existing cloud data will NOT be deleted, and ${validated.duplicateGames.length} duplicate games will be skipped.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    setState(() => _busy = true);
    final count =
        await ref.read(libraryProvider.notifier).importValidatedData(validated);
    if (mounted) {
      setState(() {
        _busy = false;
        _validation = null;
        _statusMessage = 'Successfully imported $count items.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Export Personal Data (JSON)',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Download a complete JSON snapshot of your library, ratings, reviews, goals, journal, and lists. Free-tier cloud backends should always be paired with periodic personal exports.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: _busy ? null : _exportJson,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Export JSON Backup'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                PsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Import Validated Backup',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Imports are validated strictly, detect duplicates automatically, and never delete existing cloud data.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _pickAndValidateBackup,
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: const Text('Select JSON Backup File'),
                      ),
                      if (_validation != null) ...[
                        const SizedBox(height: 14),
                        if (!_validation!.isValid)
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.12),
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: _validation!.errors
                                  .map((e) => Text('• $e',
                                      style: const TextStyle(
                                          color: AppColors.error)))
                                  .toList(),
                            ),
                          )
                        else ...[
                          Text(
                            'Validation passed:\n'
                            '• New games to import: ${_validation!.newGames.length}\n'
                            '• Duplicate games skipped: ${_validation!.duplicateGames.length}\n'
                            '• Goals: ${_validation!.newGoals.length} • Journal entries: ${_validation!.newJournalEntries.length}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.success,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            onPressed: _busy ? null : _confirmImport,
                            child: const Text('Confirm Import'),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  PsCard(
                    borderColor: AppColors.psBlueBright.withValues(alpha: 0.5),
                    child: Text(_statusMessage!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
