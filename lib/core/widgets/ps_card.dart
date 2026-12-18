import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class PsCard extends StatelessWidget {
  const PsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.onTap,
    this.borderColor,
    this.backgroundColor,
    this.isPlatinum = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? backgroundColor;
  final bool isPlatinum;

  @override
  Widget build(BuildContext context) {
    final resolvedBorder = borderColor ??
        (isPlatinum
            ? AppColors.platinum.withValues(alpha: 0.62)
            : AppColors.border);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      side: BorderSide(
        color: resolvedBorder,
        width: isPlatinum && borderColor == null ? 1.35 : 1.0,
      ),
    );

    return Material(
      color: backgroundColor ?? AppColors.bgSecondary,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              hoverColor: AppColors.bgHover.withValues(alpha: 0.5),
              child: Padding(padding: padding, child: child),
            )
          : Padding(padding: padding, child: child),
    );
  }
}
