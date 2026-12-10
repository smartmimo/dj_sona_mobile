// **************************************************************************
// AutoRouteGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND

// **************************************************************************
// AutoRouteGenerator
// **************************************************************************
//
// ignore_for_file: type=lint

part of 'app_router.dart';

class _$AppRouter extends RootStackRouter {
  _$AppRouter([GlobalKey<NavigatorState>? navigatorKey]) : super(navigatorKey);

  @override
  final Map<String, PageFactory> pagesMap = {
    MainRouter.name: (routeData) {
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: const AppWrapper(),
      );
    },
    LandingRoute.name: (routeData) {
      final args = routeData.argsAs<LandingRouteArgs>(
          orElse: () => const LandingRouteArgs());
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: LandingPage(key: args.key),
      );
    },
    HomeRoute.name: (routeData) {
      final args =
          routeData.argsAs<HomeRouteArgs>(orElse: () => const HomeRouteArgs());
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: HomePage(key: args.key),
      );
    },
    PlaylistsTabRoute.name: (routeData) {
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: const PlaylistsTab(),
      );
    },
    LikedSongsRoute.name: (routeData) {
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: const LikedSongsPage(),
      );
    },
    SpotifyTabRoute.name: (routeData) {
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: const SpotifyTab(),
      );
    },
    AppInfoRoute.name: (routeData) {
      final args = routeData.argsAs<AppInfoRouteArgs>(
          orElse: () => const AppInfoRouteArgs());
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: AppInfoPage(key: args.key),
      );
    },
    PlaylistsRoute.name: (routeData) {
      final args = routeData.argsAs<PlaylistsRouteArgs>(
          orElse: () => const PlaylistsRouteArgs());
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: PlaylistsPage(key: args.key),
      );
    },
    PlaylistScreenRoute.name: (routeData) {
      final args = routeData.argsAs<PlaylistScreenRouteArgs>();
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: PlaylistScreenPage(
          key: args.key,
          playlistName: args.playlistName,
        ),
      );
    },
    SpotifyRoute.name: (routeData) {
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: const SpotifyPage(),
      );
    },
    SpotifyLoginWebviewRoute.name: (routeData) {
      final args = routeData.argsAs<SpotifyLoginWebviewRouteArgs>();
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: SpotifyLoginWebview(
          key: args.key,
          cubit: args.cubit,
          purgeSession: args.purgeSession,
        ),
      );
    },
    SpotifyPlaylistRoute.name: (routeData) {
      final args = routeData.argsAs<SpotifyPlaylistRouteArgs>();
      return MaterialPageX<dynamic>(
        routeData: routeData,
        child: SpotifyPlaylistPage(
          key: args.key,
          spotifyCubit: args.spotifyCubit,
          playlist: args.playlist,
        ),
      );
    },
  };

  @override
  List<RouteConfig> get routes => [
        RouteConfig(
          MainRouter.name,
          path: '/',
          children: [
            RouteConfig(
              LandingRoute.name,
              path: '',
              parent: MainRouter.name,
              children: [
                RouteConfig(
                  HomeRoute.name,
                  path: '',
                  parent: LandingRoute.name,
                ),
                RouteConfig(
                  PlaylistsTabRoute.name,
                  path: 'playlists-tab',
                  parent: LandingRoute.name,
                  children: [
                    RouteConfig(
                      PlaylistsRoute.name,
                      path: '',
                      parent: PlaylistsTabRoute.name,
                    ),
                    RouteConfig(
                      PlaylistScreenRoute.name,
                      path: 'playlist-screen-page',
                      parent: PlaylistsTabRoute.name,
                    ),
                  ],
                ),
                RouteConfig(
                  LikedSongsRoute.name,
                  path: 'liked-songs-page',
                  parent: LandingRoute.name,
                ),
                RouteConfig(
                  SpotifyTabRoute.name,
                  path: 'spotify-tab',
                  parent: LandingRoute.name,
                  children: [
                    RouteConfig(
                      SpotifyRoute.name,
                      path: '',
                      parent: SpotifyTabRoute.name,
                    ),
                    RouteConfig(
                      SpotifyLoginWebviewRoute.name,
                      path: 'spotify-login-webview',
                      parent: SpotifyTabRoute.name,
                    ),
                    RouteConfig(
                      SpotifyPlaylistRoute.name,
                      path: 'spotify-playlist-page',
                      parent: SpotifyTabRoute.name,
                    ),
                  ],
                ),
                RouteConfig(
                  AppInfoRoute.name,
                  path: 'app-info-page',
                  parent: LandingRoute.name,
                ),
              ],
            )
          ],
        )
      ];
}

/// generated route for
/// [AppWrapper]
class MainRouter extends PageRouteInfo<void> {
  const MainRouter({List<PageRouteInfo>? children})
      : super(
          MainRouter.name,
          path: '/',
          initialChildren: children,
        );

  static const String name = 'MainRouter';
}

/// generated route for
/// [LandingPage]
class LandingRoute extends PageRouteInfo<LandingRouteArgs> {
  LandingRoute({
    Key? key,
    List<PageRouteInfo>? children,
  }) : super(
          LandingRoute.name,
          path: '',
          args: LandingRouteArgs(key: key),
          initialChildren: children,
        );

  static const String name = 'LandingRoute';
}

class LandingRouteArgs {
  const LandingRouteArgs({this.key});

  final Key? key;

  @override
  String toString() {
    return 'LandingRouteArgs{key: $key}';
  }
}

/// generated route for
/// [HomePage]
class HomeRoute extends PageRouteInfo<HomeRouteArgs> {
  HomeRoute({Key? key})
      : super(
          HomeRoute.name,
          path: '',
          args: HomeRouteArgs(key: key),
        );

