import 'package:djsona_mobile/cubits/spotify_cubit/spotify_playlist_filters.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_state.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure unit tests for SpotifyState semantics, including the copyWith null
// limitation that motivated the direct-construction logout fix.
void main() {
  group('SpotifyState defaults', () {
    test('fresh state is logged out with empty collections', () {
      final SpotifyState state = SpotifyState();

      expect(state.isLoading, isFalse);
      expect(state.isLoggedIn, isFalse);
      expect(state.userDetails, isNull);
      expect(state.accessToken, isNull);
      expect(state.entities, isEmpty);
      expect(state.playlistsStatus, PlaylistsStatus.loading);
      expect(state.playlistTracks, isEmpty);
      expect(state.playlistTracksStatus, PlaylistTracksStatus.loading);
      expect(state.selectedTracks, isEmpty);
    });
  });

  group('SpotifyState.copyWith', () {
    test('omitted arguments keep the current values', () {
      final SpotifyState state = SpotifyState(
        isLoggedIn: true,
        userDetails: SpotifyUserDetails(id: 'u1', displayName: 'Me'),
        accessToken: 'token',
      );

      final SpotifyState copied = state.copyWith(isLoggedIn: false);

      expect(copied.isLoggedIn, isFalse);
      expect(copied.userDetails?.id, 'u1');
      expect(copied.accessToken, 'token');
    });

    test('null arguments cannot clear nullable fields (known copyWith limitation)', () {
      final SpotifyState state = SpotifyState(isLoggedIn: true, accessToken: 'token');

      // Passing null explicitly falls back to the current value, so the token
      // survives - this is why logout() builds the state directly.
      final SpotifyState copied = state.copyWith(accessToken: null);

      expect(copied.accessToken, 'token');
    });
  });

  group('logout state construction', () {
    test('clears session fields while preserving playlist data', () {
      final SpotifyPlaylist playlist = SpotifyPlaylist(
        id: 'p1',
        entryIndex: 0,
        name: 'My List',
        addedAt: DateTime(2024),
      );
      final SpotifyState loggedIn = SpotifyState(
        isLoggedIn: true,
        userDetails: SpotifyUserDetails(id: 'u1', displayName: 'Me'),
        accessToken: 'token',
        entities: [playlist],
        playlistsStatus: PlaylistsStatus.loaded,
        playlistFilters: const SpotifyPlaylistFilters(isMine: true),
      );

      // Mirrors SpotifyCubit.logout(): direct construction clears exactly
      // isLoggedIn/userDetails/accessToken and keeps everything else.
      final SpotifyState loggedOut = SpotifyState(
        entities: loggedIn.entities,
        playlistsStatus: loggedIn.playlistsStatus,
        playlistFilters: loggedIn.playlistFilters,
        playlistTracksFor: loggedIn.playlistTracksFor,
        playlistTracks: loggedIn.playlistTracks,
        playlistTracksStatus: loggedIn.playlistTracksStatus,
        trackSearchQuery: loggedIn.trackSearchQuery,
        selectedTracks: loggedIn.selectedTracks,
      );

      expect(loggedOut.isLoggedIn, isFalse);
      expect(loggedOut.userDetails, isNull);
      expect(loggedOut.accessToken, isNull);
      expect(loggedOut.entities, loggedIn.entities);
      expect(loggedOut.playlistsStatus, PlaylistsStatus.loaded);
      expect(loggedOut.playlistFilters.isMine, isTrue);
    });
  });
}