import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/view/shared_components/filter_chip_widget.dart';
import 'package:material_ui/material_ui.dart';

class SortButton<T> extends StatelessWidget {
  SortButton({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
    required this.labelOf,
    required this.iconOf,
  });

  final List<T> options;
  final T selected;
  final ValueChanged<T> onSelect;
  final String Function(T option) labelOf;
  final IconData Function(T option) iconOf;
  final MenuController _controller = MenuController();
  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      controller: _controller,
      reservedPadding: EdgeInsets.zero,
      builder: (context, controller, _) => IconButton.filledTonal(
        tooltip: "Sort",
        icon: Icon(
          controller.isOpen ? IconConstants.close : IconConstants.sort,
          color: ColorConstants.blackish,
          size: 20,
        ),
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
        style: IconButton.styleFrom(
          side: const BorderSide(
            color: ColorConstants.paleGrey01,
            width: 2,
          ),
        ),
      ),
      menuChildren: options
          .map((option) => Container(
                alignment: Alignment.centerRight,
                child: FilterChipWidget(
                  label: labelOf(option),
                  icon: iconOf(option),
                  isSelected: option == selected,
                  onSelected: () {
                    onSelect(option);
                    _controller.close();
                  },
                  backgroundColor: ColorConstants.white,
                  selectedColor: Theme.of(context).primaryColor,
                  showClose: false,
                ),
              ))
          .toList(),
      consumeOutsideTap: true,
      animated: true,
      style: MenuStyle(
        elevation: WidgetStateProperty.all(0),
        // elevation: WidgetStateProperty.all(1),
        backgroundColor: WidgetStateProperty.all(Colors.transparent),
        // backgroundColor: WidgetStateProperty.all(ColorConstants.spotifyBlack.withAlpha(30)),
        padding: WidgetStateProperty.all(StyleConstants.edgeInsetsH8V4),
      ),
    );
  }
}
