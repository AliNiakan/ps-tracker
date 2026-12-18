import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'game_cover_image.dart';

class PsAvatar extends StatelessWidget {
  const PsAvatar({
    super.key,
    required this.displayName,
    this.imageUrl,
    this.radius = 24,
  });

  final String displayName;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final resolved = GameCoverImage.resolveImageUrl(imageUrl);
    final initial =
        displayName.trim().isEmpty ? 'P' : displayName.trim()[0].toUpperCase();

    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.psBlueSubtle,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: radius * 0.72,
          fontWeight: FontWeight.w700,
          color: AppColors.psBlueBright,
        ),
      ),
    );

    if (resolved == null) return fallback;

    return SizedBox(
      width: radius * 2,
      height: radius * 2,
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: resolved,
          fit: BoxFit.cover,
          memCacheWidth: 160,
          fadeInDuration: const Duration(milliseconds: 140),
          placeholder: (_, __) => fallback,
          errorWidget: (_, __, ___) => fallback,
        ),
      ),
    );
  }
}
