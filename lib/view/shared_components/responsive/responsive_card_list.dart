import 'package:flutter/widgets.dart';

import 'package:djsona_mobile/utils/responsive/responsive.dart';

/// Renders [itemCount] cards as a single column on mobile and as a responsive
/// grid on tablet and desktop.
///
/// Drop-in replacement for the `ListView.builder` the pages used before: the
/// [itemBuilder] now returns the bare card, because the vertical gap that the
/// pages used to add with a wrapping `Padding` is handled here (as list
/// padding on mobile, as `mainAxisSpacing` in the grid).
///
/// The column count is resolved from the *real* available width rather than
/// from the breakpoint alone: a 1024px desktop with an expanded sidebar leaves
/// roughly 760px, which cannot hold three 320px cards, so it correctly settles
/// on two.
class ResponsiveCardList extends StatelessWidget {
  const ResponsiveCardList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.padding = EdgeInsets.zero,
    this.cardHeight = _defaultCardHeight,
    this.physics,
  });

  /// Height a single card occupies, used to derive the grid row height.
  ///
  /// `SongCard` and `PlaylistCard` are both 100px tall; pass a different value
  /// when laying out cards of another shape so rows are not stretched.
  static const double _defaultCardHeight = 100;

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final EdgeInsets padding;

  /// Intrinsic height of one card, in logical pixels.
  final double cardHeight;

  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    final ResponsiveMetrics metrics = context.responsive;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth) {
          return _buildList(context, metrics);
        }

        // Measure after removing the horizontal padding: that is the space the
        // cards actually get to occupy.
        final double available =
            (constraints.maxWidth - padding.horizontal).clamp(0, double.infinity).toDouble();
        final int columns = metrics.resolveCardColumns(available);

        if (columns <= 1) return _buildList(context, metrics);
        return _buildGrid(context, metrics, columns, available);
      },
    );
  }

  Widget _buildList(BuildContext context, ResponsiveMetrics metrics) {
    return ListView.separated(
      padding: padding,
      itemCount: itemCount,
      separatorBuilder: (_, __) => SizedBox(height: metrics.cardSpacing),
      itemBuilder: itemBuilder,
      physics: physics ?? const AlwaysScrollableScrollPhysics(),
    );
  }

  Widget _buildGrid(BuildContext context, ResponsiveMetrics metrics, int columns, double available) {
    final double columnWidth = (available - (columns - 1) * metrics.cardSpacing) / columns;

    return GridView.builder(
      padding: padding,
      itemCount: itemCount,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: metrics.cardSpacing,
        mainAxisSpacing: metrics.cardSpacing,
        // Deriving the ratio from the resolved column width keeps every row
        // exactly `cardHeight` tall instead of letting the grid stretch rows to
        // fill the viewport height.
        childAspectRatio: columnWidth / cardHeight,
      ),
      itemBuilder: itemBuilder,
      physics: physics ?? const AlwaysScrollableScrollPhysics(),
    );
  }
}