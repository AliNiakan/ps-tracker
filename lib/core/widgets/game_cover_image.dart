import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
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
  });

  final String title;
  final String? coverUrl;
  final double? width;
  final double? height;
  final double aspectRatio;
  final double borderRadius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final child = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: coverUrl != null && coverUrl!.trim().isNotEmpty
          ? CachedNetworkImage(
              imageUrl: coverUrl!,
              fit: fit,
              placeholder: (_, __) => _FallbackCover(title: title),
              errorWidget: (_, __, ___) => _FallbackCover(title: title),
            )
          : _FallbackCover(title: title),
    );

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
    );
  }
}
