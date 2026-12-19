import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../../models/user_game.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class GameCoverImage extends StatelessWidget {
  const GameCoverImage({
    super.key,
    required this.title,
    this.coverUrl,
    this.width,
    this.height,
    this.aspectRatio = 3 / 4,
    this.borderRadius = AppSpacing.radiusSm,
    this.fit = BoxFit.cover,
    this.isPlatinum = false,
    this.trophyBorder,
    this.isGoty = false,
    this.gotyYear,
  });

  final String title;
  final String? coverUrl;
  final double? width;
  final double? height;
  final double aspectRatio;
  final double borderRadius;
  final BoxFit fit;
  final bool isPlatinum;
  final TrophyBorderTier? trophyBorder;
  final bool isGoty;
  final int? gotyYear;

  TrophyBorderTier get _resolvedBorder =>
      trophyBorder ??
      (isPlatinum ? TrophyBorderTier.platinum : TrophyBorderTier.none);

  static String? resolveImageUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final httpsUrl = raw.trim().replaceFirst(
          RegExp(r'^http://', caseSensitive: false),
          'https://',
        );
    if (kIsWeb && AppConfig.isSupabaseConfigured) {
      final lower = httpsUrl.toLowerCase();
      final needsProxy = lower.contains('playstation.net') ||
          lower.contains('playstation.com') ||
          lower.contains('igdb.com');
      if (needsProxy) {
        return '${AppConfig.supabaseUrl}/functions/v1/image-proxy?url=${Uri.encodeComponent(httpsUrl)}';
      }
    }
    return httpsUrl;
  }

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = resolveImageUrl(coverUrl);
    final borderTier = _resolvedBorder;
    final hasTrophyFrame = borderTier != TrophyBorderTier.none;
    final double outerPad = switch (borderTier) {
      TrophyBorderTier.platinum => 2.2,
      TrophyBorderTier.gold => 1.8,
      TrophyBorderTier.silver => 1.5,
      TrophyBorderTier.none => 0.0,
    };
    final double innerPad = hasTrophyFrame ? 1.0 : 0.0;
    final double innerRadius = hasTrophyFrame
        ? (borderRadius - (outerPad + innerPad)).clamp(2.0, borderRadius).toDouble()
        : borderRadius;

    final coverVisual = ClipRRect(
      borderRadius: BorderRadius.circular(innerRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          resolvedUrl != null
              ? CachedNetworkImage(
                  imageUrl: resolvedUrl,
                  fit: fit,
                  memCacheWidth: 360,
                  fadeInDuration: const Duration(milliseconds: 140),
                  placeholder: (_, __) => _FallbackCover(title: title),
                  errorWidget: (_, __, ___) => _FallbackCover(title: title),
                )
              : _FallbackCover(title: title),
          if (isGoty)
            Positioned(
              left: 5,
              bottom: 5,
              child: GotyCornerIndicator(year: gotyYear),
            ),
        ],
      ),
    );

    final Widget child = switch (borderTier) {
      TrophyBorderTier.platinum => Container(
          padding: EdgeInsets.all(outerPad),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFF3F8FF),
                Color(0xFFBACCE4),
                Color(0xFF4F93E8),
                Color(0xFFE7F2FF),
                Color(0xFF8AA7CA),
              ],
              stops: [0.0, 0.28, 0.54, 0.78, 1.0],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x3D6BA8F0),
                blurRadius: 6,
                spreadRadius: 0,
              ),
            ],
          ),
          child: Container(
            padding: EdgeInsets.all(innerPad),
            decoration: BoxDecoration(
              color: const Color(0xFF080A0D),
              borderRadius: BorderRadius.circular(
                (borderRadius - 1.4).clamp(2.0, borderRadius).toDouble(),
              ),
            ),
            child: coverVisual,
          ),
        ),
      TrophyBorderTier.gold => Container(
          padding: EdgeInsets.all(outerPad),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFE9A8),
                Color(0xFFD5A135),
                Color(0xFF946B17),
                Color(0xFFF2C85B),
              ],
              stops: [0.0, 0.35, 0.7, 1.0],
            ),
          ),
          child: Container(
            padding: EdgeInsets.all(innerPad),
            decoration: BoxDecoration(
              color: const Color(0xFF080A0D),
              borderRadius: BorderRadius.circular(
                (borderRadius - 1.2).clamp(2.0, borderRadius).toDouble(),
              ),
            ),
            child: coverVisual,
          ),
        ),
      TrophyBorderTier.silver => Container(
          padding: EdgeInsets.all(outerPad),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFF0F4F8),
                Color(0xFFA7B2C0),
                Color(0xFF6B7583),
                Color(0xFFD9E1EA),
              ],
              stops: [0.0, 0.36, 0.72, 1.0],
            ),
          ),
          child: Container(
            padding: EdgeInsets.all(innerPad),
            decoration: BoxDecoration(
              color: const Color(0xFF080A0D),
              borderRadius: BorderRadius.circular(
                (borderRadius - 1.0).clamp(2.0, borderRadius).toDouble(),
              ),
            ),
            child: coverVisual,
          ),
        ),
      TrophyBorderTier.none => coverVisual,
    };

    if (width != null || height != null) {
      return SizedBox(width: width, height: height, child: child);
    }
    return AspectRatio(aspectRatio: aspectRatio, child: child);
  }
}

/// Subtle TGA-inspired personal Game of the Year micro-indicator on cover art.
class GotyCornerIndicator extends StatelessWidget {
  const GotyCornerIndicator({super.key, this.year});
  final int? year;

  @override
  Widget build(BuildContext context) {
    final shortYear =
        year != null ? "'${year!.toString().substring(2)}" : '';
    return Tooltip(
      message: year != null ? 'Personal $year GOTY' : 'Personal GOTY Winner',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xEE0B171A),
              Color(0xEE0C1320),
            ],
          ),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: const Color(0xFF28B5A1),
            width: 1.0,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x88000000),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.emoji_events_outlined,
              size: 10,
              color: Color(0xFF4ADBC7),
            ),
            const SizedBox(width: 3),
            Text(
              shortYear.isEmpty ? 'MY GOTY' : 'GOTY $shortYear',
              style: const TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: Color(0xFFE6FFF9),
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FallbackCover extends StatelessWidget {
  const _FallbackCover({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final initials = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgElevated,
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.sports_esports_rounded,
                color: AppColors.psBlueBright,
                size: 24,
              ),
              const SizedBox(height: 4),
              Text(
                initials.isEmpty ? 'PS' : initials,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
