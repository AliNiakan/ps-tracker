import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'trophy_icon.dart';
import '../../models/game.dart';

/// Platinum-count player ranks (separate from game quality ratings / Tier Lists).
/// - 0: Unranked
/// - 1–2: Copper
/// - 3–5: Bronze
/// - 6–9: Silver
/// - 10+: Gold (distinctive deep blue treatment)
enum PlatinumRank {
  unranked('Unranked', 0),
  copper('Copper', 1),
  bronze('Bronze', 3),
  silver('Silver', 6),
  gold('Gold', 10);

  const PlatinumRank(this.label, this.minPlatinums);
  final String label;
  final int minPlatinums;

  static PlatinumRank fromCount(int platinumCount) {
    if (platinumCount >= 10) return PlatinumRank.gold;
    if (platinumCount >= 6) return PlatinumRank.silver;
    if (platinumCount >= 3) return PlatinumRank.bronze;
    if (platinumCount >= 1) return PlatinumRank.copper;
    return PlatinumRank.unranked;
  }

  Color get color => switch (this) {
        PlatinumRank.unranked => AppColors.textMuted,
        PlatinumRank.copper => AppColors.rankCopper,
        PlatinumRank.bronze => AppColors.rankBronze,
        PlatinumRank.silver => AppColors.rankSilver,
        PlatinumRank.gold => AppColors.rankGoldDeepBlueBright,
      };

  Color get surfaceColor => switch (this) {
        PlatinumRank.unranked => AppColors.bgElevated,
        PlatinumRank.copper => const Color(0xFF261812),
        PlatinumRank.bronze => const Color(0xFF261C14),
        PlatinumRank.silver => const Color(0xFF1E2126),
        PlatinumRank.gold => const Color(0xFF10243D),
      };

  Color get borderColor => switch (this) {
        PlatinumRank.unranked => AppColors.border,
        PlatinumRank.copper => const Color(0xFFB8633A),
        PlatinumRank.bronze => const Color(0xFFC2824C),
        PlatinumRank.silver => const Color(0xFFB7C0CB),
        PlatinumRank.gold => const Color(0xFF2F78CC),
      };
}

/// Decorative frame levels for a player's Platinum Collection showcase.
enum PlatinumCollectionLevel {
  basic('Basic', 0),
  bronze('Bronze Frame', 1),
  silver('Silver Frame', 10),
  gold('Gold Frame', 20),
  platinum('Platinum Frame', 40),
  legendary('Legendary Frame', 50);

  const PlatinumCollectionLevel(this.label, this.minPlatinums);
  final String label;
  final int minPlatinums;

  static PlatinumCollectionLevel fromCount(int platinumCount) {
    if (platinumCount >= 50) return PlatinumCollectionLevel.legendary;
    if (platinumCount >= 40) return PlatinumCollectionLevel.platinum;
    if (platinumCount >= 20) return PlatinumCollectionLevel.gold;
    if (platinumCount >= 10) return PlatinumCollectionLevel.silver;
    if (platinumCount >= 1) return PlatinumCollectionLevel.bronze;
    return PlatinumCollectionLevel.basic;
  }

  Color get accentColor => switch (this) {
        PlatinumCollectionLevel.basic => AppColors.textMuted,
        PlatinumCollectionLevel.bronze => AppColors.rankBronze,
        PlatinumCollectionLevel.silver => AppColors.rankSilver,
        PlatinumCollectionLevel.gold => AppColors.gold,
        PlatinumCollectionLevel.platinum => AppColors.platinum,
        PlatinumCollectionLevel.legendary => const Color(0xFFFFE599),
      };
}

/// Compact pill displaying a player's Platinum-count rank.
class PlatinumRankBadge extends StatelessWidget {
  const PlatinumRankBadge({
    super.key,
    required this.platinumCount,
    this.compact = false,
    this.showCount = false,
  });

  final int platinumCount;
  final bool compact;
  final bool showCount;

