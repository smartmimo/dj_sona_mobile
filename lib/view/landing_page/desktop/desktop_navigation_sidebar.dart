import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:djsona_mobile/view/landing_page/menu_items_manager.dart';

/// Persistent left navigation for tablet and desktop.
///
/// Replaces the mobile bottom bar. On a wide screen the sections fit
/// comfortably in a column, and a sidebar keeps them on screen at all times
/// instead of competing with the page for the bottom 60px. It collapses to an
/// icon-only rail so a narrow desktop window can hand the space back to the
/// content.
///
/// Selection is delegated: the shell owns [TabsRouter] and the app-wide state
/// that follows from it (the Spotify section repaints the chrome in its own
/// accent), so this widget only reports what was tapped.
class DesktopNavigationSidebar extends StatelessWidget {
  const DesktopNavigationSidebar({
    super.key,
    required this.tabsRouter,
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.onSectionSelected,
  });

  final TabsRouter tabsRouter;
  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final ValueChanged<MenuItem> onSectionSelected;

  static const double _itemHeight = 48;
  static const double _iconSize = 22;

  @override
  Widget build(BuildContext context) {
    final ResponsiveMetrics metrics = context.responsive;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      width: metrics.sideNavigationWidth(isExpanded: isExpanded),
      color: Theme.of(context).colorScheme.primary,
      child: Column(
        children: [
          _getHeader(context, metrics),
          Expanded(child: _getMainNav(context)),
          _getFooter(context),
        ],
      ),
    );
  }

  // --- Header ---

  Widget _getHeader(BuildContext context, ResponsiveMetrics metrics) {
    return Container(
      height: metrics.appBarHeight,
      padding: EdgeInsets.symmetric(horizontal: isExpanded ? 16 : 0),
      alignment: isExpanded ? Alignment.centerLeft : Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: StyleConstants.radius100,
            child: Image.asset(
              "assets/images/dj_sona_icon_2.png",
              width: 36,
              height: 36,
              fit: BoxFit.cover,
            ),
          ),
          if (isExpanded) ...[
            const SizedBox(width: 10),
            Text(
              "DJ Sona",
              style: Theme.of(context).textTheme.bodyXLBold.copyWith(
                    color: ColorConstants.white,
                    letterSpacing: 0.4,
                  ),
            ),
          ],
        ],
      ),
    );
  }

  // --- Navigation groups ---

  Widget _getMainNav(BuildContext context) {
    // asMap().entries keeps each item's index in MenuItemsManager.menuItems,
    // which is the index AutoTabsScaffold expects.
    final entries = MenuItemsManager.menuItems.asMap().entries.where((entry) => entry.value.isVisible);

    return ListView(
      padding: EdgeInsets.fromLTRB(isExpanded ? 12 : 8, 8, isExpanded ? 12 : 8, 8),
      children: [
        for (final entry in entries) _getNavItem(context, entry.key, entry.value),
      ],
    );
  }

  Widget _getFooter(BuildContext context) {
    final int appInfoIndex = MenuItemsManager.menuItems.indexOf(MenuItemsManager.appInfo);

    return Padding(
      padding: EdgeInsets.fromLTRB(isExpanded ? 12 : 8, 0, isExpanded ? 12 : 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(
            color: ColorConstants.white.withValues(alpha: 0.24),
            height: 1,
            thickness: 1,
          ),
          const SizedBox(height: 8),
          _getNavItem(context, appInfoIndex, MenuItemsManager.appInfo),
          _getCollapseToggle(context),
        ],
      ),
    );
  }

  // --- Rows ---

  Widget _getNavItem(BuildContext context, int index, MenuItem item) {
    final bool isActive = tabsRouter.activeIndex == index;

    return _buildRow(
      context: context,
      isActive: isActive,
      onTap: () => _select(index, item),
      icon: Icon(
        isActive ? item.activeIcon : item.icon,
        color: ColorConstants.white,
        size: _iconSize,
      ),
      label: item.text,
    );
  }

  Widget _getCollapseToggle(BuildContext context) {
    return _buildRow(
      context: context,
      isActive: false,
      onTap: onToggleExpanded,
      icon: Icon(
        isExpanded ? IconConstants.chevronLeft : IconConstants.chevronRight,
        color: ColorConstants.white.withValues(alpha: 0.7),
        size: 20,
      ),
      label: isExpanded ? "Collapse" : "",
    );
  }

  /// Shared row renderer: the accent bar keeps the icons aligned whether or not
  /// a row is selected, and the pill background carries the selection in both
  /// the expanded and the collapsed rail.
  Widget _buildRow({
    required BuildContext context,
    required bool isActive,
    required VoidCallback onTap,
    required Widget icon,
    required String label,
  }) {
    final Widget row = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: _itemHeight,
      decoration: BoxDecoration(
        color: isActive ? ColorConstants.white.withValues(alpha: 0.16) : Colors.transparent,
        borderRadius: StyleConstants.radius12,
      ),
      padding: StyleConstants.edgeInsetsH8,
      child: Row(
        mainAxisAlignment: isExpanded || isActive ? MainAxisAlignment.start : MainAxisAlignment.center,
        children: [
          if (isActive)
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 3,
              height: 22,
              margin: StyleConstants.edgeInsetsR8,
              decoration: BoxDecoration(
                color: isActive ? ColorConstants.white : Colors.transparent,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(3)),
              ),
            ),
          icon,
          if (isExpanded && label.isNotEmpty) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyL.copyWith(
                      color: isActive ? ColorConstants.white : ColorConstants.white.withValues(alpha: 0.7),
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    ),
              ),
            ),
          ],
        ],
      ),
    );

    // Collapsed rows are icon-only, so the label moves into a tooltip to keep
    // them discoverable; expanded rows already show it.
    final Widget target = isExpanded || label.isEmpty
        ? row
        : Tooltip(
            message: label,
            preferBelow: false,
            waitDuration: const Duration(milliseconds: 400),
            child: row,
          );

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: StyleConstants.radius12,
        hoverColor: ColorConstants.white.withValues(alpha: 0.08),
        splashColor: ColorConstants.white.withValues(alpha: 0.12),
        onTap: onTap,
        child: target,
      ),
    );
  }

  void _select(int index, MenuItem item) {
    if (tabsRouter.activeIndex != index) {
      tabsRouter.setActiveIndex(index);
    }
    onSectionSelected(item);
  }
}
