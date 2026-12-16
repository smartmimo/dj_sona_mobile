import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_playlist_filters.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_state.dart';
import 'package:djsona_mobile/services/search_api_provider.dart';
import 'package:djsona_mobile/services/spotify_api_provider.dart';
import 'package:djsona_mobile/services/spotify_webview_api_provider.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/page.dart';
import 'package:djsona_mobile/types/spotify_track.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart' hide Page;

class SpotifyCubit extends Cubit<SpotifyState> {
  SpotifyCubit(this._spotifyWebviewApiProvider, this._searchApiProvider, this._appStateCubit) : super(SpotifyState());

  final SearchApiProvider _searchApiProvider;
  final AppStateCubit _appStateCubit;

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

  //Returns whether we should redirect to webview or not
  Future<bool> initLogin() async {
    const FlutterSecureStorage secureStorage = FlutterSecureStorage();
    final String? headers = await secureStorage.read(key: _SPOTIFY_HEADERS_KEY);
    final String? requestPath = await secureStorage.read(key: _SPOTIFY_REQUEST_URL_KEY);

    if (StringUtils.isEmpty(headers) || StringUtils.isEmpty(requestPath)) {
      emit(state.copyWith(isLoading: false));
      return true;
    }

    emit(state.copyWith(isLoading: true));
    try {
      final SpotifyUserDetails userDetails = await _spotifyWebviewApiProvider.getCurrentUser();
      onLoginSuccess(userDetails: userDetails);
      return false;
    } catch (_) {
      return true;
    }
  }

