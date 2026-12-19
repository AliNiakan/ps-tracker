import 'package:flutter/material.dart';
import '../../models/user_game.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'ps_badge.dart';

class RatingStyle {
  const RatingStyle({
    required this.color,
    required this.label,
    required this.tier,
    required this.icon,
  });

  final Color color;
  final String label;
  final TierRank tier;
  final IconData icon;

  static RatingStyle forScore(double score) {
    if (score >= 10.0) {
      return const RatingStyle(
        color: AppColors.tierGoat,
        label: 'GOAT',
        tier: TierRank.goat,
        icon: Icons.workspace_premium_rounded,
      );
    }
    if (score >= 9.0) {
      return const RatingStyle(
        color: AppColors.tierS,
        label: 'Masterpiece',
        tier: TierRank.s,
        icon: Icons.auto_awesome_rounded,
      );
    }
    if (score >= 7.5) {
      return const RatingStyle(
        color: AppColors.tierA,
        label: 'Great',
        tier: TierRank.a,
        icon: Icons.thumb_up_alt_rounded,
      );
    }
    if (score >= 5.5) {
      return const RatingStyle(
        color: AppColors.tierB,
        label: 'Solid',
        tier: TierRank.b,
        icon: Icons.check_circle_rounded,
      );
    }
    if (score >= 3.5) {
      return const RatingStyle(
        color: AppColors.tierC,
        label: 'Mixed',
        tier: TierRank.c,
        icon: Icons.remove_circle_outline_rounded,
      );
    }
    return const RatingStyle(
      color: AppColors.tierD,
      label: 'Poor',
      tier: TierRank.d,
      icon: Icons.thumb_down_alt_outlined,
    );
  }
}

/// Crisp color-graded rating pill for cards and lists.
class RatingBadge extends StatelessWidget {
  const RatingBadge({
    super.key,
    required this.rating,
    this.compact = false,
    this.showLabel = false,
  });

  final double rating;
  final bool compact;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final style = RatingStyle.forScore(rating);
    final isGoat = rating >= 10.0;
    final text = isGoat
        ? (compact ? '10 GOAT' : '10.0 • GOAT')
        : (showLabel
            ? '${rating.toStringAsFixed(1)} • ${style.label}'
            : rating.toStringAsFixed(1));

    if (isGoat) {
      return Container(
        padding: const EdgeInsets.all(1.2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm + 1),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFF0B8),
              Color(0xFFD9A32A),
              Color(0xFFFFE184),
              Color(0xFFA97918),
            ],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x55D4A02E),
              blurRadius: 6,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 10,
            vertical: compact ? 3 : 4,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF281F0C),
                Color(0xFF141007),
                Color(0xFF1D1609),
              ],
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                style.icon,
                size: compact ? 12 : 14,
                color: const Color(0xFFFFE38E),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 10.5 : 12,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFFFFE8A3),
                    height: 1.15,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: const Color(0xF2101319),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(
          color: style.color.withValues(alpha: 0.78),
          width: 1.2,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            style.icon,
            size: compact ? 12 : 14,
            color: style.color,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 11 : 12.5,
                fontWeight: FontWeight.w800,
                color: style.color,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Smooth, zero-lag rating picker: drags locally at 120fps and commits only on release or quick-tap.
class FancyRatingPicker extends StatefulWidget {
  const FancyRatingPicker({
    super.key,
    required this.initialRating,
    required this.onCommit,
    this.onClear,
  });

  final double? initialRating;
  final ValueChanged<double> onCommit;
  final VoidCallback? onClear;

  @override
  State<FancyRatingPicker> createState() => _FancyRatingPickerState();
}

class _FancyRatingPickerState extends State<FancyRatingPicker> {
  double? _draft;
  bool _dragging = false;

  @override
  void didUpdateWidget(covariant FancyRatingPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.initialRating != widget.initialRating) {
      _draft = widget.initialRating;
    }
  }

  @override
  void initState() {
    super.initState();
    _draft = widget.initialRating;
  }

  @override
  Widget build(BuildContext context) {
    final activeScore = _draft ?? 7.5;
    final style = RatingStyle.forScore(activeScore);
    final isRated = _draft != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bgElevated,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(
          color: isRated
              ? style.color.withValues(alpha: 0.45)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: style.color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(
                    color: style.color.withValues(alpha: 0.55),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(style.icon, size: 18, color: style.color),
                    const SizedBox(width: 6),
                    Text(
                      isRated ? activeScore.toStringAsFixed(1) : '—',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: style.color,
                      ),
                    ),
                    Text(
                      ' / 10',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: style.color.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isRated ? style.label : 'Not Rated Yet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isRated ? style.color : AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      isRated
                          ? 'Auto: ${style.tier.label}'
                          : 'Drag slider or tap a score',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (isRated) ...[
                const SizedBox(width: 6),
                TierBadge(tier: style.tier, compact: true),
                if (widget.onClear != null) ...[
                  const SizedBox(width: 4),
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Clear Rating',
                      onPressed: () {
                        setState(() => _draft = null);
                        widget.onClear!();
                      },
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
          const SizedBox(height: 10),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: style.color,
              inactiveTrackColor: AppColors.bgSecondary,
              thumbColor: style.color,
              overlayColor: style.color.withValues(alpha: 0.16),
              trackHeight: 6,
            ),
            child: Slider(
              value: activeScore,
              min: 1.0,
              max: 10.0,
              divisions: 18,
              label: '${activeScore.toStringAsFixed(1)} (${style.tier.value})',
              onChangeStart: (_) => _dragging = true,
              onChanged: (val) {
                final snapped = (val * 2).round() / 2.0;
                setState(() => _draft = snapped);
              },
              onChangeEnd: (val) {
                _dragging = false;
                final snapped = (val * 2).round() / 2.0;
                setState(() => _draft = snapped);
                widget.onCommit(snapped);
              },
            ),
          ),
          const SizedBox(height: 6),
          // Color legend & 1-tap quick score presets
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in const [
                2.0,
                4.0,
                6.0,
                7.5,
                8.5,
                9.0,
                9.5,
                10.0,
              ])
                _QuickScorePill(
                  score: preset,
                  selected: _draft == preset,
                  onTap: () {
                    setState(() => _draft = preset);
                    widget.onCommit(preset);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickScorePill extends StatelessWidget {
  const _QuickScorePill({
    required this.score,
    required this.selected,
    required this.onTap,
  });

  final double score;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = RatingStyle.forScore(score);
    final label = score == 10.0 ? '10 GOAT' : score.toStringAsFixed(score % 1 == 0 ? 0 : 1);
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? style.color.withValues(alpha: 0.24)
              : AppColors.bgSecondary,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: Border.all(
            color: selected
                ? style.color
                : style.color.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: style.color,
          ),
        ),
      ),
    );
  }
}
