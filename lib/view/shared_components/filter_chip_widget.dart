import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:material_ui/material_ui.dart';

class FilterChipWidget extends StatelessWidget {
  final String label;
  final IconData? icon;
  final double iconSize;
  final Color? iconColor;
  final bool isSelected;
  final VoidCallback? onSelected;
  final VoidCallback? onDeselected;
  final EdgeInsets padding;
  final Color backgroundColor;
  final Color? selectedColor;
  final bool hasBorder;
  final bool isDisabled;
  final bool showClose;

  const FilterChipWidget({
    super.key,
    required this.label,
    required this.icon,
    this.iconSize = 18,
    this.iconColor,
    required this.isSelected,
    this.onSelected,
    this.onDeselected,
    this.padding = StyleConstants.edgeInsetsH16V8,
    this.backgroundColor = ColorConstants.white,
    this.selectedColor,
    this.hasBorder = true,
    this.isDisabled = false,
    this.showClose = true,
  });

  @override
  Widget build(BuildContext context) {
    TextTheme textTheme = Theme.of(context).textTheme;

    return ElevatedButton(
      onPressed: () {
        if (isDisabled) {
          return;
        } else if (isSelected) {
          onDeselected?.call();
        } else {
          onSelected?.call();
        }
      },
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.all<Color>(
          isSelected ? selectedColor ?? Theme.of(context).primaryColor : backgroundColor,
        ),
        overlayColor: WidgetStateProperty.all<Color>(
          (isSelected ? backgroundColor : ColorConstants.blackish).withValues(alpha: 0.1),
        ),
        shape: WidgetStateProperty.all<RoundedRectangleBorder>(
          RoundedRectangleBorder(
            side: _getChipBorder(context),
            borderRadius: StyleConstants.radius80,
          ),
        ),
        elevation: WidgetStateProperty.all<double>(0),
        padding: WidgetStateProperty.all<EdgeInsets>(padding),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: iconSize,
            color: iconColor ?? _getColor(),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: textTheme.bodyL.copyWith(
              color: _getColor(),
            ),
          ),
          if (isSelected && showClose) _getCloseIcon()
        ],
      ),
    );
  }

  Color _getColor() => isSelected ? backgroundColor : ColorConstants.blackish;

  Container _getCloseIcon() {
    return Container(
      margin: StyleConstants.edgeInsetsL8,
      child: const Icon(
        IconConstants.close,
        size: 20,
        color: ColorConstants.white,
      ),
    );
  }

  BorderSide _getChipBorder(BuildContext context) {
    if (hasBorder) {
      return BorderSide(
        color: isSelected ? selectedColor ?? Theme.of(context).primaryColor : ColorConstants.paleGrey01,
        width: 2,
      );
    } else {
      return BorderSide.none;
    }
  }
}
