import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../models/game.dart';
import '../theme/app_colors.dart';
import '../utils/date_formatters.dart';

class TrophySvgIcon extends StatelessWidget {
  const TrophySvgIcon({
    super.key,
    required this.type,
    this.size = 20,
  });

  final TrophyType type;
  final double size;

  String get _asset => switch (type) {
        TrophyType.platinum => 'assets/svg/trophy_platinum.svg',
        TrophyType.gold => 'assets/svg/trophy_gold.svg',
        TrophyType.silver => 'assets/svg/trophy_silver.svg',
        TrophyType.bronze => 'assets/svg/trophy_bronze.svg',
      };

  @override
  Widget build(BuildContext context) {
    if (type == TrophyType.platinum) {
      return Image.asset(
        'assets/images/platinum_trophy.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => SvgPicture.asset(
          _asset,
          width: size,
          height: size,
        ),
      );
    }
    return SvgPicture.asset(
      _asset,
      width: size,
      height: size,
    );
  }
}

class TrophyCountsRow extends StatelessWidget {
  const TrophyCountsRow({
    super.key,
    required this.platinum,
    required this.gold,
    required this.silver,
    required this.bronze,
    this.compact = false,
  });

  final int platinum;
  final int gold;
  final int silver;
  final int bronze;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final iconSize = compact ? 15.0 : 18.0;
    final gap = compact ? 8.0 : 14.0;
    return Wrap(
      spacing: gap,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _TrophyCountChip(
          type: TrophyType.platinum,
          count: platinum,
          color: AppColors.platinum,
          size: iconSize,
        ),
        _TrophyCountChip(
          type: TrophyType.gold,
          count: gold,
          color: AppColors.gold,
          size: iconSize,
        ),
        _TrophyCountChip(
          type: TrophyType.silver,
          count: silver,
          color: AppColors.silver,
          size: iconSize,
        ),
        _TrophyCountChip(
          type: TrophyType.bronze,
          count: bronze,
          color: AppColors.bronze,
          size: iconSize,
        ),
      ],
    );
  }
}

/// Compact visual metadata row replacing verbose strings like
/// `"PS4 Platinum · 26h · 2d ago"` with crisp icons and accessible tooltips.
class GameMetaIconsRow extends StatelessWidget {
  const GameMetaIconsRow({
    super.key,
    required this.platform,
    this.isPlatinum = false,
    this.playtimeMinutes,
    this.lastPlayedAt,
    this.trailingText,
  });

  final String platform;
  final bool isPlatinum;
  final int? playtimeMinutes;
  final DateTime? lastPlayedAt;
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
          decoration: BoxDecoration(
            color: AppColors.bgElevated,
            borderRadius: BorderRadius.circular(3.5),
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            platform,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: 0.2,
              height: 1.1,
            ),
          ),
        ),
        if (isPlatinum)
          const Tooltip(
            message: 'Platinum Trophy Earned',
            child: TrophySvgIcon(type: TrophyType.platinum, size: 14),
          ),
        if (playtimeMinutes != null && playtimeMinutes! > 0)
          Tooltip(
            message: 'Playtime: ${DateFormatters.formatPlaytime(playtimeMinutes)}',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 12.5,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 3),
                Text(
                  DateFormatters.formatPlaytimeCompact(playtimeMinutes),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        if (lastPlayedAt != null)
          Text(
            DateFormatters.relativeTime(lastPlayedAt),
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textMuted,
            ),
          ),
        if (trailingText != null && trailingText!.isNotEmpty)
          Text(
            trailingText!,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textMuted,
            ),
          ),
      ],
    );
  }
}

class _TrophyCountChip extends StatelessWidget {
  const _TrophyCountChip({
    required this.type,
    required this.count,
    required this.color,
    required this.size,
  });

  final TrophyType type;
  final int count;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '${type.label} trophies: $count',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TrophySvgIcon(type: type, size: size),
          const SizedBox(width: 4),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
