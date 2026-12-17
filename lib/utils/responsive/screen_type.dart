/// The layout families the UI adapts between.
///
/// The split is deliberately coarse: it describes how a person holds or places
/// the device rather than a specific pixel width, so the same enum stays
/// meaningful across phones, tablets and desktop browsers. Everything derived
/// from it (metrics, navigation placement, grid density) lives in
/// [ResponsiveMetrics] / [ResponsiveScope] so this enum never has to change.
enum ScreenType {
  /// Phones and very narrow browser windows: single column, bottom navigation.
  mobile,

  /// Tablets and small laptop windows: two column grids, collapsed nav rail.
  tablet,

  /// Desktops and large tablets: expanded nav sidebar, multi column grids.
  desktop,
}

/// Convenience predicates so call sites read as `screen.isDesktop` rather than
/// an equality comparison against the enum.
extension ScreenTypeX on ScreenType {
  bool get isMobile => this == ScreenType.mobile;

  bool get isTablet => this == ScreenType.tablet;

  bool get isDesktop => this == ScreenType.desktop;

  /// True when there is room for a persistent side navigation instead of the
  /// mobile bottom bar.
  bool get hasSideNavigation => this != ScreenType.mobile;

  /// True when the layout should assume touch/pen input (bigger hit targets,
  /// gesture-driven affordances) rather than a mouse.
  bool get isTouchFirst => this == ScreenType.mobile;

  /// Human readable name, used for debug paint and logs.
  String get label => switch (this) {
        ScreenType.mobile => 'Mobile',
        ScreenType.tablet => 'Tablet',
        ScreenType.desktop => 'Desktop',
      };
}