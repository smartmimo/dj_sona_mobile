/// Single import for the responsive layer.
///
/// Brings in [ResponsiveScope] (the inherited widget), [ResponsiveScreen]
/// (the viewport snapshot), [ResponsiveMetrics] (the per-family layout numbers)
/// and the `context.isMobile` / `context.responsive.*` helpers.
library responsive;

export 'responsive_breakpoints.dart';
export 'responsive_builder.dart';
export 'responsive_metrics.dart';
export 'responsive_scope.dart';
export 'responsive_screen.dart';
export 'screen_type.dart';