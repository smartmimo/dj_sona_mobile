import 'package:djsona_mobile/cubits/spotify_cubit/spotify_playlist_filters.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_state.dart';
import 'package:djsona_mobile/services/spotify_api_provider.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/page.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SpotifyCubit extends Cubit<SpotifyState> {
  SpotifyCubit(this._spotifyLoginApiProvider) : super(SpotifyState());

  final FlutterAppAuth _appAuth = const FlutterAppAuth();
  final SpotifyApiProvider _spotifyLoginApiProvider;

  static const String _SPOTIFY_CLIENT_ID = 'c385c98cfff24e4988e4ef79a1481e3d';
  static const AuthorizationServiceConfiguration _SPOTIFY_CONFIG = AuthorizationServiceConfiguration(
    authorizationEndpoint: 'https://accounts.spotify.com/authorize',
    tokenEndpoint: 'https://accounts.spotify.com/api/token',
  );
  static const String _SPOTIFY_REFRESH_TOKEN_KEY = 'spotify_refresh_token';

  void init() async {
    const FlutterSecureStorage secureStorage = FlutterSecureStorage();
    emit(state.copyWith(isLoading: true));

    try {
      final String? savedRefreshToken = await secureStorage.read(key: _SPOTIFY_REFRESH_TOKEN_KEY);
      String? accessToken;

      if (StringUtils.isNotEmpty(savedRefreshToken)) {
        final TokenResponse tokenResponse = await _refreshSpotifyToken(savedRefreshToken!);
        accessToken = tokenResponse.accessToken;
      }

      if (StringUtils.isEmpty(accessToken)) {
        final AuthorizationTokenResponse? result = await _loginToSpotify();
        accessToken = result?.accessToken;
        if (StringUtils.isNotEmpty(result?.refreshToken)) {
          await secureStorage.write(key: _SPOTIFY_REFRESH_TOKEN_KEY, value: result?.refreshToken);
        }
      }

      if (StringUtils.isEmpty(accessToken)) {
        emit(state.copyWith(isLoading: false));
        return;
      }

      emit(state.copyWith(
        isLoading: false,
        isLoggedIn: true,
        userDetails: await _spotifyLoginApiProvider.loginToSpotify(accessToken!),
        accessToken: accessToken,
      ));
      loadPlaylists();
    } on Exception {
      emit(state.copyWith(isLoading: false));
    }
  }

  Future<AuthorizationTokenResponse?> _loginToSpotify() {
    return _appAuth.authorizeAndExchangeCode(
      AuthorizationTokenRequest(
        _SPOTIFY_CLIENT_ID,
        'djsona://spotify-auth-callback',
        serviceConfiguration: _SPOTIFY_CONFIG,
        scopes: [
          'user-read-private',
          'user-read-email',
          'playlist-read-private',
          'user-modify-playback-state',
        ],
      ),
    );
  }

  Future<TokenResponse> _refreshSpotifyToken(String savedRefreshToken) async {
    return _appAuth.token(TokenRequest(
      _SPOTIFY_CLIENT_ID,
      'djsona://spotify-auth-callback',
      refreshToken: savedRefreshToken,
      serviceConfiguration: _SPOTIFY_CONFIG, // same as above
    ));
  }

  void logout() {
    const FlutterSecureStorage secureStorage = FlutterSecureStorage();
    secureStorage.delete(key: _SPOTIFY_REFRESH_TOKEN_KEY);
    emit(state.copyWith(isLoggedIn: false, userDetails: null, accessToken: null));
  }

  Future<Page<SpotifyPlaylist>> _getUserPlaylistPage({offset = 0}) async {
    final Page<SpotifyPlaylist> playlistsPage = await _spotifyLoginApiProvider.getUserPlaylists(
      state.accessToken!,
      offset: offset,
    );
    return playlistsPage;
  }

  bool _fetchingPlaylists = false;

  /// Loads every page of the user's playlists into state.
  /// Safe to call again as a refresh: the old list stays visible until the new one arrives.
  Future<void> loadPlaylists() async {
    if (_fetchingPlaylists) return;
    _fetchingPlaylists = true;

    if (state.playlists.isEmpty) {
      emit(state.copyWith(playlistsStatus: PlaylistsStatus.loading));
    }

    try {
      // Keyed by id so a playlist added mid-fetch (which shifts offsets)
      // can't show up twice.
      final all = <String, SpotifyPlaylist>{
        "-1": SpotifyPlaylist(
          id: "-1",
          name: "Liked Songs",
          description: "Your liked songs",
          isPublic: null,
          collaborative: false,
          snapshotId: null,
          uri: "spotify:collection:songs",
          href: "https://api.spotify.com/v1/me/tracks",
          externalUrls: SpotifyExternalUrls(spotify: "https://open.spotify.com/collection/tracks"),
          images: [],
          owner: null,
          totalTracks: 0,
        )
      };
      var offset = 0;

      while (true) {
        final result = await _getUserPlaylistPage(offset: offset);
        for (final p in result.items) {
          all[p.id] = p;
        }
        if (!result.hasNext || result.items.isEmpty) break;
        offset = result.nextOffset;
      }

      if (isClosed) return;
      emit(state.copyWith(
        playlists: all.values.toList()..sort((a, b) => b.totalTracks.compareTo(a.totalTracks)),
        playlistsStatus: PlaylistsStatus.loaded,
      ));
    } catch (_) {
      if (isClosed) return;
      // On a failed refresh, keep showing the old list rather than an error screen.
      if (state.playlists.isEmpty) {
        emit(state.copyWith(playlistsStatus: PlaylistsStatus.failure));
      }
    } finally {
      _fetchingPlaylists = false;
    }
  }

  void onPlaylistSearchChanged(String? value) {
    emit(state.copyWith(filters: state.filters.copyWith(searchQuery: value)));
  }

  void onFiltersChanged({required SpotifyPlaylistFilters filters}) {
    emit(state.copyWith(filters: filters));
  }
}
