import 'package:flutter/widgets.dart';

/// Caps [child] to [maxWidth] and centres it in the space available.
///
/// Without a cap, a page that looks right on a phone turns into a single
/// column of text and cards stretched across a 27" monitor. Implemented with a
/// [LayoutBuilder] plus symmetric padding rather than `Center` +
/// `ConstrainedBox` so it behaves identically whether the incoming constraints
/// are tight or loose, and never fights the parent over them.
///
/// Returns [child] untouched when the limit is `null`, the viewport is narrower
/// than the limit, or the width is unbounded (horizontal scrollers).
class MaxWidthBox extends StatelessWidget {
  const MaxWidthBox({
    super.key,
    required this.child,
    this.maxWidth,
  });

  final Widget child;

  /// Upper bound in logical pixels. `null` disables the cap.
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final double? limit = maxWidth;
    if (limit == null) return child;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth) return child;

        final double available = constraints.maxWidth;
        if (available <= limit) return child;

        // Equal gutters on both sides centre the content without changing the
        // constraints the child is laid out under.
        final double gutter = (available - limit) / 2;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: child,
        );
      },
    );
  }
}