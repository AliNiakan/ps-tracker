import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_avatar.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../models/user_game.dart';
import '../../services/tier_share_service.dart';

class PublicTierListScreen extends StatefulWidget {
  const PublicTierListScreen({super.key, required this.shareToken});

  final String shareToken;

  @override
  State<PublicTierListScreen> createState() => _PublicTierListScreenState();
}

class _PublicTierListScreenState extends State<PublicTierListScreen> {
  Future<SharedTierListRecord?>? _future;

  @override
  void initState() {
    super.initState();
    _future = TierShareService.fetchPublicByToken(widget.shareToken);
  }

  Color _tierColor(TierRank tier) => switch (tier.canonical) {
        TierRank.goat => AppColors.platinumHighlight,
        TierRank.s => AppColors.gold,
        TierRank.a => AppColors.rankSilver,
        TierRank.b => AppColors.rankBronze,
        _ => AppColors.rankCopper,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shared Tier List'),
        actions: [
          TextButton(
            onPressed: () => context.go('/home'),
            child: const Text('PS Tracker'),
          ),
        ],
      ),
      body: FutureBuilder<SharedTierListRecord?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.error_outline_rounded,
                title: 'Could not load Tier List',
                message: '${snap.error}',
                actionLabel: 'Retry',
                onAction: () => setState(() {
                  _future = TierShareService.fetchPublicByToken(
                    widget.shareToken,
                  );
                }),
              ),
            );
          }

          final record = snap.data;
          if (record == null) {
            return const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.link_off_rounded,
                title: 'Tier List Unavailable',
                message:
                    'This link is invalid or the owner has disabled public sharing.',
              ),
            );
          }

          final isWide = MediaQuery.sizeOf(context).width >= 680;
          final tileWidth = isWide ? 86.0 : 72.0;
          final tileHeight = isWide ? 114.0 : 96.0;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xxl,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.bgSecondary,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.borderStrong),
                      ),
                      child: Row(
                        children: [
                          PsAvatar(
                            displayName: record.ownerDisplayName,
                            imageUrl: record.ownerAvatarUrl,
                            radius: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "${record.ownerDisplayName}'s Tier List",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                Text(
                                  '${record.items.length} ranked games'
                                  '${record.updatedAt != null ? ' • Updated ${DateFormatters.shortDate(record.updatedAt)}' : ''}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    for (final tier in TierRank.displayTiers) ...[
                      Builder(
                        builder: (context) {
                          final items = record.itemsForTier(tier);
                          final color = _tierColor(tier);
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: AppColors.bgSecondary,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    width: isWide ? 74 : 58,
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.14),
                                      borderRadius:
                                          const BorderRadius.horizontal(
                                        left: Radius.circular(
                                          AppSpacing.radiusSm - 1,
                                        ),
                                      ),
                                      border: Border(
                                        right: BorderSide(
                                          color: color.withValues(alpha: 0.45),
                                        ),
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 4,
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        TierRankIcon(
                                          tier: tier,
                                          size: isWide ? 30 : 24,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          tier.displayName,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: isWide ? 13 : 11,
                                            fontWeight: FontWeight.w800,
                                            color: color,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: items.isEmpty
                                          ? const Align(
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                '—',
                                                style: TextStyle(
                                                  color: AppColors.textMuted,
                                                ),
                                              ),
                                            )
                                          : Wrap(
                                              spacing: 8,
                                              runSpacing: 8,
                                              children: [
                                                for (final item in items)
                                                  Tooltip(
                                                    message: item.title,
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        GameCoverImage(
                                                          title: item.title,
                                                          coverUrl:
                                                              item.coverUrl,
                                                          width: tileWidth,
                                                          height: tileHeight,
                                                          trophyBorder:
                                                              item.trophyBorder,
                                                        ),
                                                        if (item.gotyYears
                                                            .isNotEmpty)
                                                          GotyVerticalStrip(
                                                            years:
                                                                item.gotyYears,
                                                            height: tileHeight,
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                              ],
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
