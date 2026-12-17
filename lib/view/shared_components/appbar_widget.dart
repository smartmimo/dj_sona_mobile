import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/view/shared_components/responsive/max_width_box.dart';
import 'package:flutter/services.dart';

class AppBarWidget extends StatelessWidget implements PreferredSizeWidget {
  const AppBarWidget({
    super.key,
    required this.content,
    this.leading,
    this.height = defaultHeight,
  });

  final Widget content;
  final Widget? leading;

  /// Height the bar reserves for itself.
  ///
  /// Pages pass [ResponsiveMetrics.appBarHeight] so the bar lines up with the
  /// desktop sidebar header. It is a constructor argument rather than something
  /// read from the scope inside [build] because [preferredSize] has no
  /// [BuildContext], and the scaffold reads it to lay the bar out.
  final double height;

  @override
  Size get preferredSize => Size.fromHeight(height);

  static const double leadingSize = 44;
  static const double defaultHeight = 70;

  @override
  Widget build(context) {
    return AppBar(
      systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      automaticallyImplyLeading: false,
      elevation: 0,
      backgroundColor: Theme.of(context).colorScheme.primary,
      excludeHeaderSemantics: true,
      centerTitle: true,
      title: SizedBox(
        height: leadingSize,
        // Capped so the search field and the page titles do not stretch across
        // a wide window; the bar itself stays full-bleed.
        child: MaxWidthBox(
          maxWidth: context.responsive.contentMaxWidth,
          child: content,
        ),
      ),
      leading: Padding(
        padding: StyleConstants.edgeInsetsL8,
        child: GestureDetector(
          onTap: () {
            AutoTabsRouter.of(context).setActiveIndex(4);
          },
          child: leading ??
            CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.secondary,
                child: ClipRRect(
                  borderRadius: StyleConstants.radius100,
                  child: Image.asset("assets/images/dj_sona_icon_2.png"),
                ),
              ),
            ),
      ),
      leadingWidth: leadingSize + 8,
      titleSpacing: 8,
      toolbarHeight: preferredSize.height,
      flexibleSpace: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/overlay.png'),
            fit: BoxFit.fill,
          ),
        ),
      ),
    );
  }
}
