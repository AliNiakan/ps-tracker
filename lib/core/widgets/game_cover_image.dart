import 'dart:math' as math;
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

  /// Always true in production; set false in widget tests so `pumpAndSettle()`
  /// does not wait on the infinite rotating Platinum border loop.
  static bool enableAmbientShimmer = true;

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

    // Distinct, progressively impressive metallic frame thickness:
    // Silver (thin), Gold (slightly thicker), Platinum (noticeably thicker + animated shine).
    final double outerPad = switch (borderTier) {
      TrophyBorderTier.platinum => 3.0,
      TrophyBorderTier.gold => 2.2,
      TrophyBorderTier.silver => 1.5,
      TrophyBorderTier.none => 0.0,
    };
    final double innerPad = switch (borderTier) {
      TrophyBorderTier.platinum => 1.2,
      TrophyBorderTier.gold => 1.0,
      TrophyBorderTier.silver => 0.8,
      TrophyBorderTier.none => 0.0,
    };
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

    final useAmbientTint =
        ambientFill && fit == BoxFit.contain && resolvedUrl != null;

    final coverVisual = ClipRRect(
      borderRadius: BorderRadius.circular(innerRadius),
      child: ColoredBox(
        color: const Color(0xFF101014),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (useAmbientTint) ...[
              // Sample a 2x2 average hue so the backing reflects the cover palette
              // cleanly without repeating recognizable artwork shapes.
              CachedNetworkImage(
                imageUrl: resolvedUrl,
                fit: BoxFit.cover,
                memCacheWidth: 2,
                memCacheHeight: 2,
                filterQuality: FilterQuality.medium,
                fadeInDuration: const Duration(milliseconds: 120),
                placeholder: (_, __) => const SizedBox.shrink(),
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 1.05,
                    colors: [
                      Color(0x8A101014),
                      Color(0xD40B0B0D),
                    ],
                  ),
                ),
              ),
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
      TrophyBorderTier.platinum => _PlatinumBorderFrame(
          borderRadius: borderRadius,
          outerPad: outerPad,
          innerPad: innerPad,
          child: coverVisual,
        ),
      TrophyBorderTier.gold => Container(
          padding: EdgeInsets.all(outerPad),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFF0B8),
                Color(0xFFDBA42F),
                Color(0xFF8C6212),
                Color(0xFFF8D673),
                Color(0xFFB88620),
              ],
              stops: [0.0, 0.28, 0.56, 0.8, 1.0],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2ED9A630),
                blurRadius: 5,
                spreadRadius: 0,
              ),
            ],
          ),
          child: Container(
            padding: EdgeInsets.all(innerPad),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0A0C),
              borderRadius: BorderRadius.circular(
                (borderRadius - 1.3).clamp(2.0, borderRadius).toDouble(),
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
                Color(0xFFF4F6F9),
                Color(0xFFA8B0BC),
                Color(0xFF6B727D),
                Color(0xFFDEE4EC),
              ],
              stops: [0.0, 0.36, 0.72, 1.0],
            ),
          ),
          child: Container(
            padding: EdgeInsets.all(innerPad),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0A0C),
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

/// Animated metallic Platinum border with a subtle diagonal light sweep.
/// Automatically renders a crisp static metallic highlight during widget tests
/// so `pumpAndSettle()` never stalls on a repeating ambient ticker.
class _PlatinumBorderFrame extends StatefulWidget {
  const _PlatinumBorderFrame({
    required this.borderRadius,
    required this.outerPad,
    required this.innerPad,
    required this.child,
  });

  final double borderRadius;
  final double outerPad;
  final double innerPad;
  final Widget child;

  @override
  State<_PlatinumBorderFrame> createState() => _PlatinumBorderFrameState();
}

class _PlatinumBorderFrameState extends State<_PlatinumBorderFrame>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (GameCoverImage.enableAmbientShimmer) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2600),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _buildOuter(double progress, Widget? content) {
    final angle = progress * 2 * math.pi;

    return Container(
      padding: EdgeInsets.all(widget.outerPad),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        gradient: SweepGradient(
          center: Alignment.center,
          transform: GradientRotation(angle),
          colors: const [
            Color(0xFF4F93E8),
            Color(0xFF9AC4F8),
            Color(0xFFFFFFFF),
            Color(0xFFD6E9FF),
            Color(0xFF2F78CC),
            Color(0xFF8BB8F0),
            Color(0xFFFFFFFF),
            Color(0xFFB4D2F5),
            Color(0xFF4F93E8),
          ],
          stops: const [0.0, 0.14, 0.24, 0.34, 0.50, 0.66, 0.76, 0.88, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: Color.lerp(
              const Color(0x4D4A93E2),
              const Color(0x709FD0FF),
              (math.sin(angle) + 1) * 0.5,
            )!,
            blurRadius: 10,
            spreadRadius: 0.5,
          ),
        ],
      ),
      child: Container(
        padding: EdgeInsets.all(widget.innerPad),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0A0C),
          borderRadius: BorderRadius.circular(
            (widget.borderRadius - 1.8)
                .clamp(2.0, widget.borderRadius)
                .toDouble(),
          ),
          border: Border.all(
            color: const Color(0x55E2F1FF),
            width: 0.7,
          ),
        ),
        child: content,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    if (ctrl == null) return _buildOuter(0.35, widget.child);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: ctrl,
        child: widget.child,
        builder: (_, cachedChild) => _buildOuter(ctrl.value, cachedChild),
      ),
    );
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
          color: const Color(0xF010181A),
          borderRadius: BorderRadius.circular(3.5),
          border: Border.all(
            color: const Color(0xFF28B5A1),
            width: 0.9,
          ),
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
              Color(0xFF132022),
              Color(0xFF13161A),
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
                color: AppColors.textMuted,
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
