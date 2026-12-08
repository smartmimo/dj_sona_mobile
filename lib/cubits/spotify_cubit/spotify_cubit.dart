import 'dart:convert';
import 'dart:math';

import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_playlist_filters.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_state.dart';
import 'package:djsona_mobile/services/search_api_provider.dart';
import 'package:djsona_mobile/services/spotify_api_provider.dart';
import 'package:djsona_mobile/services/spotify_webview_api_provider.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/page.dart';
import 'package:djsona_mobile/types/spotify_track.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SpotifyCubit extends Cubit<SpotifyState> {
  SpotifyCubit(this._spotifyWebviewApiProvider, this._searchApiProvider) : super(SpotifyState());

  final SearchApiProvider _searchApiProvider;

  static const String _SPOTIFY_HEADERS_KEY = 'spotify_headers';
  static const String _SPOTIFY_REQUEST_URL_KEY = 'spotify_request_url';

  @Deprecated("spotify api no longer used, we force our way in now")
  static const AuthorizationServiceConfiguration _SPOTIFY_CONFIG = AuthorizationServiceConfiguration(
    authorizationEndpoint: 'https://accounts.spotify.com/authorize',
    tokenEndpoint: 'https://accounts.spotify.com/api/token',
  );

  @Deprecated("spotify api no longer used, we force our way in now")
  final FlutterAppAuth _appAuth = const FlutterAppAuth();

  @Deprecated("spotify api no longer used, we force our way in now")
  late final SpotifyApiProvider _spotifyLoginApiProvider;

  final SpotifyWebviewApiProvider _spotifyWebviewApiProvider;

  @Deprecated("spotify api no longer used, we force our way in now")
  static const String _SPOTIFY_REFRESH_TOKEN_KEY = 'spotify_refresh_token';

  @Deprecated("spotify api no longer used, we force our way in now")
  static const String _SPOTIFY_CLIENT_ID = 'c385c98cfff24e4988e4ef79a1481e3d';

  @Deprecated("spotify api no longer used, we force our way in now")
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
      // loadPlaylists();
    } on Exception {
      emit(state.copyWith(isLoading: false));
    }
  }

  Future<void> saveWebViewAuth({required Map<String, dynamic> headers, required String requestPath}) {
    const FlutterSecureStorage secureStorage = FlutterSecureStorage();

    return Future.wait([
      secureStorage.write(key: _SPOTIFY_HEADERS_KEY, value: jsonEncode(headers)),
      secureStorage.write(key: _SPOTIFY_REQUEST_URL_KEY, value: requestPath),
    ]);
  }

  Future<void> onLoginSuccess() async {
    const FlutterSecureStorage secureStorage = FlutterSecureStorage();
    final String? headers = await secureStorage.read(key: _SPOTIFY_HEADERS_KEY);
    final String? requestPath = await secureStorage.read(key: _SPOTIFY_REQUEST_URL_KEY);

    if (StringUtils.isEmpty(headers) || StringUtils.isEmpty(requestPath)) {
      emit(state.copyWith(isLoading: false));
      return;
    }
    _spotifyWebviewApiProvider.refreshHeadersAndPath(headers: jsonDecode(headers!), requestPath: requestPath!);
    emit(state.copyWith(isLoading: true));
    try {
      emit(state.copyWith(
        isLoading: false,
        isLoggedIn: true,
        userDetails: await _spotifyWebviewApiProvider.getCurrentUser(),
      ));
      loadPlaylists();
    } on Exception {
      emit(state.copyWith(isLoading: false));
    }
  }

  Future<void> loadPlaylists() async {
    emit(state.copyWith(entities: await _spotifyWebviewApiProvider.getData(), playlistsStatus: PlaylistsStatus.loaded));
  }

  @Deprecated("spotify api no longer used, we force our way in now")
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
          'user-library-read',
        ],
      ),
    );
  }

  @Deprecated("spotify api no longer used, we force our way in now")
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

  @Deprecated("spotify api no longer used, we force our way in now")
  Future<Page<SpotifyPlaylist>> _getUserPlaylistPage({offset = 0}) async {
    final Page<SpotifyPlaylist> playlistsPage = await _spotifyLoginApiProvider.getUserPlaylists(
      state.accessToken!,
      offset: offset,
    );
    return playlistsPage;
  }

  bool _fetchingPlaylists = false;

  /// Loads every page of the user's entities into state.
  /// Safe to call again as a refresh: the old list stays visible until the new one arrives.
  @Deprecated("spotify api no longer used, we force our way in now")
  Future<void> loadPlaylists_() async {
    if (_fetchingPlaylists) return;
    _fetchingPlaylists = true;

    if (state.entities.isEmpty) {
      emit(state.copyWith(playlistsStatus: PlaylistsStatus.loading));
    }

    try {
      // Keyed by id so a playlist added mid-fetch (which shifts offsets)
      // can't show up twice.
      final all = <String, SpotifyPlaylist>{
        "-1": SpotifyPlaylist(
          id: "-1",
          entryIndex: 0,
          name: AppConstants.likedSongsPlaylistName,
          images: [],
          owner: null,
          addedAt: DateTime(1970),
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
        entities: all.values.toList()..sort((a, b) => b.totalTracks.compareTo(a.totalTracks)),
        playlistsStatus: PlaylistsStatus.loaded,
      ));
    } catch (_) {
      if (isClosed) return;
      // On a failed refresh, keep showing the old list rather than an error screen.
      if (state.entities.isEmpty) {
        emit(state.copyWith(playlistsStatus: PlaylistsStatus.failure));
      }
    } finally {
      _fetchingPlaylists = false;
    }
  }

  void onPlaylistSearchChanged(String? value) {
    emit(state.copyWith(playlistFilters: state.playlistFilters.copyWith(searchQuery: value)));
  }

  void onFiltersChanged({required SpotifyPlaylistFilters filters}) {
    emit(state.copyWith(playlistFilters: filters));
  }

  @Deprecated("spotify api no longer used, we force our way in now")
  Future<void> fetchAllPlaylistTracks(String playlistId) async {
    // Already loaded or loading this playlist, e.g. the page was rebuilt.
    if (state.playlistTracksFor == playlistId && (state.playlistTracksStatus == PlaylistTracksStatus.loading)) {
      return;
    }

    if (state.playlistTracksFor != playlistId) {
      emit(state.copyWith(
        playlistTracksFor: playlistId,
        playlistTracks: const [],
        playlistTracksStatus: PlaylistTracksStatus.loading,
      ));
    }

    try {
      final token = state.accessToken!;

      // 1. First page: gives us the real total.
      final first = await _spotifyLoginApiProvider.getPlaylistTracks(
        token,
        playlistId,
        offset: 0,
      );

      final all = <SpotifyTrack>[...first.items];

      // Show something right away.
      if (isClosed || state.playlistTracksFor != playlistId) return;
      emit(state.copyWith(
        playlistTracks: all,
        playlistTracksStatus: PlaylistTracksStatus.partially_loaded,
      ));

      // 2. Remaining offsets, computed from the fresh total.
      final int limitPerPage = playlistId == "-1" ? SpotifyApiProvider.TRACK_LIMIT_LIKED_SONGS_PER_PAGE : SpotifyApiProvider.TRACK_LIMIT_PER_PAGE;

      final offsets = [
        for (var o = limitPerPage; o < first.total; o += limitPerPage) o,
      ];

      // 3. Fetch in bounded batches; Future.wait keeps results in order.
      const concurrency = 15;
      for (var i = 0; i < offsets.length; i += concurrency) {
        final batch = offsets.skip(i).take(concurrency);
        final pages = await Future.wait(
          batch.map((o) => _spotifyLoginApiProvider.getPlaylistTracks(token, playlistId, offset: o)),
        );

        for (final p in pages) {
          all.addAll(p.items);
        }

        if (isClosed || state.playlistTracksFor != playlistId) return;
        emit(state.copyWith(
          playlistTracks: all,
        ));
      }
      emit(state.copyWith(playlistTracksStatus: PlaylistTracksStatus.loaded));
    } catch (_) {
      if (isClosed || state.playlistTracksFor != playlistId) return;
      // Keep whatever already loaded; only show failure if nothing did.
      if (state.playlistTracks.isEmpty) {
        emit(state.copyWith(playlistTracksStatus: PlaylistTracksStatus.failure));
      }
    }
  }

  void onTrackSearchChanged(String? value) {
    emit(state.copyWith(trackSearchQuery: value));
  }

  List<SpotifyTrack> getFilteredTracks() {
    if (StringUtils.isEmpty(state.trackSearchQuery)) return state.playlistTracks;
    return state.playlistTracks
        .where((track) =>
            (track.name.toLowerCase().contains(state.trackSearchQuery!.toLowerCase())) ||
            (track.artistNames.toLowerCase().contains(state.trackSearchQuery!.toLowerCase())))
        .toList();
  }

  void unselectAll() {
    emit(state.copyWith(selectedTracks: const []));
  }

  void selectAll() {
    emit(state.copyWith(selectedTracks: state.playlistTracks));
  }

  void toggleTrackSelection(SpotifyTrack track) {
    if (!isSelected(track)) {
      emit(state.copyWith(selectedTracks: List.from(state.selectedTracks)..add(track)));
    } else {
      emit(state.copyWith(selectedTracks: List.from(state.selectedTracks)..remove(track)));
    }
  }

  bool isSelected(SpotifyTrack track) {
    return state.selectedTracks.where((el) => el.id == track.id).isNotEmpty;
  }

  void selectItems(List<SpotifyTrack> tracks) {
    emit(state.copyWith(selectedTracks: List.from([...state.selectedTracks, ...tracks])));
  }

  unselectItems(List<SpotifyTrack> tracks) {
    emit(state.copyWith(selectedTracks: List.from(state.selectedTracks.whereNotIn(tracks))));
  }

  Future<SongItem?> spotifyTrackToSongItem(SpotifyTrack playlistTrack) async {
    try {
      final SpotifyTrack track = playlistTrack;
      final String query = "${track.name} - ${track.artistNames}${StringUtils.isNotEmpty(track.album?.name) ? " ${track.album?.name}" : ""}";
      final List<SongItem> results = await _searchApiProvider.searchByText(query);

      return results.firstOrNull?.copyWith(spotifyId: () => track.id);
    } catch (_) {
      return null;
    }
  }

  Future<List<SongItem>> importSpotifyPlaylist(
    List<SpotifyTrack> trackList, {
    int concurrency = 8,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final total = trackList.length;
    final results = List<SongItem?>.filled(total, null);
    var next = 0;
    var done = 0;

    // One search per distinct track id, even for duplicates in the playlist.
    // Storing the Future (not the result) also lets a duplicate that arrives
    // while the first search is still running share that same request.
    final cache = <String, Future<SongItem?>>{};

    Future<SongItem?> resolve(SpotifyTrack item) {
      final id = item.id;
      if (id == null) return spotifyTrackToSongItem(item); // local files: no cache key
      return cache.putIfAbsent(id, () => spotifyTrackToSongItem(item));
    }

    Future<void> worker() async {
      while (true) {
        if ((isCancelled?.call() ?? false) || isClosed) return;

        final i = next++;
        if (i >= total) return;

        results[i] = await resolve(trackList[i]);

        if (isCancelled?.call() ?? false) return;
        onProgress?.call(++done, total);
      }
    }

    await Future.wait(List.generate(min(concurrency, total), (_) => worker()));

    return results.nonNulls.toList();
  }
}

extension WhereNotInExt<T> on Iterable<T> {
  Iterable<T> whereNotIn(Iterable<T> reject) {
    final rejectSet = reject.toSet();
    return where((el) => !rejectSet.contains(el));
  }
}
