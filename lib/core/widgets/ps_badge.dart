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

  Color get _color => switch (tier) {
        TierRank.goat => AppColors.tierGoat,
        TierRank.s => AppColors.tierS,
        TierRank.a => AppColors.tierA,
        TierRank.b => AppColors.tierB,
        TierRank.c => AppColors.tierC,
        TierRank.d => AppColors.tierD,
      };

  @override
  Widget build(BuildContext context) {
    final isGoat = tier == TierRank.goat;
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
                Icons.workspace_premium_rounded,
                size: compact ? 12 : 14,
                color: const Color(0xFFFFE38E),
              ),
              const SizedBox(width: 3),
              Text(
                tier.value,
                style: TextStyle(
                  fontSize: compact ? 10.5 : 12,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFFFFE8A3),
                  height: 1.15,
                  letterSpacing: 0.7,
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
            compact ? tier.value : tier.label,
            style: TextStyle(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w800,
              color: _color,
              height: 1.15,
              letterSpacing: 0.2,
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
