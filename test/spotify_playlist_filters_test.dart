import 'package:djsona_mobile/cubits/spotify_cubit/spotify_playlist_filters.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure unit tests for SpotifyPlaylistFilters.applyFilters. Note the method
// sorts/filters the passed list in place and treats id '-1' as the liked
// songs sentinel that is always moved to the top.
void main() {
  const String currentUserId = 'user-1';

  SpotifyPlaylist makePlaylist(String id, String name, {SpotifyUserDetails? owner, DateTime? addedAt}) => SpotifyPlaylist(
        id: id,
        entryIndex: 0,
        name: name,
        addedAt: addedAt ?? DateTime(2024),
        owner: owner,
      );

  group('SpotifyPlaylistFilters.applyFilters', () {
    test('search query filters by name, case-insensitively', () {
      final List<SpotifyEntry> entries = [
        makePlaylist('1', 'Rock Hits'),
        makePlaylist('2', 'Chill'),
        makePlaylist('3', 'rock and roll'),
      ];

      // The default mostActive sort compares entryIndex (all equal here), so
      // only the membership is asserted, not the order.
      final List<SpotifyEntry> result = const SpotifyPlaylistFilters(searchQuery: 'ROCK').applyFilters(entries, currentUserId);

      expect(result.length, 2);
      expect(result.map((entry) => entry.name).toSet(), {'Rock Hits', 'rock and roll'});
    });

    test('isMine keeps folders and only the current user playlists', () {
      final SpotifyFolder folder = SpotifyFolder(
        id: 'f1',
        name: 'Folder',
        addedAt: DateTime(2024),
        entryIndex: 0,
        entries: const [],
      );
      final List<SpotifyEntry> entries = [
        folder,
        makePlaylist('1', 'Mine', owner: SpotifyUserDetails(id: currentUserId)),
        makePlaylist('2', 'Theirs', owner: SpotifyUserDetails(id: 'other')),
      ];

      final List<SpotifyEntry> result = const SpotifyPlaylistFilters(isMine: true).applyFilters(entries, currentUserId);

      expect(result.map((entry) => entry.name).toSet(), {'Folder', 'Mine'});
    });

    test('the liked songs entry is always moved to the top', () {
      final SpotifyPlaylist liked = makePlaylist('-1', 'Liked songs');
      final List<SpotifyEntry> entries = [
        makePlaylist('1', 'Zebra'),
        liked,
        makePlaylist('2', 'Apple'),
      ];

      final List<SpotifyEntry> result = const SpotifyPlaylistFilters(sortOption: SpotifyPlaylistFiltersSortOption.alphabetical)
          .applyFilters(entries, currentUserId);

      expect(result.first.id, '-1');
      expect(result.skip(1).map((entry) => entry.name), ['Apple', 'Zebra']);
    });

    test('byDate sorts newest first', () {
      final List<SpotifyEntry> entries = [
        makePlaylist('1', 'Old', addedAt: DateTime(2020)),
        makePlaylist('2', 'New', addedAt: DateTime(2024)),
      ];

      final List<SpotifyEntry> result = const SpotifyPlaylistFilters(sortOption: SpotifyPlaylistFiltersSortOption.byDate)
          .applyFilters(entries, currentUserId);

      expect(result.map((entry) => entry.name), ['New', 'Old']);
    });

    test('no filters keep every entry', () {
      final List<SpotifyEntry> entries = [
        makePlaylist('1', 'Alpha'),
        makePlaylist('2', 'Beta'),
      ];

      final List<SpotifyEntry> result = const SpotifyPlaylistFilters().applyFilters(entries, currentUserId);

      expect(result.length, 2);
      expect(result.map((entry) => entry.name).toSet(), {'Alpha', 'Beta'});
    });
  });
}