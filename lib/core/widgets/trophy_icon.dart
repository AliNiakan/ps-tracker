import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../models/game.dart';
import '../theme/app_colors.dart';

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
    return Row(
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
    );
  }
}
