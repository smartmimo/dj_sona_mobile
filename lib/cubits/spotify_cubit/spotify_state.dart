import 'package:djsona_mobile/cubits/spotify_cubit/spotify_playlist_filters.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_playlist_track.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';

enum PlaylistsStatus { loading, loaded, failure }

enum PlaylistTracksStatus { loading, partially_loaded, loaded, failure }

class SpotifyState {
  SpotifyState({
    this.isLoading = false,
    this.isLoggedIn = false,
    this.userDetails,
    this.accessToken,
    this.playlists = const [],
    this.playlistsStatus = PlaylistsStatus.loading,
    this.filters = const SpotifyPlaylistFilters(),
    this.playlistTracksFor,
    this.playlistTracks = const [],
    this.playlistTracksStatus = PlaylistTracksStatus.loading,
  });

  final bool isLoading;
  final bool isLoggedIn;
  final SpotifyUserDetails? userDetails;
  final String? accessToken;
  final List<SpotifyPlaylist> playlists;
  final PlaylistsStatus playlistsStatus;
  final SpotifyPlaylistFilters filters;

  final String? playlistTracksFor; // which playlist the tracks belong to
  final List<SpotifyPlaylistTrack> playlistTracks;
  final PlaylistTracksStatus playlistTracksStatus;

  SpotifyState copyWith({
    bool? isLoading,
    bool? isLoggedIn,
    SpotifyUserDetails? userDetails,
    String? accessToken,
    List<SpotifyPlaylist>? playlists,
    PlaylistsStatus? playlistsStatus,
    SpotifyPlaylistFilters? filters,
    String? playlistTracksFor,
    List<SpotifyPlaylistTrack>? playlistTracks,
    PlaylistTracksStatus? playlistTracksStatus,
  }) {
    return SpotifyState(
      isLoading: isLoading ?? this.isLoading,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      userDetails: userDetails ?? this.userDetails,
      accessToken: accessToken ?? this.accessToken,
      playlists: playlists ?? this.playlists,
      playlistsStatus: playlistsStatus ?? this.playlistsStatus,
      filters: filters ?? this.filters,
      playlistTracksFor: playlistTracksFor ?? this.playlistTracksFor,
      playlistTracks: playlistTracks ?? this.playlistTracks,
      playlistTracksStatus: playlistTracksStatus ?? this.playlistTracksStatus,
    );
  }
}
