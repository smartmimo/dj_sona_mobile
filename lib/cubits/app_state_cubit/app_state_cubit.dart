import 'dart:async';

import 'package:bloc_presentation/bloc_presentation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/error_types/playlist_exists_error.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/error_types/request_error_object.dart';
import 'package:djsona_mobile/services/audio_player_service.dart';
import 'package:djsona_mobile/types/playlist.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_track.dart';
import 'package:djsona_mobile/utils/local_storage_manager.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dio/dio.dart';

class AppStateCubit extends Cubit<AppState> with BlocPresentationMixin<AppState, AppStateEvent> {
  final LocalStorageManager _localStorageManager;
  static const String spotifyPlaylistNamePrefix = "Spotify • ";

  // Kept so the connectivity listener can be cancelled when the cubit closes.
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  AppStateCubit(
    this._localStorageManager,
    ConnectivityResult connectivity,
  ) : super(AppState(connectivityResult: connectivity)) {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((event) {
      updateConnectivityResult(event.firstWhere((element) => element != ConnectivityResult.none, orElse: () => ConnectivityResult.none));
    });
  }

  @override
  Future<void> close() {
    _connectivitySubscription?.cancel();
    return super.close();
  }

  // Signature kept synchronous for existing callers (service locator,
  // DownloadIndicator, AppInfoPage): the playlist disk read now runs as async
  // I/O and emits as soon as it completes.
  void init() {
    _loadPlaylists();
  }

  Future<void> _loadPlaylists() async {
    final List<Playlist> playlistsAndLikedSongs = await _localStorageManager.listPlaylists();
    // The cubit may have been closed while the folders were being read.
    if (isClosed) return;
    emit(state.copyWith(playlistsAndLikedSongs: playlistsAndLikedSongs, playlistLoadingName: () => null));
  }

  void handleNetworkError(DioException error) {
    emitPresentation(AppStateGlobalErrorEvent(
      error: RequestErrorObject(
        message: error.message,
        urlAndMethod: "[${error.requestOptions.method.toUpperCase()}] ${error.requestOptions.uri}",
        params: error.requestOptions.data,
        response: error.response?.data,
        type: error.type,
        stackTrace: error.stackTrace,
      ),
    ));
  }

  void updateColors({required Color primary, required Color secondary}) {
    emit(state.copyWith(primaryColor: primary, secondaryColor: secondary));
  }

  startPlaylist({required String playlistName, int? startAt, required AudioPlayerService audioService}) async {
    final Playlist? playlist = state.getPlaylistByName(playlistName);
    if (playlist == null || StringUtils.isNotEmpty(state.playlistLoadingName)) return;

    emit(state.copyWith(playlistLoadingName: () => playlistName));
    try {
      await audioService.playPlaylist(
        playlistItems: playlist.songList,
        playlistName: playlistName,
        startAt: startAt,
      );
    } finally {
      // The cubit may have been closed while playback was starting.
      if (!isClosed) emit(state.copyWith(playlistLoadingName: () => null));
    }
  }

  void startSpotifyPlaylist({
    required SpotifyPlaylist playlist,
    required List<SpotifyTrack> tracks,
    int? startAt,
    required AudioPlayerService audioService,
  }) async {
    if (StringUtils.isNotEmpty(state.playlistLoadingName)) return;
    emit(state.copyWith(playlistLoadingName: () => spotifyPlaylistNamePrefix + playlist.name));
    try {
      await audioService.playSpotifyPlaylist(
        tracks: tracks,
        playlistName: spotifyPlaylistNamePrefix + playlist.name,
        startAt: startAt,
      );
    } finally {
      // The cubit may have been closed while playback was starting.
      if (!isClosed) emit(state.copyWith(playlistLoadingName: () => null));
    }
  }

  Future<void> addItemToPlaylist({required String playlistName, required SongItem item}) async {
    // Persisted first so the emitted state always matches what is on disk.
    // A persistence failure must not skip the emit: the original code wrote
    // fire-and-forget and always emitted optimistically, and skipping the
    // emit froze the like/unlike heart. On failure the state stays
    // optimistic and resyncs from disk on the next init().
    try {
      await _localStorageManager.addToPlaylist(playlistName: playlistName, item: item);
    } catch (_) {
      // Intentionally swallowed: the emit below keeps the UI responsive.
    }
    if (isClosed) return;
    emit(state.copyWith(
      playlistsAndLikedSongs: List<Playlist>.from(
        // Mirrors addItemsToPlaylist: when the playlist is not in state yet
        // (e.g. the very first liked song), the old map matched nothing and
        // the emitted state never changed, so the heart never filled.
        state.playlistsAndLikedSongs.any((playlist) => playlist.name == playlistName)
            ? state.playlistsAndLikedSongs.map((playlist) {
                if (playlist.name == playlistName) {
                  return playlist.copyWith(songList: List<SongItem>.from([item, ...playlist.songList]));
                } else {
                  return playlist;
                }
              })
            : [Playlist(name: playlistName, creationDate: DateTime.now(), songList: [item]), ...state.playlistsAndLikedSongs],
      ),
    ));
  }

