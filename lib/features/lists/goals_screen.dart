import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../models/lists.dart';
import '../../providers/library_provider.dart';

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  Future<void> _showCreateGoalDialog(BuildContext context, WidgetRef ref) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final targetCtrl = TextEditingController(text: '5');
    var type = GoalType.platinumCount;
    DateTime? deadline;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('New Gaming Goal'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<GoalType>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'Goal Type'),
                    items: GoalType.values
                        .map((t) =>
                            DropdownMenuItem(value: t, child: Text(t.label)))
                        .toList(),
                    onChanged: (v) =>
                        setModalState(() => type = v ?? GoalType.custom),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Goal Title',
                      hintText: 'e.g. Earn 5 Platinum trophies in 2026',
                    ),
                    validator: (v) =>
                        Validators.requiredField(v, label: 'Goal title'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: targetCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Target Count'),
                    validator: (v) {
                      final parsed = int.tryParse(v ?? '');
                      if (parsed == null || parsed < 1) {
                        return 'Enter a target >= 1';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Target Deadline'),
                    subtitle: Text(
                      deadline != null
                          ? DateFormatters.shortDate(deadline)
                          : 'Optional',
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate:
                              DateTime.now().add(const Duration(days: 60)),
                          firstDate: DateTime.now(),
                          lastDate: DateTime(2032),
                        );
                        if (picked != null) {
                          setModalState(() => deadline = picked);
                        }
                      },
                      child: const Text('Pick Date'),
                    ),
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
              child: const Text('Create Goal'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await ref.read(libraryProvider.notifier).addGoal(
            title: titleCtrl.text,
            goalType: type,
            targetValue: int.parse(targetCtrl.text),
            deadline: deadline,
          );
    }

    titleCtrl.dispose();
    targetCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(libraryProvider).goals;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gaming Goals'),
        actions: [
          IconButton(
            onPressed: () => _showCreateGoalDialog(context, ref),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: goals.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.flag_outlined,
                title: 'Set your PlayStation milestones',
                message:
                    'Create goals for Platinum trophies, game completions, or finishing specific titles.',
                actionLabel: 'Create Goal',
                onAction: () => _showCreateGoalDialog(context, ref),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: goals.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final goal = goals[index];
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: PsCard(
                      borderColor: goal.isCompleted
                          ? AppColors.success.withValues(alpha: 0.45)
                          : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              PsBadge(
                                label: goal.goalType.label,
                                color: goal.isCompleted
                                    ? AppColors.success
                                    : AppColors.psBlueBright,
                                compact: true,
                              ),
                              if (goal.deadline != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  'Due ${DateFormatters.shortDate(goal.deadline)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                              const Spacer(),
                              IconButton(
                                tooltip: 'Delete Goal',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: AppColors.textMuted,
                                ),
                                onPressed: () => ref
                                    .read(libraryProvider.notifier)
                                    .deleteGoal(goal.id),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            goal.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: goal.progressRatio,
                                  minHeight: 8,
                                  backgroundColor: AppColors.bgElevated,
                                  color: goal.isCompleted
                                      ? AppColors.success
                                      : AppColors.psBlueBright,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '${goal.currentValue} / ${goal.targetValue}',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              OutlinedButton.icon(
                                onPressed: goal.currentValue > 0
                                    ? () => ref
                                        .read(libraryProvider.notifier)
                                        .updateGoalProgress(
                                            goal, goal.currentValue - 1)
                                    : null,
                                icon: const Icon(Icons.remove_rounded, size: 16),
                                label: const Text('1'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () => ref
                                    .read(libraryProvider.notifier)
                                    .updateGoalProgress(
                                        goal, goal.currentValue + 1),
                                icon: const Icon(Icons.add_rounded, size: 16),
                                label: const Text('1'),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () => ref
                                    .read(libraryProvider.notifier)
                                    .toggleGoalCompleted(goal),
                                icon: Icon(
                                  goal.isCompleted
                                      ? Icons.check_circle_rounded
                                      : Icons.check_circle_outline_rounded,
                                  color: goal.isCompleted
                                      ? AppColors.success
                                      : AppColors.psBlueBright,
                                  size: 18,
                                ),
                                label: Text(
                                  goal.isCompleted
                                      ? 'Completed'
                                      : 'Mark Complete',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateGoalDialog(context, ref),
        backgroundColor: AppColors.psBlue,
        foregroundColor: AppColors.textPrimary,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Goal'),
      ),
    );
  }
}
