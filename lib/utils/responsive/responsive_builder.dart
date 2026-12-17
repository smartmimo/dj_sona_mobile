import 'package:flutter/widgets.dart';

import 'responsive_metrics.dart';
import 'responsive_scope.dart';
import 'responsive_screen.dart';
import 'screen_type.dart';

/// Rebuilds its subtree with the current [ResponsiveScreen] on resize.
///
/// For the cases where the *structure* of the tree changes per family rather
/// than just a number — a sidebar versus a bottom bar, a grid versus a list.
/// Prefer the `context.isDesktop` / `context.responsive.*` helpers when a
/// single value is all that varies.
class ResponsiveBuilder extends StatelessWidget {
  const ResponsiveBuilder({
    super.key,
    required this.builder,
  });

  final Widget Function(BuildContext context, ResponsiveScreen screen) builder;

  @override
  Widget build(BuildContext context) => builder(context, ResponsiveScope.of(context));
}

/// Chooses a value per screen family, falling back to the next smaller one.
///
/// `const ResponsiveValue<int>(mobile: 1, tablet: 2)` yields 1 on mobile, 2 on
/// tablet and 2 on desktop: an omitted entry inherits from the family below it,
/// so only the differences need to be spelled out.
@immutable
class ResponsiveValue<T> {
  const ResponsiveValue({
    required this.mobile,
    this.tablet,
    this.desktop,
  });

  final T mobile;
  final T? tablet;
  final T? desktop;

  /// The value for [type], walking down to the nearest defined family.
  T resolve(ScreenType type) => switch (type) {
        ScreenType.mobile => mobile,
        ScreenType.tablet => tablet ?? mobile,
        ScreenType.desktop => desktop ?? tablet ?? mobile,
      };

  /// The value for the screen behind [context].
  T resolveFor(BuildContext context) => resolve(ResponsiveScope.of(context).screenType);

  /// The metrics for the screen behind [context], or the mobile set when no
  /// [ResponsiveScope] is mounted.
  static ResponsiveMetrics metricsFor(BuildContext context) => ResponsiveScope.metricsOf(context);
}