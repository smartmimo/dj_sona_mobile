import 'screen_type.dart';

/// Logical-pixel boundaries between the [ScreenType] families.
///
/// These are compared against the *logical* width reported by `MediaQuery`, so
/// a browser at 200% zoom reports a narrower window and gets the compact
/// layout — which is the behaviour users expect, unlike raw CSS pixels.
abstract class ResponsiveBreakpoints {
  /// Largest width still treated as a phone.
  static const double mobileMax = 639;

  /// Largest width still treated as a tablet.
  static const double tabletMax = 1023;

  /// Width at which the desktop layout takes over.
  static const double desktopMin = tabletMax + 1;

  /// Width at which a very wide desktop gets extra breathing room.
  static const double wideMin = 1440;

  /// Maps a viewport [width] to the [ScreenType] that should lay it out.
  static ScreenType typeFor(double width) {
    if (width <= mobileMax) return ScreenType.mobile;
    if (width <= tabletMax) return ScreenType.tablet;
    return ScreenType.desktop;
  }

  /// True when [width] is wide enough to host a side navigation rail.
  static bool hasRoomForSideNavigation(double width) => typeFor(width).hasSideNavigation;
}