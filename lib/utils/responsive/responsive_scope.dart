import 'package:flutter/widgets.dart';

import 'responsive_metrics.dart';
import 'responsive_screen.dart';
import 'screen_type.dart';

/// Publishes the current [ResponsiveScreen] (and its [ResponsiveMetrics]) to
/// the widget tree.
///
/// Mounted once, high up in `MaterialApp.builder`, so every route, dialog and
/// overlay reads the same snapshot. Widgets ask for it through the
/// [ResponsiveContextX] extension on `BuildContext` — `context.isDesktop`,
/// `context.responsive.pagePadding` — instead of re-deriving breakpoints from
/// `MediaQuery` at each call site.
///
/// A rebuild of the subtree happens whenever the viewport changes size, which
/// is no more work than the `MediaQuery` dependency that already sits above
/// every page.
class ResponsiveScope extends InheritedWidget {
  const ResponsiveScope({
    super.key,
    required this.screen,
    required super.child,
  });

  final ResponsiveScreen screen;

  /// Layout numbers derived from [screen]. Computed on demand: the switch is
  /// trivial and avoids storing a second copy of the same values.
  ResponsiveMetrics get metrics => ResponsiveMetrics.forScreen(screen);

  /// The nearest scope's screen. Throws when no scope is mounted.
  ///
  /// Registers a dependency so the caller rebuilds on resize.
  static ResponsiveScreen of(BuildContext context) {
    final ResponsiveScope? scope = context.dependOnInheritedWidgetOfExactType<ResponsiveScope>();
    if (scope == null) {
      throw FlutterError(
        'ResponsiveScope is not above this widget.\n'
        'Responsive data is published by ResponsiveScope, which DJSonaMobileApp '
        'mounts inside MaterialApp.builder. Either mount the app through that '
        'widget, or wrap the subtree in a ResponsiveScope for tests.',
      );
    }
    return scope.screen;
  }

  /// Like [of] but returns null when no scope is mounted.
  ///
  /// For widgets that must also work outside the app shell (unit tests,
  /// previews) and are happy to fall back to a default layout.
  static ResponsiveScreen? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ResponsiveScope>()?.screen;

  /// Metrics for the nearest scope, or the mobile set when no scope is mounted.
  ///
  /// Never throws, so it is safe in widgets that may be rendered in isolation.
  static ResponsiveMetrics metricsOf(BuildContext context) =>
      ResponsiveMetrics.forScreen(maybeOf(context) ?? const ResponsiveScreen(width: 0, height: 0));

  @override
  bool updateShouldNotify(ResponsiveScope oldWidget) => oldWidget.screen != screen;
}

/// Ergonomic responsive helpers on [BuildContext].
///
/// All of these read the nearest [ResponsiveScope] and register a dependency,
/// so the calling widget rebuilds when the viewport changes size family.
extension ResponsiveContextX on BuildContext {
  /// The current viewport snapshot.
  ResponsiveScreen get responsiveScreen => ResponsiveScope.of(this);

  /// Layout numbers for the current screen family.
  ///
  /// Resolved through [ResponsiveScope.metricsOf], which never throws: a widget
  /// rendered outside the app shell (tests, previews) gets the mobile set rather
  /// than a crash, and the dependency is still registered so it rebuilds on
  /// resize.
  ResponsiveMetrics get responsive => ResponsiveScope.metricsOf(this);

  /// Which layout family the viewport falls into.
  ScreenType get screenType => ResponsiveScope.of(this).screenType;

  /// True on phone-sized viewports (< 640px).
  bool get isMobile => ResponsiveScope.of(this).isMobile;

  /// True on tablet-sized viewports (640-1023px).
  bool get isTablet => ResponsiveScope.of(this).isTablet;

  /// True on desktop-sized viewports (>= 1024px).
  bool get isDesktop => ResponsiveScope.of(this).isDesktop;

  /// True when a side navigation replaces the mobile bottom bar.
  bool get hasSideNavigation => ResponsiveScope.metricsOf(this).hasSideNavigation;

  /// Viewport width in logical pixels.
  double get screenWidth => ResponsiveScope.of(this).width;

  /// Viewport height in logical pixels.
  double get screenHeight => ResponsiveScope.of(this).height;

  /// True when the viewport is at least [minWidth] logical pixels wide.
  bool isAtLeast(double minWidth) => ResponsiveScope.of(this).isAtLeast(minWidth);
}