import 'package:flutter/material.dart';
import '../../models/user_game.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class PsBadge extends StatelessWidget {
  const PsBadge({
    super.key,
    required this.label,
    this.color = AppColors.psBlue,
    this.icon,
    this.compact = false,
    this.overlay = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool compact;
  final bool overlay;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: overlay
            ? const Color(0xF0101319)
            : color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(
          color: color.withValues(alpha: overlay ? 0.55 : 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 11 : 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 10.5 : 11.5,
                fontWeight: FontWeight.w600,
                color: color,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class VerificationSourceBadge extends StatelessWidget {
  const VerificationSourceBadge({
    super.key,
    required this.isPsnVerified,
    this.compact = false,
  });

  final bool isPsnVerified;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return PsBadge(
      label: isPsnVerified ? 'PSN Verified' : 'Manual Entry',
      color: isPsnVerified ? AppColors.psBlueBright : AppColors.textSecondary,
      icon: isPsnVerified ? Icons.verified_rounded : Icons.edit_note_rounded,
      compact: compact,
    );
  }
}

class TierBadge extends StatelessWidget {
  const TierBadge({super.key, required this.tier, this.compact = false});

  final TierRank tier;
  final bool compact;

  Color get _color => switch (tier.canonical) {
        TierRank.goat => AppColors.platinumHighlight,
        TierRank.s => AppColors.gold,
        TierRank.a => AppColors.rankSilver,
        TierRank.b => AppColors.rankBronze,
        _ => AppColors.rankCopper,
      };

  @override
  Widget build(BuildContext context) {
    final isPlatRank = tier.canonical == TierRank.goat;
    if (isPlatRank) {
      return Container(
        padding: const EdgeInsets.all(1.2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm + 1),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFF5FAFF),
              Color(0xFFA9C5E6),
              Color(0xFF4A93E2),
              Color(0xFFD6E8FF),
            ],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x444A93E2),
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
                Color(0xFF1A2D46),
                Color(0xFF0E1826),
                Color(0xFF14243B),
              ],
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.workspace_premium_rounded,
                size: compact ? 12 : 14,
                color: const Color(0xFFEBF4FF),
              ),
              const SizedBox(width: 3),
              Text(
                tier.displayName,
                style: TextStyle(
                  fontSize: compact ? 10.5 : 12,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFF0F6FF),
                  height: 1.15,
                  letterSpacing: 0.4,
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
        color: const Color(0xF2121215),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(
          color: _color.withValues(alpha: 0.8),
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
          Text(
            tier.displayName,
            style: TextStyle(
              fontSize: compact ? 10.5 : 12,
              fontWeight: FontWeight.w800,
              color: _color,
              height: 1.15,
              letterSpacing: 0.25,
            ),
          ),
        ],
      ),
    );
  }
}

Color statusColor(GameStatus status) => switch (status) {
      GameStatus.none => AppColors.textMuted,
      GameStatus.playing => AppColors.psBlueBright,
      GameStatus.completed => AppColors.success,
      GameStatus.platinumed => AppColors.platinum,
      GameStatus.replaying => AppColors.psBlue,
      GameStatus.backlog => AppColors.textSecondary,
      GameStatus.onHold => AppColors.warning,
      GameStatus.wantToPlay => AppColors.info,
      GameStatus.dropped => AppColors.error,
    };
