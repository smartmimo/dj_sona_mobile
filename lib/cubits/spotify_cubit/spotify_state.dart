import 'package:djsona_mobile/cubits/spotify_cubit/spotify_playlist_filters.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';

enum PlaylistsStatus { loading, loaded, failure }

class SpotifyState {
  SpotifyState({
    this.isLoading = false,
    this.isLoggedIn = false,
    this.userDetails,
    this.accessToken,
    this.playlists = const [],
    this.playlistsStatus = PlaylistsStatus.loading,
    this.filters = const SpotifyPlaylistFilters(),
  });

  final bool isLoading;
  final bool isLoggedIn;
  final SpotifyUserDetails? userDetails;
  final String? accessToken;
  final List<SpotifyPlaylist> playlists;
  final PlaylistsStatus playlistsStatus;
  final SpotifyPlaylistFilters filters;

  SpotifyState copyWith({
    bool? isLoading,
    bool? isLoggedIn,
    SpotifyUserDetails? userDetails,
    String? accessToken,
    List<SpotifyPlaylist>? playlists,
    PlaylistsStatus? playlistsStatus,
    SpotifyPlaylistFilters? filters,
  }) {
    return SpotifyState(
      isLoading: isLoading ?? this.isLoading,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      userDetails: userDetails ?? this.userDetails,
      accessToken: accessToken ?? this.accessToken,
      playlists: playlists ?? this.playlists,
      playlistsStatus: playlistsStatus ?? this.playlistsStatus,
      filters: filters ?? this.filters,
    );
  }
}
