import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

class ExpectationsScreen extends ConsumerStatefulWidget {
  const ExpectationsScreen({super.key});

  @override
  ConsumerState<ExpectationsScreen> createState() => _ExpectationsScreenState();
}

class _ExpectationsScreenState extends ConsumerState<ExpectationsScreen> {
  int _tabIndex = 0; // 0 = All, 1 = Surprises, 2 = Letdowns, 3 = Pending

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final withPrediction =
        library.games.where((g) => g.predictedRating != null).toList();
    final surprises = withPrediction.where((g) => g.isSurprise).toList()
      ..sort((a, b) => b.expectationDelta!.compareTo(a.expectationDelta!));
    final letdowns = withPrediction.where((g) => g.isLetdown).toList()
      ..sort((a, b) => a.expectationDelta!.compareTo(b.expectationDelta!));
    final pending =
        withPrediction.where((g) => g.numericRating == null).toList();
    final resolved =
        withPrediction.where((g) => g.expectationDelta != null).toList();
    final avgDelta = resolved.isEmpty
        ? null
        : resolved.fold<double>(0, (acc, g) => acc + g.expectationDelta!) /
            resolved.length;

    final shown = switch (_tabIndex) {
      1 => surprises,
      2 => letdowns,
      3 => pending,
      _ => [...withPrediction]..sort((a, b) {
          final da = a.expectationDelta?.abs() ?? -1;
          final db = b.expectationDelta?.abs() ?? -1;
          return db.compareTo(da);
        }),
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Expectation vs. Reality')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xxl,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (withPrediction.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppColors.border),
                        bottom: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SummaryCell(
                            value: '${surprises.length}',
                            label: 'Surprises',
                            color: AppColors.success,
                          ),
                        ),
                        Container(width: 1, height: 28, color: AppColors.border),
                        Expanded(
                          child: _SummaryCell(
                            value: '${letdowns.length}',
                            label: 'Letdowns',
                            color: AppColors.error,
                          ),
                        ),
                        Container(width: 1, height: 28, color: AppColors.border),
                        Expanded(
                          child: _SummaryCell(
                            value: avgDelta == null
                                ? '—'
                                : '${avgDelta >= 0 ? '+' : ''}${avgDelta.toStringAsFixed(1)}',
                            label: 'Avg Delta',
                            color: avgDelta == null
                                ? AppColors.textMuted
                                : (avgDelta >= 0
                                    ? AppColors.success
                                    : AppColors.error),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _TabChip(
                        label: 'All (${withPrediction.length})',
                        selected: _tabIndex == 0,
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                      const SizedBox(width: 6),
                      _TabChip(
                        label: 'Surprises (${surprises.length})',
                        selected: _tabIndex == 1,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                      const SizedBox(width: 6),
                      _TabChip(
                        label: 'Letdowns (${letdowns.length})',
                        selected: _tabIndex == 2,
                        onTap: () => setState(() => _tabIndex = 2),
                      ),
                      const SizedBox(width: 6),
                      _TabChip(
                        label: 'Pending (${pending.length})',
                        selected: _tabIndex == 3,
                        onTap: () => setState(() => _tabIndex = 3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (shown.isEmpty)
                  PsEmptyState(
                    icon: Icons.balance_rounded,
                    title: withPrediction.isEmpty
                        ? 'No predictions yet'
                        : 'Nothing in this tab yet',
                    message: withPrediction.isEmpty
                        ? 'Open an unplayed game and predict a 1–10 rating before starting. It locks automatically once you play.'
                        : 'Compare more rated predictions to populate this list.',
                    actionLabel: withPrediction.isEmpty ? 'Browse Library' : null,
                    onAction: withPrediction.isEmpty
                        ? () => context.go('/library')
                        : null,
                  )
                else
                  Column(
                    children: [
                      for (final ug in shown) _ExpectationRow(ug: ug),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpectationRow extends StatelessWidget {
  const _ExpectationRow({required this.ug});
  final UserGame ug;

  @override
  Widget build(BuildContext context) {
    final delta = ug.expectationDelta;
    final deltaColor = delta == null
        ? AppColors.textMuted
        : (delta > 0
            ? AppColors.success
            : (delta < 0 ? AppColors.error : AppColors.textSecondary));

    return InkWell(
      onTap: () => context.push('/game/${ug.gameId}', extra: ug),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            GameCoverImage(
              title: ug.game.title,
              coverUrl: ug.game.coverUrl,
              width: 44,
              height: 58,
              borderRadius: AppSpacing.radiusSm,
              trophyBorder: ug.trophyBorderTier,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ug.game.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Predicted ${ug.predictedRating!.toStringAsFixed(1)}'
                    '${ug.numericRating != null ? '  →  Actual ${ug.numericRating!.toStringAsFixed(1)}' : '  •  Awaiting final rating'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.bgElevated,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                border: Border.all(
                  color: deltaColor.withValues(alpha: 0.65),
                ),
              ),
              child: Text(
                delta == null
                    ? (ug.isPredictionLocked ? 'Locked' : 'Open')
                    : '${delta > 0 ? '+' : ''}${delta.toStringAsFixed(1)}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: deltaColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.psBlueSubtle : AppColors.bgSecondary,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: Border.all(
            color: selected ? AppColors.psBlueBright : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
