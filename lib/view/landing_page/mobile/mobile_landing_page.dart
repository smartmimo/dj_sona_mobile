import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/layout_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/utils/image_utils.dart';
import 'package:djsona_mobile/view/landing_page/audio_player_opener.dart';
import 'package:djsona_mobile/view/landing_page/menu_items_manager.dart';
import 'package:djsona_mobile/view/landing_page/playback_status_badges.dart';
import 'package:djsona_mobile/view/shared_components/system_overlay_style.dart';

/// Phone and narrow-window shell.
///
/// Keeps the layout the app was designed around: the four sections live in a
/// bottom navigation bar, and the player is a bar pinned above it that the user
/// drags vertically to reveal the full transport controls.
///
/// Both of those are touch affordances. On a mouse they are invisible — there
/// is no hint that a bar can be dragged — which is why wide screens get
/// [DesktopLandingPage] instead.
class MobileLandingPage extends StatelessWidget {
  // Not const: the cubit is resolved from the service locator, which is a call.
  MobileLandingPage({super.key});

  final AppStateCubit _appStateCubit = serviceLocator.get<AppStateCubit>();

  @override
  Widget build(context) {
    return SystemOverlayStyle.semiDark(
      color: Theme.of(context).colorScheme.primary,
      child: AutoTabsScaffold(
        resizeToAvoidBottomInset: false,
        routes: List<PageRouteInfo>.from(
          MenuItemsManager.menuItems.map((item) => item.route),
        ),
        builder: (context, child, _) {
          return Container(
            color: ImageUtils.lightenColor(Theme.of(context).colorScheme.secondary, 0.6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      child,
                      Positioned(
                        bottom: 4,
                        left: 4,
                        child: PlaybackStatusBadges(),
                      ),
                      Positioned(
                        bottom: 4,
                        right: 4,
                        child: ConnectivityBadge(),
                      ),
                    ],
                  ),
                ),
                const AudioPlayerOpener(),
              ],
            ),
          );
        },
        bottomNavigationBuilder: (_, tabsRouter) {
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (_, __) async {
              tabsRouter.setActiveIndex(0);
              _appStateCubit.setIsSpotifyPage(false);
            },
            child: Container(
              height: LayoutConstants.bottomBarHeight,
              color: Theme.of(context).colorScheme.primary,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List<Widget>.from(
                  // asMap().entries keeps each item's original index instead of
                  // running an O(n) indexOf per visible item.
                  MenuItemsManager.menuItems.asMap().entries.where((entry) => entry.value.isVisible).map(
                        (entry) => _getMenuItem(
                          Theme.of(context).textTheme,
                          tabsRouter,
                          entry.key,
                          text: entry.value.text,
                          icon: entry.value.icon,
                          activeIcon: entry.value.activeIcon,
                        ),
                      ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _getMenuItem(
    TextTheme textTheme,
    TabsRouter tabsRouter,
    int index, {
    required String text,
    required IconData icon,
    required IconData activeIcon,
  }) {
    return Expanded(
      child: ElevatedButton(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.all<Color>(Colors.transparent),
          elevation: WidgetStateProperty.all<double>(0),
          shape: WidgetStateProperty.all<RoundedRectangleBorder>(
            const RoundedRectangleBorder(),
          ),
          overlayColor: WidgetStateProperty.all<Color>(ColorConstants.blackish.withValues(alpha: 0.1)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            tabsRouter.activeIndex == index
                ? Icon(activeIcon, color: ColorConstants.white)
                : Icon(icon, color: ColorConstants.white),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(
                  height: 1.5,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: ColorConstants.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        onPressed: () {
          tabsRouter.setActiveIndex(index);
          _appStateCubit.setIsSpotifyPage(text == MenuItemsManager.spotify.text);
        },
      ),
    );
  }
}