  static const String name = 'HomeRoute';
}

class HomeRouteArgs {
  const HomeRouteArgs({this.key});

  final Key? key;

  @override
  String toString() {
    return 'HomeRouteArgs{key: $key}';
  }
}

/// generated route for
/// [PlaylistsTab]
class PlaylistsTabRoute extends PageRouteInfo<void> {
  const PlaylistsTabRoute({List<PageRouteInfo>? children})
      : super(
          PlaylistsTabRoute.name,
          path: 'playlists-tab',
          initialChildren: children,
        );

  static const String name = 'PlaylistsTabRoute';
}

/// generated route for
/// [LikedSongsPage]
class LikedSongsRoute extends PageRouteInfo<void> {
  const LikedSongsRoute()
      : super(
          LikedSongsRoute.name,
          path: 'liked-songs-page',
        );

  static const String name = 'LikedSongsRoute';
}

/// generated route for
/// [SpotifyTab]
class SpotifyTabRoute extends PageRouteInfo<void> {
  const SpotifyTabRoute({List<PageRouteInfo>? children})
      : super(
          SpotifyTabRoute.name,
          path: 'spotify-tab',
          initialChildren: children,
        );

  static const String name = 'SpotifyTabRoute';
}

/// generated route for
/// [AppInfoPage]
class AppInfoRoute extends PageRouteInfo<AppInfoRouteArgs> {
  AppInfoRoute({Key? key})
      : super(
          AppInfoRoute.name,
          path: 'app-info-page',
          args: AppInfoRouteArgs(key: key),
        );

  static const String name = 'AppInfoRoute';
}

class AppInfoRouteArgs {
  const AppInfoRouteArgs({this.key});

  final Key? key;

  @override
  String toString() {
    return 'AppInfoRouteArgs{key: $key}';
  }
}

/// generated route for
/// [PlaylistsPage]
class PlaylistsRoute extends PageRouteInfo<PlaylistsRouteArgs> {
  PlaylistsRoute({Key? key})
      : super(
          PlaylistsRoute.name,
          path: '',
          args: PlaylistsRouteArgs(key: key),
        );

  static const String name = 'PlaylistsRoute';
}

class PlaylistsRouteArgs {
  const PlaylistsRouteArgs({this.key});

  final Key? key;

  @override
  String toString() {
    return 'PlaylistsRouteArgs{key: $key}';
  }
}

/// generated route for
/// [PlaylistScreenPage]
class PlaylistScreenRoute extends PageRouteInfo<PlaylistScreenRouteArgs> {
  PlaylistScreenRoute({
    Key? key,
    required String playlistName,
  }) : super(
          PlaylistScreenRoute.name,
          path: 'playlist-screen-page',
          args: PlaylistScreenRouteArgs(
            key: key,
            playlistName: playlistName,
          ),
        );

  static const String name = 'PlaylistScreenRoute';
}

class PlaylistScreenRouteArgs {
  const PlaylistScreenRouteArgs({
    this.key,
    required this.playlistName,
  });

  final Key? key;

  final String playlistName;

  @override
  String toString() {
    return 'PlaylistScreenRouteArgs{key: $key, playlistName: $playlistName}';
  }
}

/// generated route for
/// [SpotifyPage]
class SpotifyRoute extends PageRouteInfo<void> {
  const SpotifyRoute()
      : super(
          SpotifyRoute.name,
          path: '',
        );

  static const String name = 'SpotifyRoute';
}

/// generated route for
/// [SpotifyLoginWebview]
class SpotifyLoginWebviewRoute
    extends PageRouteInfo<SpotifyLoginWebviewRouteArgs> {
  SpotifyLoginWebviewRoute({
    Key? key,
    required SpotifyCubit cubit,
    bool purgeSession = false,
  }) : super(
          SpotifyLoginWebviewRoute.name,
          path: 'spotify-login-webview',
          args: SpotifyLoginWebviewRouteArgs(
            key: key,
            cubit: cubit,
            purgeSession: purgeSession,
          ),
        );

  static const String name = 'SpotifyLoginWebviewRoute';
}

class SpotifyLoginWebviewRouteArgs {
  const SpotifyLoginWebviewRouteArgs({
    this.key,
    required this.cubit,
    this.purgeSession = false,
  });

  final Key? key;

  final SpotifyCubit cubit;

  final bool purgeSession;

  @override
  String toString() {
    return 'SpotifyLoginWebviewRouteArgs{key: $key, cubit: $cubit, purgeSession: $purgeSession}';
  }
}

/// generated route for
/// [SpotifyPlaylistPage]
class SpotifyPlaylistRoute extends PageRouteInfo<SpotifyPlaylistRouteArgs> {
  SpotifyPlaylistRoute({
    Key? key,
    required SpotifyCubit spotifyCubit,
    required SpotifyPlaylist playlist,
  }) : super(
          SpotifyPlaylistRoute.name,
          path: 'spotify-playlist-page',
          args: SpotifyPlaylistRouteArgs(
            key: key,
            spotifyCubit: spotifyCubit,
            playlist: playlist,
          ),
        );

  static const String name = 'SpotifyPlaylistRoute';
}

class SpotifyPlaylistRouteArgs {
  const SpotifyPlaylistRouteArgs({
    this.key,
    required this.spotifyCubit,
    required this.playlist,
  });

  final Key? key;

  final SpotifyCubit spotifyCubit;

  final SpotifyPlaylist playlist;

  @override
  String toString() {
    return 'SpotifyPlaylistRouteArgs{key: $key, spotifyCubit: $spotifyCubit, playlist: $playlist}';
  }
}