  Future<void> onLoginSuccess({SpotifyUserDetails? userDetails}) async {
    if (userDetails != null) {
      try {
        emit(state.copyWith(
          isLoading: false,
          isLoggedIn: true,
          playlistsStatus: PlaylistsStatus.loading,
          userDetails: userDetails,
        ));
        await loadPlaylists();
      } catch (err, stacktrace) {
        _appStateCubit.handleNetworkError(
          err is DioException ? err : DioException(requestOptions: RequestOptions(), message: err.toString(), stackTrace: stacktrace),
        );
        emit(state.copyWith(isLoading: false, playlistsStatus: PlaylistsStatus.failure));
      }
      return;
    }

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
      final SpotifyUserDetails userDetails = await _spotifyWebviewApiProvider.getCurrentUser();
      emit(state.copyWith(
        isLoading: false,
        isLoggedIn: true,
        playlistsStatus: PlaylistsStatus.loading,
        userDetails: userDetails,
      ));
      await loadPlaylists();
    } catch (err, stacktrace) {
      _appStateCubit.handleNetworkError(
        err is DioException ? err : DioException(requestOptions: RequestOptions(), message: err.toString(), stackTrace: stacktrace),
      );
      emit(state.copyWith(isLoading: false, playlistsStatus: PlaylistsStatus.failure));
    }
  }

  Future<void> loadPlaylists() async {
    // throw "zaba";
    final List<SpotifyEntry> fetchedEntities = await _spotifyWebviewApiProvider.getData();
    // The cubit may have been closed while the fetch was in flight.
    if (isClosed) return;
    emit(state.copyWith(entities: [
      SpotifyPlaylist(
        id: AppConstants.likedSongsPlaylistId,
        entryIndex: 0,
        name: AppConstants.likedSongsPlaylistName,
        images: [],
        owner: state.userDetails,
        addedAt: DateTime(1970),
      ),
      ...fetchedEntities,
    ], playlistsStatus: PlaylistsStatus.loaded));
  }

  Future<void> getPlaylistTracks(String uri) async {
    if (state.playlistTracksFor == uri && (state.playlistTracksStatus == PlaylistTracksStatus.loading)) {
      return;
    }
    try {
      if (state.playlistTracksFor != uri) {
        emit(state.copyWith(
          playlistTracksFor: uri,
          playlistTracks: const [],
          playlistTracksStatus: PlaylistTracksStatus.loading,
          selectedTracks: const [],
        ));
      }
      final List<SpotifyTrack> tracks = await _spotifyWebviewApiProvider.getPlaylistTracks(uri);
      // The cubit may have been closed while the fetch was in flight.
      if (isClosed) return;
      emit(state.copyWith(playlistTracks: tracks, playlistTracksStatus: PlaylistTracksStatus.loaded));
    } on Exception {
      if (isClosed) return;
      emit(state.copyWith(playlistTracks: const [], playlistTracksStatus: PlaylistTracksStatus.failure));
    }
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
    secureStorage.delete(key: _SPOTIFY_HEADERS_KEY);
    secureStorage.delete(key: _SPOTIFY_REQUEST_URL_KEY);
    // copyWith ignores null arguments (each falls back to the current value),
    // so the previous emit left userDetails/accessToken populated after
    // logout. Build the state directly to clear exactly those fields while
    // keeping the rest of the session data intact.
    emit(SpotifyState(
      entities: state.entities,
      playlistsStatus: state.playlistsStatus,
      playlistFilters: state.playlistFilters,
      playlistTracksFor: state.playlistTracksFor,
      playlistTracks: state.playlistTracks,
      playlistTracksStatus: state.playlistTracksStatus,
      trackSearchQuery: state.trackSearchQuery,
      selectedTracks: state.selectedTracks,
    ));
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
          id: "spotify:collection:tracks",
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
    // Lowercase the query once instead of once per track per field.
    final String query = state.trackSearchQuery!.toLowerCase();
    return state.playlistTracks
        .where((track) =>
            (track.name.toLowerCase().contains(query)) ||
            (track.artistNames.toLowerCase().contains(query)))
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
    // any() short-circuits on the first match instead of scanning the whole list.
    return state.selectedTracks.any((el) => el.id == track.id);
  }

  void selectItems(List<SpotifyTrack> tracks) {
    emit(state.copyWith(selectedTracks: List.from([...state.selectedTracks, ...tracks])));
  }

  unselectItems(List<SpotifyTrack> tracks) {
    emit(state.copyWith(selectedTracks: List.from(state.selectedTracks.whereNotIn(tracks))));
  }

  /// Server-requested wait on 429, otherwise null.
  Duration? _retryAfterOf(Object e) {
    if (e is DioException && e.response?.statusCode == 429) {
      final seconds = int.tryParse(e.response?.headers.value('retry-after') ?? '');
      return Duration(seconds: (seconds ?? 2).clamp(1, 30));
    }
    return null;
  }

  Future<List<SongItem>> importSpotifyPlaylist(
    List<SpotifyTrack> trackList, {
    int concurrency = 1000,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final total = trackList.length;
    final results = List<SongItem?>.filled(total, null);
    final errored = List<bool>.filled(total, false);
    var done = 0;

    bool stopped() => (isCancelled?.call() ?? false) || isClosed;

    // Shared backoff: any worker that hits trouble pauses all of them.
    var pausedUntil = DateTime.fromMillisecondsSinceEpoch(0);

    void pauseFor(Duration d) {
      final until = DateTime.now().add(d);
      if (until.isAfter(pausedUntil)) pausedUntil = until;
    }

    Future<void> gate() async {
      while (true) {
        final wait = pausedUntil.difference(DateTime.now());
        if (wait <= Duration.zero) return;
        await Future.delayed(wait);
      }
    }

    Future<List<SongItem>> searchWithRetry(String query, {int maxAttempts = 4}) async {
      for (var attempt = 1;; attempt++) {
        await gate();
        try {
          // final res = (await yt.search.search(query)).first;
          // return [
          //   SongItem(
          //     id: res.url,
          //     title: res.title,
          //     durationString: res.duration.toString(),
          //     publishedTimeString: res.publishDate?.toIso8601String(),
          //     viewsString: "${res.engagement.viewCount} views",
          //     thumbnailUrl: res.thumbnails.highResUrl,
          //   )
          // ];
          return await _searchApiProvider.searchByText(query, skipInterceptor: true);
        } catch (e) {
          debugPrint('Spotify import lookup failed (attempt $attempt - query $query): $e');
          if (attempt >= maxAttempts) rethrow;
          pauseFor(
            _retryAfterOf(e) ?? Duration(milliseconds: 500 * (1 << (attempt - 1)) + Random().nextInt(250)),
          );
        }
      }
    }

    Future<_Lookup> lookup(SpotifyTrack track) async {
      final artists = track.artistNames;
      final shortQuery = "${track.name} - $artists";
      final album = track.album?.name;
      final hasAlbum = StringUtils.isNotEmpty(album);

      try {
        var found = await searchWithRetry(hasAlbum ? "$shortQuery $album" : shortQuery);
        if (found.isEmpty && hasAlbum) {
          found = await searchWithRetry(shortQuery); // album text can hurt matching
        }
        final first = found.firstOrNull;
        return first == null ? const _Lookup.noMatch() : _Lookup.found(first.copyWith(spotifyId: () => track.id));
      } catch (_) {
        return const _Lookup.error();
      }
    }

    // One search per distinct track id. Errors are evicted so a duplicate
    // (or the second pass) can try again instead of reusing a failure.
    final cache = <String, Future<_Lookup>>{};

    Future<_Lookup> resolve(SpotifyTrack track) {
      final id = track.id;
      if (id == null) return lookup(track); // local files: no cache key
      return cache.putIfAbsent(id, () => lookup(track)).then((l) {
        if (l.errored) cache.remove(id);
        return l;
      });
    }

    Future<void> runPass(List<int> indices, int workers, {required bool countErrors}) async {
      var cursor = 0;

      Future<void> worker() async {
        while (true) {
          if (stopped()) return;
          final n = cursor++;
          if (n >= indices.length) return;
          final i = indices[n];

          final result = await resolve(trackList[i]);
          if (stopped()) return;

          results[i] = result.item;
          errored[i] = result.errored;
          // First pass: leave errored tracks uncounted, the second pass finishes them.
          if (!result.errored || countErrors) onProgress?.call(++done, total);
        }
      }

      await Future.wait(List.generate(min(workers, indices.length), (_) => worker()));
    }

    // Pass 1: everything, at the requested concurrency.
    await runPass(List.generate(total, (i) => i), concurrency, countErrors: false);

    // Pass 2: only tracks that errored, slowly, after the server had time to recover.
    final retryIndices = [
      for (var i = 0; i < total; i++)
        if (errored[i]) i
    ];
    if (retryIndices.isNotEmpty && !stopped()) {
      pauseFor(const Duration(seconds: 2));
      await runPass(retryIndices, 2, countErrors: true);
    }

    return results.nonNulls.toList();
  }
}

class _Lookup {
  const _Lookup.found(this.item) : errored = false;
  const _Lookup.noMatch()
      : item = null,
        errored = false;
  const _Lookup.error()
      : item = null,
        errored = true;

  final SongItem? item;
  final bool errored;
}

extension WhereNotInExt<T> on Iterable<T> {
  Iterable<T> whereNotIn(Iterable<T> reject) {
    final rejectSet = reject.toSet();
    return where((el) => !rejectSet.contains(el));
  }
}
