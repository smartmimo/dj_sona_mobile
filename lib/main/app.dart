import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:djsona_mobile/router/app_router.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';

class DJSonaMobileApp extends StatelessWidget {
  DJSonaMobileApp({super.key});
  final AppRouter appRouter = AppRouter();

  @override
  Widget build(BuildContext context) {
    _applyOrientationLock();
    return _buildAppWidget(context);
  }

  /// Locks the app to portrait, and only where locking it means something.
  ///
  /// On web there is no device orientation to lock — the platform call has no
  /// handler and only produces a rejected future — and on a tablet or desktop
  /// window it would fight the user's resize instead of helping. The decision
  /// is taken from the view's logical size rather than from [ResponsiveScope],
  /// which is mounted further down the tree and so is not visible from here.
  void _applyOrientationLock() {
    if (kIsWeb) return;
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final double width = view.physicalSize.width / view.devicePixelRatio;
    if (!ResponsiveBreakpoints.hasRoomForSideNavigation(width)) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  Widget _buildAppWidget(BuildContext context) {
    return MaterialApp.router(
      builder: (context, child) {
        final MediaQueryData mediaQuery = MediaQuery.of(context).copyWith(
          alwaysUse24HourFormat: true,
          textScaler: const TextScaler.linear(1),
        );
        return MediaQuery(
          data: mediaQuery,
          // ResponsiveScope sits directly under MediaQuery so the entire router
          // tree — pages, dialogs and overlays — reads one consistent viewport
          // snapshot instead of re-deriving breakpoints at every call site.
          child: ResponsiveScope(
            screen: ResponsiveScreen.fromMediaQuery(mediaQuery),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      routerDelegate: AutoRouterDelegate.declarative(
        appRouter,
        routes: (_) => [const MainRouter()],
      ),
      routeInformationParser: appRouter.defaultRouteParser(),
    );
  }
}