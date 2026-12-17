import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/utils/theme_utils/elements_spacing_extension.dart';

class PopupDialogLayout extends StatelessWidget {
  const PopupDialogLayout({
    super.key,
    required this.title,
    required this.body,
    this.isDismissible = true,
    this.alignment = Alignment.center,
    this.padding = StyleConstants.edgeInsetsH16B24,
    this.margin,
    this.headerBodySpacing = 16,
  });

  final Widget title;
  final Widget body;
  final Alignment alignment;
  final bool isDismissible;
  final EdgeInsets padding;

  /// Gutter kept between the dialog and the viewport edges.
  ///
  /// `null` (the default) resolves to [ResponsiveMetrics.dialogInset] for the
  /// current screen family, so a phone keeps a tight margin while a desktop
  /// window keeps a comfortable one. The compact dialogs opened from the player
  /// bar pass an explicit value because they already sit inside an inset sheet.
  final EdgeInsets? margin;
  final double headerBodySpacing;

  /// Material's minimum dialog width, kept as a floor so a short dialog does
  /// not collapse to a sliver.
  static const double _minWidth = 280;

  @override
  Widget build(BuildContext context) {
    final ResponsiveMetrics metrics = context.responsive;
    final EdgeInsets inset = margin ?? EdgeInsets.all(metrics.dialogInset);

    // Space the dialog actually has once the inset is taken out. The upper
    // bound is what stops a dialog opened on a 1600px window from stretching
    // across it: the bodies contain Rows of Expanded buttons, which would
    // otherwise claim every pixel they are handed. The floor is clamped to the
    // available width so a narrow phone still fits.
    final double available =
        (MediaQuery.sizeOf(context).width - inset.horizontal).clamp(0, double.infinity).toDouble();

    return Dialog(
      alignment: alignment,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.0),
      ),
      insetPadding: inset,
      constraints: BoxConstraints(
        minWidth: available < _minWidth ? available : _minWidth,
        maxWidth: metrics.dialogMaxWidth,
      ),
      elevation: 5,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: StyleConstants.edgeInsetsH16T24,
            child: _getDialogHeader(context),
          ),
          Flexible(
            child: Padding(padding: padding, child: body),
          ),
        ].withVerticalElementsSpacing(headerBodySpacing),
      ),
    );
  }

  Widget _getDialogHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        if (isDismissible) _getCloseDialogButton(context),
      ],
    );
  }

  _getCloseDialogButton(BuildContext context) {
    return GestureDetector(
      onTap: _popDialog(context, null),
      child: const Icon(IconConstants.close),
    );
  }

  VoidCallback _popDialog(BuildContext context, result) {
    return () => AutoRouter.of(context).pop(result);
  }
}
