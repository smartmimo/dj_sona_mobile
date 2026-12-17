import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/utils/image_utils.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/view/landing_page/desktop/desktop_audio_player_bar.dart';
import 'package:djsona_mobile/view/landing_page/desktop/desktop_navigation_sidebar.dart';
import 'package:djsona_mobile/view/landing_page/menu_items_manager.dart';
import 'package:djsona_mobile/view/landing_page/playback_status_badges.dart';
import 'package:djsona_mobile/view/shared_components/system_overlay_style.dart';

/// Tablet and desktop shell.
///
/// Two differences from [MobileLandingPage], both driven by the pointer rather
/// than by aesthetics:
///
/// * the four sections move from a bottom bar into a persistent left sidebar,
///   so they stay visible while the page scrolls instead of eating the bottom
///   60px of the viewport;
/// * the player is a permanent horizontal bar with every transport control
///   visible, replacing the mobile bar whose full controls are hidden behind a
///   vertical drag that nothing tells a mouse user exists.
///
/// The sidebar owns no routing state. [AutoTabsScaffold] still owns the active
/// tab and the app-wide accent that follows the Spotify section, so this widget
/// only reports what was selected and lets the caller apply it.
class DesktopLandingPage extends StatefulWidget {
  const DesktopLandingPage({super.key});

  @override
  State<DesktopLandingPage> createState() => _DesktopLandingPageState();
}

class _DesktopLandingPageState extends State<DesktopLandingPage> {
  final AppStateCubit _appStateCubit = serviceLocator.get<AppStateCubit>();

  /// Null until the user touches the toggle, so the sidebar starts in the
  /// family's default state (expanded on desktop, collapsed on tablet) and a
  /// resize that crosses a breakpoint still lands somewhere sensible.
  bool? _isSidebarExpanded;

  @override
  Widget build(BuildContext context) {
    final ResponsiveMetrics metrics = context.responsive;
    final bool isExpanded = _isSidebarExpanded ?? metrics.sideNavigationStartsExpanded;

    return SystemOverlayStyle.semiDark(
      color: Theme.of(context).colorScheme.primary,
      child: AutoTabsScaffold(
        resizeToAvoidBottomInset: false,
        routes: List<PageRouteInfo>.from(
          MenuItemsManager.menuItems.map((item) => item.route),
        ),
        builder: (context, child, _) {
          // Read the router from *this* context, never from the outer build.
          // AutoTabsScaffold wraps everything it hands to `builder` in an
          // AutoTabsRouter, so only this context descends from it; the outer
          // build context sits above that wrapper and throws "AutoTabsRouter
          // operation requested with a context that does not include an
          // AutoTabsRouter". MobileLandingPage never hit it because it only
          // ever sees the router through bottomNavigationBuilder's parameter.
          final TabsRouter tabsRouter = context.tabsRouter;

          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (_, __) {
              tabsRouter.setActiveIndex(0);
              _appStateCubit.setIsSpotifyPage(false);
            },
            child: Container(
              color: ImageUtils.lightenColor(Theme.of(context).colorScheme.secondary, 0.6),
              child: Row(
                children: [
                  DesktopNavigationSidebar(
                    tabsRouter: tabsRouter,
                    isExpanded: isExpanded,
                    onToggleExpanded: () => setState(() {
                      _isSidebarExpanded = !isExpanded;
                    }),
                    onSectionSelected: (item) => _appStateCubit.setIsSpotifyPage(
                      item.text == MenuItemsManager.spotify.text,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          child: Stack(
                            children: [
                              child,
                              // Badges sit in the shell rather than inside each
                              // page, so both shells show the same playback
                              // context in the same place.
                              Positioned(
                                bottom: 8,
                                left: 8,
                                child: PlaybackStatusBadges(),
                              ),
                              Positioned(
                                bottom: 8,
                                right: 8,
                                child: ConnectivityBadge(),
                              ),
                            ],
                          ),
                        ),
                        const DesktopAudioPlayerBar(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}