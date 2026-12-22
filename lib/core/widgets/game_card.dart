import 'package:flutter/material.dart';
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'game_cover_image.dart';
import 'ps_badge.dart';
import 'ps_card.dart';
import 'rating_display.dart';
import 'trophy_icon.dart';

/// Single reusable game card with fixed, consistent positions:
/// - Cover (3:4 portrait, BoxFit.cover, quality-tier border only)
/// - Platform badge (top-left of cover)
/// - Title (below cover, max 2 lines)
/// - Meta row: Platinum trophy icon (real PSN only) or compact status on left;
///   numeric rating with star icon on right.
/// - Bottom progress bar + % (when PSN-verified or progress > 0).
class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.userGame,
    required this.onTap,
    this.gotyYears = const [],
    this.width,
    this.showProgress = true,
  });

  final UserGame userGame;
  final VoidCallback onTap;
  final List<int> gotyYears;
  final double? width;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final effStatus = userGame.effectiveStatus;
    final hasProgress =
        showProgress && (userGame.isPsnVerified || userGame.trophyProgress > 0);

    final card = PsCard(
      padding: const EdgeInsets.all(AppSpacing.xs),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: GameCoverImage(
                    title: userGame.game.title,
                    coverUrl: userGame.game.coverUrl,
                    fit: BoxFit.cover,
                    borderRadius: AppSpacing.radiusSm,
                    trophyBorder: userGame.trophyBorderTier,
                    gotyYears: gotyYears,
                  ),
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: PsBadge(
                    label: userGame.platform,
                    color: AppColors.textPrimary,
                    compact: true,
                    overlay: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            userGame.game.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: userGame.isPlatinum
                    ? const Align(
                        alignment: Alignment.centerLeft,
                        child: Tooltip(
                          message: 'Platinum Trophy Earned',
                          child: TrophySvgIcon(
                            type: TrophyType.platinum,
                            size: 18,
                          ),
                        ),
                      )
                    : (effStatus != GameStatus.none &&
                            effStatus != GameStatus.completed)
                        ? PsBadge(
                            label: effStatus.label,
                            color: statusColor(effStatus),
                            compact: true,
                          )
                        : const SizedBox.shrink(),
              ),
              if (userGame.numericRating != null) ...[
                const SizedBox(width: 6),
                RatingBadge(
                  rating: userGame.numericRating!,
                  compact: true,
                ),
              ],
            ],
          ),
          if (hasProgress) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: userGame.trophyProgress / 100,
                      minHeight: 3.5,
                      backgroundColor: AppColors.bgElevated,
                      color: userGame.isPlatinum
                          ? AppColors.platinum
                          : AppColors.psBlueBright,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${userGame.trophyProgress}%',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ],
      ),
    );

    if (width != null) {
      return SizedBox(width: width, child: card);
    }
    return card;
  }
}
