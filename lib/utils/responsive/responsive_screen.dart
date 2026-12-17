import 'package:flutter/widgets.dart';

import 'responsive_breakpoints.dart';
import 'screen_type.dart';

/// Immutable snapshot of the space the app currently has to draw in.
///
/// Created once per frame from `MediaQuery` and published through
/// [ResponsiveScope], so widgets read a single consistent size instead of each
/// querying `MediaQuery` (and potentially disagreeing after a resize).
@immutable
class ResponsiveScreen {
  const ResponsiveScreen({required this.width, required this.height});

  /// Snapshot taken from the ambient [MediaQuery].
  factory ResponsiveScreen.fromContext(BuildContext context) =>
      ResponsiveScreen.fromMediaQuery(MediaQuery.of(context));

  factory ResponsiveScreen.fromMediaQuery(MediaQueryData mediaQuery) => ResponsiveScreen(
        width: mediaQuery.size.width,
        height: mediaQuery.size.height,
      );

  /// The viewport width in logical pixels.
  final double width;

  /// The viewport height in logical pixels.
  final double height;

  /// The layout family [width] falls into.
  ///
  /// A getter rather than a field computed in the constructor: the breakpoint
  /// mapping is a method call, which a `const` constructor cannot evaluate.
  /// Deriving it keeps the snapshot immutable *and* const-constructible, so
  /// callers can build a fallback screen without an allocation dance.
  ScreenType get screenType => ResponsiveBreakpoints.typeFor(width);

  bool get isMobile => screenType.isMobile;

  bool get isTablet => screenType.isTablet;

  bool get isDesktop => screenType.isDesktop;

  /// True when the viewport is at least [minWidth] logical pixels wide.
  ///
  /// Useful for one-off tweaks that should not deserve a whole [ScreenType].
  bool isAtLeast(double minWidth) => width >= minWidth;

  /// True on very wide desktops, where extra whitespace can be spent on
  /// roomier paddings rather than stretched content.
  bool get isWide => width >= ResponsiveBreakpoints.wideMin;

  /// Width minus [reserved], clamped to zero. Handy for asking "how much room
  /// is left once the side navigation is drawn".
  double availableWidth(double reserved) => (width - reserved).clamp(0, double.infinity).toDouble();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResponsiveScreen && other.width == width && other.height == height && other.screenType == screenType;

  @override
  int get hashCode => Object.hash(width, height, screenType);

  @override
  String toString() => 'ResponsiveScreen(${width.toStringAsFixed(0)}x${height.toStringAsFixed(0)}, ${screenType.label})';
}