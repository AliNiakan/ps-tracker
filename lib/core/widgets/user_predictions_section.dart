import 'package:flutter/material.dart';
import '../../services/metascore_predictions_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'game_cover_image.dart';
import 'ps_badge.dart';

/// Displays a user's Metascore predictions (0–100) on their own profile or a
/// friend's public profile.
class UserPredictionsSection extends StatefulWidget {
  const UserPredictionsSection({
    super.key,
    required this.userId,
    this.title = 'Metascore Predictions',
    this.actionLabel,
    this.onAction,
    this.repository = const SupabaseMetascorePredictionsRepository(),
    this.predictionsOverride,
    this.showEmptyHint = false,
  });

  final String userId;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final MetascorePredictionsRepository repository;

  /// Optional pre-loaded list (handy for tests or local previews).
  final List<UserPredictionEntry>? predictionsOverride;

  /// When true, renders a compact empty card encouraging the user to predict.
  /// When false (e.g. friend profile), hides the section completely if empty.
  final bool showEmptyHint;

  @override
  State<UserPredictionsSection> createState() => _UserPredictionsSectionState();
}

class _UserPredictionsSectionState extends State<UserPredictionsSection> {
  Future<List<UserPredictionEntry>>? _future;

  @override
  void initState() {
    super.initState();
    _initFuture();
  }

  @override
  void didUpdateWidget(covariant UserPredictionsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId ||
        oldWidget.predictionsOverride != widget.predictionsOverride) {
      _initFuture();
    }
  }

  void _initFuture() {
    if (widget.predictionsOverride != null) {
      _future = Future.value(widget.predictionsOverride);
    } else {
      _future = widget.repository.fetchUserPredictions(widget.userId);
    }
  }

  static Color _scoreColor(int score) {
    if (score >= 75) return AppColors.success;
    if (score >= 50) return const Color(0xFFD99A26);
    return AppColors.error;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<UserPredictionEntry>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const SizedBox.shrink();
        }
        final items = snap.data ?? const <UserPredictionEntry>[];

        if (items.isEmpty) {
          if (!widget.showEmptyHint) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(context),
              const SizedBox(height: AppSpacing.sm),
              InkWell(
                onTap: widget.onAction,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.bgSecondary,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.analytics_outlined,
                        size: 20,
                        color: AppColors.psBlueBright,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'No Metascore predictions yet. Tap to predict upcoming PlayStation releases.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        final scored = items.where((p) => p.isScored).toList();
        final exactCount = scored.where((p) => p.error == 0).length;
        final double? avgError = scored.isEmpty
            ? null
            : scored.fold<int>(0, (sum, p) => sum + (p.error ?? 0)) /
                scored.length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _header(context),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                PsBadge(
                  label: '${items.length} Predicted',
                  color: AppColors.psBlueBright,
                  compact: true,
                ),
                if (avgError != null)
                  PsBadge(
                    label: 'Avg Error ±${avgError.toStringAsFixed(1)}',
                    color: AppColors.textSecondary,
                    compact: true,
                  ),
                if (exactCount > 0)
                  PsBadge(
                    label: '$exactCount Exact',
                    color: AppColors.success,
                    compact: true,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: 204,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final entry = items[index];
                  final scoreColor = _scoreColor(entry.predictedScore);
                  return InkWell(
                    onTap: widget.onAction,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    child: Container(
                      width: 126,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.bgSecondary,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: GameCoverImage(
                                    title: entry.title,
                                    coverUrl: entry.coverUrl,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  top: 5,
                                  right: 5,
                                  child: PsBadge(
                                    label: '${entry.predictedScore}',
                                    color: scoreColor,
                                    compact: true,
                                    overlay: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            entry.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (entry.isScored)
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Actual ${entry.actualMetascore}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                Text(
                                  entry.error == 0
                                      ? 'Exact'
                                      : '±${entry.error}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: entry.error == 0
                                        ? AppColors.success
                                        : AppColors.textMuted,
                                  ),
                                ),
                              ],
                            )
                          else
                            const Text(
                              'Pending',
                              style: TextStyle(
                                fontSize: 11,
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
      },
    );
  }

  Widget _header(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        if (widget.actionLabel != null && widget.onAction != null)
          TextButton(
            onPressed: widget.onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(widget.actionLabel!),
          ),
      ],
    );
  }
}
