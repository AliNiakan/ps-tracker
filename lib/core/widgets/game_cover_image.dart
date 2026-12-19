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
    this.fit = BoxFit.contain,
    this.ambientFill = true,
    this.isPlatinum = false,
    this.trophyBorder,
    this.isGoty = false,
    this.gotyYear,
    this.gotyYears,
    this.memCacheWidth,
  });

  final String title;
  final String? coverUrl;
  final double? width;
  final double? height;
  final double aspectRatio;
  final double borderRadius;
  final BoxFit fit;
  final bool ambientFill;
  final bool isPlatinum;
  final TrophyBorderTier? trophyBorder;
  final bool isGoty;
  final int? gotyYear;
  final List<int>? gotyYears;
  final int? memCacheWidth;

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

    final resolvedGotyYears = gotyYears ??
        (gotyYear != null ? [gotyYear!] : const <int>[]);
    final showGoty = isGoty || resolvedGotyYears.isNotEmpty;

    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final int? effectiveDecodeWidth = memCacheWidth ??
        ((width != null && width!.isFinite)
            ? (width! * dpr).round().clamp(160, 720)
            : 480);

    final useAmbientFill =
        ambientFill && fit == BoxFit.contain && resolvedUrl != null;

    final coverVisual = ClipRRect(
      borderRadius: BorderRadius.circular(innerRadius),
      child: ColoredBox(
        color: const Color(0xFF0E1117),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (useAmbientFill) ...[
              // Low-res upscaled copy creates a GPU-cheap, smooth color-matched
              // ambient extension of the cover edges with zero black bars.
              CachedNetworkImage(
                imageUrl: resolvedUrl,
                fit: BoxFit.cover,
                memCacheWidth: 32,
                memCacheHeight: 32,
                filterQuality: FilterQuality.low,
                fadeInDuration: const Duration(milliseconds: 120),
                placeholder: (_, __) => const SizedBox.shrink(),
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
              const ColoredBox(color: Color(0x52080B10)),
            ],
            resolvedUrl != null
                ? CachedNetworkImage(
                    imageUrl: resolvedUrl,
                    fit: fit,
                    memCacheWidth: effectiveDecodeWidth,
                    filterQuality: FilterQuality.medium,
                    fadeInDuration: const Duration(milliseconds: 140),
                    placeholder: (_, __) => _FallbackCover(title: title),
                    errorWidget: (_, __, ___) => _FallbackCover(title: title),
                  )
                : _FallbackCover(title: title),
            if (showGoty)
              Positioned(
                left: 4,
                bottom: 4,
                child: GotyCornerIndicator(
                  year: gotyYear,
                  years: resolvedGotyYears,
                ),
              ),
          ],
        ),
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

/// Compact, subtle TGA-inspired personal GOTY year tag (e.g. `'26`).
class GotyCornerIndicator extends StatelessWidget {
  const GotyCornerIndicator({super.key, this.year, this.years});
  final int? year;
  final List<int>? years;

  static String formatYearsLabel(int? year, List<int>? years) {
    final list = (years != null && years.isNotEmpty)
        ? years
        : (year != null ? [year] : const <int>[]);
    if (list.isEmpty) return '★';
    return list
        .take(2)
        .map((y) => "'${y.toString().substring(y.toString().length - 2)}")
        .join('·');
  }

  @override
  Widget build(BuildContext context) {
    final label = formatYearsLabel(year, years);
    final tooltipYears = (years != null && years!.isNotEmpty)
        ? years!.join(', ')
        : (year?.toString() ?? '');
    return Tooltip(
      message: tooltipYears.isNotEmpty
          ? 'Personal GOTY ($tooltipYears)'
          : 'Personal GOTY Winner',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xF00B171A),
              Color(0xF00C1524),
            ],
          ),
          borderRadius: BorderRadius.circular(3.5),
          border: Border.all(
            color: const Color(0xFF28B5A1),
            width: 0.9,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x88000000),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 8.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
            color: Color(0xFFCCFBF1),
            height: 1.05,
          ),
        ),
      ),
    );
  }
}

/// Slim vertical GOTY year strip placed beside cover artwork (never overlaps or clips).
class GotyVerticalStrip extends StatelessWidget {
  const GotyVerticalStrip({
    super.key,
    required this.years,
    required this.height,
  });

  final List<int> years;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (years.isEmpty) return const SizedBox.shrink();
    final tooltipText = 'Personal GOTY (${years.join(', ')})';
    return Tooltip(
      message: tooltipText,
      child: Container(
        width: 17,
        height: height,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0E2326),
              Color(0xFF0E1B2B),
            ],
          ),
          borderRadius: const BorderRadius.horizontal(
            right: Radius.circular(4),
          ),
          border: Border.all(
            color: const Color(0xFF28B5A1).withValues(alpha: 0.78),
            width: 0.9,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < years.take(3).length; i++) ...[
              if (i > 0) const SizedBox(height: 3),
              RotatedBox(
                quarterTurns: 3,
                child: Text(
                  "'${years[i].toString().substring(years[i].toString().length - 2)}",
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: Color(0xFFCCFBF1),
                    height: 1.0,
                  ),
                ),
              ),
            ],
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
