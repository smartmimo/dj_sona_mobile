/// Layout numbers shared by more than one widget.
///
/// These used to live as statics on `LandingPage`, which forced the mobile
/// player widgets to import the page shell just to read a height. Keeping them
/// here lets the mobile drawer and the desktop player bar share one source of
/// truth without a circular import.
abstract class LayoutConstants {
  /// Height of the mobile bottom navigation bar.
  static const double bottomBarHeight = 60;

  /// Height of the mobile player bar while collapsed (drag to open).
  static const double playerCollapsedHeight = bottomBarHeight;

  /// Height the mobile player bar expands to when dragged open.
  static const double playerExpandedHeight = 300;

  /// Diameter of the circular actions used in app bars and cards.
  static const double appBarActionSize = 44;
}