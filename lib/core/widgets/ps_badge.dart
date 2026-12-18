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
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 11 : 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 10.5 : 11.5,
              fontWeight: FontWeight.w600,
              color: color,
              letterSpacing: 0.2,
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
        TierRank.s => AppColors.tierS,
        TierRank.a => AppColors.tierA,
        TierRank.b => AppColors.tierB,
        TierRank.c => AppColors.tierC,
        TierRank.d => AppColors.tierD,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: _color.withValues(alpha: 0.5)),
      ),
      child: Text(
        compact ? tier.value : tier.label,
        style: TextStyle(
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w700,
          color: _color,
        ),
      ),
    );
  }
}

Color statusColor(GameStatus status) => switch (status) {
      GameStatus.playing => AppColors.psBlueBright,
      GameStatus.completed => AppColors.success,
      GameStatus.platinumed => AppColors.platinum,
      GameStatus.replaying => AppColors.violet,
      GameStatus.backlog => AppColors.textSecondary,
      GameStatus.onHold => AppColors.warning,
      GameStatus.wantToPlay => AppColors.info,
      GameStatus.dropped => AppColors.error,
    };
