import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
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
  });

  final String title;
  final String? coverUrl;
  final double? width;
  final double? height;
  final double aspectRatio;
  final double borderRadius;
  final BoxFit fit;
  final bool isPlatinum;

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
    final double innerRadius = isPlatinum
        ? (borderRadius - 2.2).clamp(2.0, borderRadius).toDouble()
        : borderRadius;
    final clippedCover = ClipRRect(
      borderRadius: BorderRadius.circular(innerRadius),
      child: resolvedUrl != null
          ? CachedNetworkImage(
              imageUrl: resolvedUrl,
              fit: fit,
              memCacheWidth: 360,
              fadeInDuration: const Duration(milliseconds: 140),
              placeholder: (_, __) => _FallbackCover(title: title),
              errorWidget: (_, __, ___) => _FallbackCover(title: title),
            )
          : _FallbackCover(title: title),
    );

    final Widget child = isPlatinum
        ? Container(
            padding: const EdgeInsets.all(1.8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.platinumHighlight,
                  Color(0xFF94ADC9),
                  AppColors.psBlueBright,
                  AppColors.platinumHighlight,
                ],
                stops: [0.0, 0.36, 0.72, 1.0],
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(1.0),
              decoration: BoxDecoration(
                color: AppColors.bgPrimary,
                borderRadius: BorderRadius.circular(
                  (borderRadius - 1.2).clamp(2.0, borderRadius).toDouble(),
                ),
              ),
              child: clippedCover,
            ),
          )
        : clippedCover;

    if (width != null || height != null) {
      return SizedBox(width: width, height: height, child: child);
    }
    return AspectRatio(aspectRatio: aspectRatio, child: child);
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
