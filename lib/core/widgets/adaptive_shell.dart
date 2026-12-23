import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class AdaptiveShell extends StatelessWidget {
  const AdaptiveShell({
    super.key,
    required this.navigationShell,
    this.unreadNotifications = 0,
  });

  final StatefulNavigationShell navigationShell;
  final int unreadNotifications;

  static const _destinations = [
    _NavItem(
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    _NavItem(
      label: 'Library',
      icon: Icons.collections_bookmark_outlined,
      activeIcon: Icons.collections_bookmark_rounded,
    ),
    _NavItem(
      label: 'Discover',
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore_rounded,
    ),
    _NavItem(
      label: 'Social',
      icon: Icons.people_outline_rounded,
      activeIcon: Icons.people_rounded,
    ),
    _NavItem(
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  void _onSelect(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 880;

    if (!isDesktop) {
      return Scaffold(
        body: navigationShell,
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: NavigationBar(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: _onSelect,
            height: 66,
            destinations: [
              for (var i = 0; i < _destinations.length; i++)
                NavigationDestination(
                  icon: i == 3 && unreadNotifications > 0
                      ? Badge.count(
                          count: unreadNotifications,
                          child: Icon(_destinations[i].icon),
                        )
                      : Icon(_destinations[i].icon),
                  selectedIcon: Icon(_destinations[i].activeIcon),
                  label: _destinations[i].label,
                ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 244,
            decoration: const BoxDecoration(
              color: AppColors.bgSecondary,
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                  child: Row(
                    children: [
                      SvgPicture.asset(
                        'assets/svg/app_logo.svg',
                        width: 34,
                        height: 34,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PS Tracker',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              'PlayStation Companion',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                const SizedBox(height: 10),
                for (var i = 0; i < _destinations.length; i++)
                  _SidebarNavButton(
                    label: _destinations[i].label,
                    icon: navigationShell.currentIndex == i
                        ? _destinations[i].activeIcon
                        : _destinations[i].icon,
                    selected: navigationShell.currentIndex == i,
                    badgeCount: i == 3 ? unreadNotifications : 0,
                    onTap: () => _onSelect(i),
                  ),
                const SizedBox(height: 18),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                  child: Text(
                    'COLLECTIONS & TOOLS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                _SidebarNavButton(
                  label: 'Trophy Room',
                  icon: Icons.emoji_events_outlined,
                  selected: false,
                  onTap: () => context.push('/trophy-room'),
                ),
                _SidebarNavButton(
                  label: 'Tier List & Rankings',
                  icon: Icons.view_list_rounded,
                  selected: false,
                  onTap: () => context.push('/tier-list'),
                ),
                _SidebarNavButton(
                  label: "Can't Wait For",
                  icon: Icons.upcoming_outlined,
                  selected: false,
                  onTap: () => context.push('/cant-wait-for'),
                ),
                _SidebarNavButton(
                  label: 'Upcoming Games',
                  icon: Icons.event_available_outlined,
                  selected: false,
                  onTap: () => context.push('/upcoming'),
                ),
                _SidebarNavButton(
                  label: 'Want to Play',
                  icon: Icons.bookmark_border_rounded,
                  selected: false,
                  onTap: () => context.push('/want-to-play'),
                ),
                _SidebarNavButton(
                  label: 'Gaming Wrapped',
                  icon: Icons.auto_awesome_outlined,
                  selected: false,
                  onTap: () => context.push('/wrapped'),
                ),
                const Spacer(),
                const Divider(),
                _SidebarNavButton(
                  label: 'Notifications',
                  icon: Icons.notifications_outlined,
                  selected: false,
                  badgeCount: unreadNotifications,
                  onTap: () => context.push('/notifications'),
                ),
                _SidebarNavButton(
                  label: 'PSN Integration',
                  icon: Icons.link_rounded,
                  selected: false,
                  onTap: () => context.push('/psn-connect'),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          Expanded(child: navigationShell),
        ],
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class _SidebarNavButton extends StatelessWidget {
  const _SidebarNavButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: selected ? AppColors.bgElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            onTap: onTap,
            hoverColor: AppColors.bgHover.withValues(alpha: 0.6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 2.5,
                    height: 16,
                    margin: const EdgeInsets.only(right: 9),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.psBlueBright : Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Icon(
                    icon,
                    size: 19,
                    color: selected ? AppColors.psBlueBright : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected ? AppColors.textPrimary : AppColors.textSecondary,
                      ),
                    ),
                  ),
                  if (badgeCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.psBlue,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$badgeCount',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
