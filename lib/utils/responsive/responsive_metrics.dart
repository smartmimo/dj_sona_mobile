import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'responsive_screen.dart';
import 'screen_type.dart';

/// The concrete layout numbers for one [ScreenType].
///
/// Pages read these instead of hard-coding paddings, column counts or bar
/// heights, so re-tuning a breakpoint re-shapes the whole app in one place.
/// Values are grouped by family because the *shape* of the layout changes
/// (bottom bar vs. sidebar, one column vs. a grid), not just the spacing.
@immutable
class ResponsiveMetrics {
  const ResponsiveMetrics({
    required this.screenType,
    required this.pagePadding,
    required this.contentMaxWidth,
    required this.cardSpacing,
    required this.maxCardColumns,
    required this.minCardWidth,
    required this.hasSideNavigation,
    required this.sideNavigationCollapsedWidth,
    required this.sideNavigationExpandedWidth,
    required this.sideNavigationStartsExpanded,
    required this.appBarHeight,
    required this.playerBarHeight,
    required this.dialogMaxWidth,
    required this.dialogInset,
    required this.sectionSpacing,
  });

  /// Builds the metrics matching [screen]'s family.
  factory ResponsiveMetrics.forScreen(ResponsiveScreen screen) =>
      switch (screen.screenType) {
        ScreenType.mobile => const ResponsiveMetrics(
            screenType: ScreenType.mobile,
            pagePadding: 16,
            contentMaxWidth: null,
            cardSpacing: 16,
            maxCardColumns: 1,
            minCardWidth: 300,
            hasSideNavigation: false,
            sideNavigationCollapsedWidth: 0,
            sideNavigationExpandedWidth: 0,
            sideNavigationStartsExpanded: false,
            appBarHeight: 70,
            playerBarHeight: 60,
            dialogMaxWidth: 480,
            dialogInset: 24,
            sectionSpacing: 16,
          ),
        ScreenType.tablet => const ResponsiveMetrics(
            screenType: ScreenType.tablet,
            pagePadding: 24,
            contentMaxWidth: 960,
            cardSpacing: 16,
            maxCardColumns: 2,
            minCardWidth: 300,
            hasSideNavigation: true,
            sideNavigationCollapsedWidth: 72,
            sideNavigationExpandedWidth: 240,
            sideNavigationStartsExpanded: false,
            appBarHeight: 70,
            playerBarHeight: 76,
            dialogMaxWidth: 560,
            dialogInset: 40,
            sectionSpacing: 20,
          ),
        ScreenType.desktop => ResponsiveMetrics(
            screenType: ScreenType.desktop,
            pagePadding: 32,
            contentMaxWidth: screen.isWide ? 1440 : 1240,
            cardSpacing: 20,
            maxCardColumns: 3,
            minCardWidth: 320,
            hasSideNavigation: true,
            sideNavigationCollapsedWidth: 76,
            sideNavigationExpandedWidth: 248,
            sideNavigationStartsExpanded: true,
            appBarHeight: 76,
            playerBarHeight: 88,
            dialogMaxWidth: 640,
            dialogInset: 48,
            sectionSpacing: 24,
          ),
      };

  final ScreenType screenType;

  /// Horizontal padding around a page's content.
  final double pagePadding;

  /// Upper bound for page content width; `null` means "use the whole viewport".
  ///
  /// Without a cap, a single column of cards on a 27" monitor becomes an
  /// unreadable wall of text stretching edge to edge.
  final double? contentMaxWidth;

  /// Gap between cards in a grid or list.
  final double cardSpacing;

  /// Most columns a card grid may use for this family.
  final int maxCardColumns;

  /// Narrowest width a single card may have before the grid drops a column.
  final double minCardWidth;

  /// Whether a persistent side navigation replaces the mobile bottom bar.
  final bool hasSideNavigation;

  /// Side navigation width when collapsed to icons only.
  final double sideNavigationCollapsedWidth;

  /// Side navigation width when expanded with labels.
  final double sideNavigationExpandedWidth;

  /// Whether the side navigation starts expanded or collapsed.
  final bool sideNavigationStartsExpanded;

  /// Height of the page app bar.
  final double appBarHeight;

  /// Height of the persistent audio player bar.
  final double playerBarHeight;

  /// Upper bound for dialog width.
  final double dialogMaxWidth;

  /// Minimum gutter kept between a dialog and the viewport edges.
  final double dialogInset;

  /// Vertical gap between page sections.
  final double sectionSpacing;

  /// How many columns a card grid should use inside [availableWidth].
  ///
  /// [maxCardColumns] is a ceiling, not a target: a 1024px desktop with a 248px
  /// sidebar leaves ~760px, which cannot hold three 320px cards, so this
  /// returns two rather than squeezing them.
  int resolveCardColumns(double availableWidth) {
    if (availableWidth.isInfinite || availableWidth <= 0) return 1;
    final int byWidth = (availableWidth / minCardWidth).floor();
    return byWidth.clamp(1, maxCardColumns);
  }

  /// Side navigation width for the current expansion state.
  double sideNavigationWidth({required bool isExpanded}) =>
      isExpanded ? sideNavigationExpandedWidth : sideNavigationCollapsedWidth;

  @override
  String toString() => 'ResponsiveMetrics(${screenType.label}, columns<=$maxCardColumns, '
      'maxWidth=${contentMaxWidth ?? 'none'}, nav=$hasSideNavigation)';
}