  Future<void> addItemsToPlaylist({required String playlistName, required List<SongItem> items}) async {
    // Persisted first so the emitted state always matches what is on disk.
    // Same optimism contract as addItemToPlaylist: a persistence failure
    // must not skip the emit and freeze the UI.
    try {
      await _localStorageManager.addBulkToPlaylist(playlistName: playlistName, items: items);
    } catch (_) {
      // Intentionally swallowed: the emit below keeps the UI responsive.
    }
    if (isClosed) return;
    emit(state.copyWith(
      playlistsAndLikedSongs: List<Playlist>.from(
        state.playlistsAndLikedSongs.where((playlist) => playlist.name == playlistName).isNotEmpty
            ? state.playlistsAndLikedSongs.map((playlist) {
                if (playlist.name == playlistName) {
                  return playlist.copyWith(songList: List<SongItem>.from([...items, ...playlist.songList]));
                } else {
                  return playlist;
                }
              })
            : [Playlist(name: playlistName, creationDate: DateTime.now(), songList: items), ...state.playlistsAndLikedSongs],
      ),
    ));
  }

  Future<void> removeItemFromPlaylist({required String playlistName, required SongItem item}) async {
    // Persisted first so the emitted state always matches what is on disk.
    // Same optimism contract as addItemToPlaylist: a failing persistence
    // (e.g. a song file already missing) must not skip the emit and freeze
    // the like/unlike heart.
    try {
      await _localStorageManager.removeFromPlaylist(playlistName: playlistName, item: item);
    } catch (_) {
      // Intentionally swallowed: the emit below keeps the UI responsive.
    }
    if (isClosed) return;
    emit(state.copyWith(
      playlistsAndLikedSongs: List<Playlist>.from(
        state.playlistsAndLikedSongs.map((playlist) {
          if (playlist.name == playlistName) {
            return playlist.copyWith(
              songList: List<SongItem>.from(playlist.songList)..removeWhere((song) => song.id == item.id),
            );
          } else {
            return playlist;
          }
        }),
      ),
    ));
  }

  List<SongItem> getPlaylistSongs({required String playlistName}) {
    return state.getPlaylistByName(playlistName)?.songList ?? [];
  }

  Future<void> toggleSongLike(SongItem item) async {
    if (isSongLiked(item)) {
      await removeItemFromPlaylist(playlistName: AppConstants.likedSongsPlaylistName, item: item);
    } else {
      await addItemToPlaylist(playlistName: AppConstants.likedSongsPlaylistName, item: item);
    }
  }

  List<SongItem> getLikedSongs() {
    return getPlaylistSongs(playlistName: AppConstants.likedSongsPlaylistName);
  }

  bool isSongLiked(SongItem item) {
    return isSongInPlaylist(playlistName: AppConstants.likedSongsPlaylistName, item: item);
  }

  bool isSongIdLiked(String songId) {
    // any() short-circuits on the first match instead of scanning the whole list.
    return state
            .getPlaylistByName(AppConstants.likedSongsPlaylistName)
            ?.songList
            .any((song) => song.id == songId) ??
        false;
  }

  Playlist newPlaylist(String playlistName, {List<SongItem> songList = const []}) {
    if (state.getPlaylistByName(playlistName) != null) throw PlaylistExistsError();

    _localStorageManager.newPlaylist(playlistName);

    final Playlist addedPlaylist = Playlist(
      name: playlistName,
      creationDate: DateTime.now(),
      songList: songList,
    );

    emit(
      state.copyWith(
        playlistsAndLikedSongs: List<Playlist>.from(
          [
            addedPlaylist,
            ...state.playlistsAndLikedSongs,
          ],
        ),
      ),
    );
    return addedPlaylist;
  }

  Future<void> deletePlaylist(String playlistName) async {
    // Same optimism contract as the item mutators above: a failing delete
    // must not skip the emit, or the card would never disappear from the UI.
    try {
      await _localStorageManager.deletePlaylist(playlistName);
    } catch (_) {
      // Intentionally swallowed: the emit below keeps the UI responsive.
    }
    if (isClosed) return;
    emit(state.copyWith(
      playlistsAndLikedSongs: List<Playlist>.from(
        // Filter into a new list instead of removeWhere: mutating the previous
        // state's list in place would corrupt the state being replaced.
        state.playlistsAndLikedSongs.where((playlist) => playlist.name != playlistName),
      ),
    ));
  }

  bool isSongInPlaylist({required String playlistName, required SongItem item}) {
    // any() short-circuits on the first match instead of scanning the whole list.
    return state
            .getPlaylistByName(
              playlistName,
            )
            ?.songList
            .any((song) => song.id == item.id) ??
        false;
  }

  bool isSongIdPlayable(String songId) {
    return state.connectivityResult != ConnectivityResult.none || _localStorageManager.isSongDownloaded(songId);
  }

  bool isSongIdDownloaded(String songId) {
    return _localStorageManager.isSongDownloaded(songId);
  }

  void updateConnectivityResult(ConnectivityResult value) {
    emit(state.copyWith(connectivityResult: value));
  }

  bool isPlaylistDownloaded(Playlist playlist) {
    // every() stops at the first undownloaded song, avoiding extra file checks.
    return playlist.songList.every((song) => isSongIdDownloaded(song.id));
  }

  dynamic onPlaybackError(error) {
    emitPresentation(AppStatePlaybackErrorEvent(errorMessage: error.toString()));
  }

  void setIsSpotifyPage(bool value) {
    emit(state.copyWith(isSpotifyPage: value));
  }
}

class AppStateEvent {}

class AppStatePlaybackErrorEvent extends AppStateEvent {
  final String errorMessage;

  AppStatePlaybackErrorEvent({required this.errorMessage});
}

class AppStateGlobalErrorEvent extends AppStateEvent {
  final RequestErrorObject error;

  AppStateGlobalErrorEvent({required this.error});
}
