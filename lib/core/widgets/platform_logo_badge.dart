import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'ps_badge.dart';

/// Displays the original supplied black PlayStation PNG platform logos (PS4 / PS5)
/// inside a crisp white bordered container matching:
/// - Background: `#FFFFFF`
/// - Border: `1px solid #D0D0D0`
/// - Border radius: `4px`
/// - Padding: `4px 7px` (scaled cleanly for compact mode)
/// - `BoxFit.contain` preserving the original logo proportions untouched.
///
/// Falls back to a clean text `PsBadge` only for other generations (PS3/PS2/PS1/Vita/PSP).
class PlatformLogoBadge extends StatelessWidget {
  const PlatformLogoBadge({
    super.key,
    required this.platform,
    this.compact = false,
    this.logoHeight,
  });

  final String platform;
  final bool compact;
  final double? logoHeight;

  static String? assetPathForPlatform(String raw) {
    final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'[-_]+'), ' ');
    if (norm == 'ps5' || norm == 'playstation 5') {
      return 'assets/images/platforms/ps5_logo.png';
    }
    if (norm == 'ps4' || norm == 'playstation 4') {
      return 'assets/images/platforms/ps4_logo.png';
    }
    return null;
  }

  static bool hasLogoAsset(String platform) =>
      assetPathForPlatform(platform) != null;

  @override
  Widget build(BuildContext context) {
    final asset = assetPathForPlatform(platform);
    if (asset == null) {
      return PsBadge(
        label: platform,
        color: AppColors.textPrimary,
        compact: compact,
        overlay: true,
      );
    }

    final resolvedHeight = logoHeight ?? (compact ? 11.0 : 14.0);

    return Semantics(
      label: platform,
      image: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 5 : 7,
          vertical: compact ? 2.5 : 4,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          border: Border.all(
            color: const Color(0xFFD0D0D0),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Image.asset(
          asset,
          height: resolvedHeight,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => Text(
            platform.toUpperCase(),
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF111111),
              height: 1.0,
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders one or more platform logo badges for a game (e.g. PS5 + PS4 cross-gen).
class PlatformLogoGroup extends StatelessWidget {
  const PlatformLogoGroup({
    super.key,
    required this.platforms,
    this.compact = true,
    this.maxBadges = 2,
  });

  final List<String> platforms;
  final bool compact;
  final int maxBadges;

  @override
  Widget build(BuildContext context) {
    if (platforms.isEmpty) return const SizedBox.shrink();
    final unique = <String>[];
    for (final p in platforms) {
      if (!unique.contains(p)) unique.add(p);
      if (unique.length >= maxBadges) break;
    }
    return Wrap(
      spacing: AppSpacing.xxs,
      runSpacing: AppSpacing.xxs,
      children: [
        for (final p in unique)
          PlatformLogoBadge(platform: p, compact: compact),
      ],
    );
  }
}
