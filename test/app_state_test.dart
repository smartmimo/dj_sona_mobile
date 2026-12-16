import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state.dart';
import 'package:djsona_mobile/types/playlist.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure unit tests for the AppState playlist caches added during the
// optimization rounds. No plugins or async I/O are involved here.
void main() {
  Playlist makePlaylist(String name, [List<String> songIds = const []]) => Playlist(
        name: name,
        creationDate: DateTime(2024),
        songList: songIds.map((id) => SongItem(id: id, title: 'Song $id')).toList(),
      );

  group('AppState playlist caches', () {
    test('getPlaylistByName finds playlists by name', () {
      final AppState state = AppState(
        connectivityResult: ConnectivityResult.wifi,
        playlistsAndLikedSongs: [makePlaylist('Rock'), makePlaylist('Chill')],
      );

      expect(state.getPlaylistByName('Rock')?.name, 'Rock');
      expect(state.getPlaylistByName('Chill')?.name, 'Chill');
      expect(state.getPlaylistByName('Missing'), isNull);
    });

    test('playlists getter excludes the liked songs playlist', () {
      final AppState state = AppState(
        connectivityResult: ConnectivityResult.wifi,
        playlistsAndLikedSongs: [makePlaylist(AppConstants.likedSongsPlaylistName), makePlaylist('Rock')],
      );

      expect(state.playlists.map((playlist) => playlist.name), ['Rock']);
    });

    test('duplicate names resolve to the first occurrence', () {
      final AppState state = AppState(
        connectivityResult: ConnectivityResult.wifi,
        playlistsAndLikedSongs: [makePlaylist('Dup', ['a']), makePlaylist('Dup', ['b'])],
      );

      expect(state.getPlaylistByName('Dup')?.songList.single.id, 'a');
    });

    test('copyWith produces a fresh instance so the caches never go stale', () {
      final AppState original = AppState(
        connectivityResult: ConnectivityResult.wifi,
        playlistsAndLikedSongs: [makePlaylist('Rock')],
      );
      expect(original.getPlaylistByName('Rock'), isNotNull);
      expect(original.getPlaylistByName('Jazz'), isNull);

      final AppState updated = original.copyWith(
        playlistsAndLikedSongs: [makePlaylist('Rock'), makePlaylist('Jazz')],
      );

      expect(updated.getPlaylistByName('Jazz'), isNotNull);
      // The original instance must keep serving its own snapshot.
      expect(original.getPlaylistByName('Jazz'), isNull);
    });
  });

  // Pins the identity contract documented on AppState.playlistsAndLikedSongs:
  // the buildWhen/listenWhen predicates compare the list by reference, so they
  // are only accurate while every change emits a new list instance.
  group('playlistsAndLikedSongs identity contract', () {
    test('a changed element inside a rebuilt list makes the predicate fire', () {
      final Playlist rock = makePlaylist('Rock', ['a']);
      final Playlist chill = makePlaylist('Chill');
      final AppState original = AppState(
        connectivityResult: ConnectivityResult.wifi,
        playlistsAndLikedSongs: [rock, chill],
      );

      // Mirrors the addItemToPlaylist expression: one element's contents
      // change, every other element keeps its instance.
      final AppState updated = original.copyWith(
        playlistsAndLikedSongs: List<Playlist>.from(
          original.playlistsAndLikedSongs.map(
            (playlist) => playlist.name == 'Rock'
                ? playlist.copyWith(songList: [SongItem(id: 'b', title: 'Song b'), ...playlist.songList])
                : playlist,
          ),
        ),
      );

      // The exact predicate used by the views must be true after the change.
      expect(original.playlistsAndLikedSongs != updated.playlistsAndLikedSongs, isTrue);
      // The untouched element is shared, not copied.
      expect(identical(updated.getPlaylistByName('Chill'), chill), isTrue);
    });

    test('an emit that does not touch playlists shares the list instance', () {
      final AppState original = AppState(
        connectivityResult: ConnectivityResult.wifi,
        playlistsAndLikedSongs: [makePlaylist('Rock')],
      );

      final AppState updated = original.copyWith(playlistLoadingName: () => 'Rock');

      // Same instance -> predicate false -> no needless rebuild.
      expect(identical(original.playlistsAndLikedSongs, updated.playlistsAndLikedSongs), isTrue);
      expect(original.playlistsAndLikedSongs != updated.playlistsAndLikedSongs, isFalse);
    });

    test('the removeWhere pattern leaves the previous snapshot untouched', () {
      final Playlist rock = makePlaylist('Rock', ['a', 'b']);
      final AppState original = AppState(
        connectivityResult: ConnectivityResult.wifi,
        playlistsAndLikedSongs: [rock],
      );

      // Mirrors the removeItemFromPlaylist expression: the cascade runs on a
      // fresh List.from copy, never on the previous state's list.
      final AppState updated = original.copyWith(
        playlistsAndLikedSongs: List<Playlist>.from(
          original.playlistsAndLikedSongs.map(
            (playlist) => playlist.name == 'Rock'
                ? playlist.copyWith(
                    songList: List<SongItem>.from(playlist.songList)..removeWhere((song) => song.id == 'a'),
                  )
                : playlist,
          ),
        ),
      );

      expect(original.playlistsAndLikedSongs != updated.playlistsAndLikedSongs, isTrue);
      // The old snapshot still holds both songs; only the new one lost 'a'.
      expect(original.getPlaylistByName('Rock')?.songList.map((song) => song.id), ['a', 'b']);
      expect(updated.getPlaylistByName('Rock')?.songList.map((song) => song.id), ['b']);
    });
  });
}