  @override
  Widget build(BuildContext context) {
    final rank = PlatinumRank.fromCount(platinumCount);
    final isGold = rank == PlatinumRank.gold;
    final text = showCount && platinumCount > 0
        ? '${rank.label} · $platinumCount'
        : rank.label;

    return Tooltip(
      message: platinumCount > 0
          ? 'Platinum Rank: ${rank.label} ($platinumCount earned)'
          : 'Earn 1 Platinum trophy to unlock Copper Rank',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 9,
          vertical: compact ? 3 : 4,
        ),
        decoration: BoxDecoration(
          gradient: isGold
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF102A4A),
                    Color(0xFF1D4F8A),
                    Color(0xFF0E223B),
                  ],
                )
              : null,
          color: isGold ? null : rank.surfaceColor,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: Border.all(
            color: rank.borderColor.withValues(alpha: isGold ? 0.9 : 0.7),
            width: isGold ? 1.2 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TrophySvgIcon(
              type: TrophyType.platinum,
              size: compact ? 12 : 14,
            ),
            const SizedBox(width: 4),
            Text(
              text,
              style: TextStyle(
                fontSize: compact ? 10.5 : 11.5,
                fontWeight: FontWeight.w700,
                color: isGold ? const Color(0xFFD6E9FF) : rank.color,
                letterSpacing: 0.25,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Decorative achievement frame wrapping a user's Platinum Collection shelf.
/// Scales progressively from 0 (Basic) through 50+ (Epic Legendary animated frame).
class PlatinumCollectionFrame extends StatefulWidget {
  const PlatinumCollectionFrame({
    super.key,
    required this.platinumCount,
    required this.child,
    this.padding = const EdgeInsets.all(12),
  });

  final int platinumCount;
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Always true in production; set false in widget tests so `pumpAndSettle()`
  /// does not wait on the infinite rotating frame animation.
  static bool enableAmbientShimmer = true;

  @override
  State<PlatinumCollectionFrame> createState() =>
      _PlatinumCollectionFrameState();
}

class _PlatinumCollectionFrameState extends State<PlatinumCollectionFrame>
    with SingleTickerProviderStateMixin {
  AnimationController? _shimmerCtrl;

  bool get _shouldAnimate {
    final level = PlatinumCollectionLevel.fromCount(widget.platinumCount);
    return (level == PlatinumCollectionLevel.platinum ||
            level == PlatinumCollectionLevel.legendary) &&
        PlatinumCollectionFrame.enableAmbientShimmer;
  }

  @override
  void initState() {
    super.initState();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant PlatinumCollectionFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.platinumCount != widget.platinumCount) {
      _syncController();
    }
  }

  void _syncController() {
    if (_shouldAnimate && _shimmerCtrl == null) {
      final level = PlatinumCollectionLevel.fromCount(widget.platinumCount);
      _shimmerCtrl = AnimationController(
        vsync: this,
        duration: Duration(
          milliseconds: level == PlatinumCollectionLevel.legendary ? 3200 : 4000,
        ),
      )..repeat();
    } else if (!_shouldAnimate && _shimmerCtrl != null) {
      _shimmerCtrl?.dispose();
      _shimmerCtrl = null;
    }
  }

  @override
  void dispose() {
    _shimmerCtrl?.dispose();
    super.dispose();
  }

  List<Color> _gradientColors(PlatinumCollectionLevel level) => switch (level) {
        PlatinumCollectionLevel.basic => const [
            AppColors.border,
            AppColors.border,
          ],
        PlatinumCollectionLevel.bronze => const [
            Color(0xFFE3A675),
            Color(0xFFA26032),
            Color(0xFFD99562),
            Color(0xFF7B4420),
          ],
        PlatinumCollectionLevel.silver => const [
            Color(0xFFF2F5F8),
            Color(0xFF9EA7B3),
            Color(0xFFDCE3EB),
            Color(0xFF737C88),
          ],
        PlatinumCollectionLevel.gold => const [
            Color(0xFFFFF0B8),
            Color(0xFFD7A02C),
            Color(0xFFF6D26A),
            Color(0xFF936614),
          ],
        PlatinumCollectionLevel.platinum => const [
            Color(0xFFF4F9FF),
            Color(0xFFAFC6E3),
            Color(0xFF478EE2),
            Color(0xFFE9F3FF),
            Color(0xFF83A0C4),
          ],
        PlatinumCollectionLevel.legendary => const [
            Color(0xFFFFF5CC),
            Color(0xFFE2AE35),
            Color(0xFFF0F7FF),
            Color(0xFF2D7FE0),
            Color(0xFFFFD86B),
            Color(0xFF8BB7EB),
          ],
      };

  double _borderThickness(PlatinumCollectionLevel level) => switch (level) {
        PlatinumCollectionLevel.basic => 1.0,
        PlatinumCollectionLevel.bronze => 1.5,
        PlatinumCollectionLevel.silver => 1.8,
        PlatinumCollectionLevel.gold => 2.2,
        PlatinumCollectionLevel.platinum => 2.6,
        PlatinumCollectionLevel.legendary => 3.2,
      };

  @override
  Widget build(BuildContext context) {
    final level = PlatinumCollectionLevel.fromCount(widget.platinumCount);
    final colors = _gradientColors(level);
    final thickness = _borderThickness(level);
    final isLegendary = level == PlatinumCollectionLevel.legendary;
    final isPlatinum = level == PlatinumCollectionLevel.platinum;

    Widget buildFramed(double t) {
      final angle = t * 2 * math.pi;
      return Container(
        padding: EdgeInsets.all(thickness),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          gradient: (isPlatinum || isLegendary)
              ? SweepGradient(
                  center: Alignment.center,
                  transform: GradientRotation(angle),
                  colors: [...colors, colors.first],
                )
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
          boxShadow: isLegendary
              ? const [
                  BoxShadow(
                    color: Color(0x40D7A63B),
                    blurRadius: 12,
                    spreadRadius: 0,
                  ),
                  BoxShadow(
                    color: Color(0x2E3B8CE6),
                    blurRadius: 16,
                    spreadRadius: 0,
                  ),
                ]
              : (isPlatinum
                  ? const [
                      BoxShadow(
                        color: Color(0x336BA8F0),
                        blurRadius: 9,
                        spreadRadius: 0,
                      ),
                    ]
                  : null),
        ),
        child: Container(
          padding: widget.padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              (AppSpacing.radiusMd - thickness).clamp(4.0, AppSpacing.radiusMd),
            ),
            color: AppColors.bgSecondary,
            border: (isLegendary || isPlatinum)
                ? Border.all(
                    color: isLegendary
                        ? const Color(0x44FFE599)
                        : const Color(0x33C7E0FF),
                    width: 0.7,
                  )
                : null,
          ),
          child: widget.child,
        ),
      );
    }

    final ctrl = _shimmerCtrl;
    if (ctrl == null) {
      return buildFramed(0.35);
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: ctrl,
        builder: (_, __) => buildFramed(ctrl.value),
      ),
    );
  }
}
