import 'dart:ui';

import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/types/playlist.dart';
import 'package:flutter/foundation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class AppState {
  final Color primaryColor;
  final Color secondaryColor;
  final ConnectivityResult connectivityResult;

  // Identity contract: Dart compares lists by reference (List does not
  // override ==), so the buildWhen/listenWhen predicates in the views
  // (playlists_page, song_card, audio_player_widget, playlist_screen_page,
  // download_indicator) only fire when a NEW list instance is emitted.
  // Every mutation path in AppStateCubit therefore rebuilds this list
  // (List.from + map/copyWith) and never mutates it — or the Playlist /
  // SongItem elements inside it — in place. Keep those types' fields final
  // to preserve that guarantee.
  final List<Playlist> playlistsAndLikedSongs;
  final String? playlistLoadingName;
  final bool isSpotifyPage;
  AppState({
    this.primaryColor = ColorConstants.primary,
    this.secondaryColor = ColorConstants.secondary,
    this.playlistsAndLikedSongs = const [],
    this.playlistLoadingName,
    required this.connectivityResult,
    this.isSpotifyPage = false,
  });

  // Lazily built once per AppState instance: copyWith always produces a new
  // instance on change, so caching here can never serve stale data.
  late final List<Playlist> _playlistsCache = List<Playlist>.unmodifiable(
    playlistsAndLikedSongs.where((playlist) => playlist.name != AppConstants.likedSongsPlaylistName),
  );

  // First occurrence wins, matching the previous where(...).firstOrNull lookup,
  // but makes repeated lookups O(1) instead of O(n).
  late final Map<String, Playlist> _playlistsByNameCache = () {
    final Map<String, Playlist> byName = {};
    for (final Playlist playlist in playlistsAndLikedSongs) {
      byName.putIfAbsent(playlist.name, () => playlist);
    }
    return byName;
  }();

  List<Playlist> get playlists => _playlistsCache;

  Playlist? getPlaylistByName(String name) {
    return _playlistsByNameCache[name];
  }

  AppState copyWith({
    Color? primaryColor,
    Color? secondaryColor,
    List<Playlist>? playlistsAndLikedSongs,
    ValueGetter<String?>? playlistLoadingName,
    ConnectivityResult? connectivityResult,
    bool? isSpotifyPage,
  }) {
    return AppState(
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      playlistsAndLikedSongs: playlistsAndLikedSongs ?? this.playlistsAndLikedSongs,
      playlistLoadingName: playlistLoadingName != null ? playlistLoadingName() : this.playlistLoadingName,
      connectivityResult: connectivityResult ?? this.connectivityResult,
      isSpotifyPage: isSpotifyPage ?? this.isSpotifyPage,
    );
  }
}
