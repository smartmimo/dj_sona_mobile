import 'package:djsona_mobile/cubits/music_search_cubit/music_search_state.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure unit tests for MusicSearchState.copyWith, including the ValueGetter
// resolution used for songLoadingId.
void main() {
  group('MusicSearchState.copyWith', () {
    test('defaults reflect an empty, idle search', () {
      final MusicSearchState state = MusicSearchState();

      expect(state.isLoading, isFalse);
      expect(state.songList, isEmpty);
      expect(state.songLoadingId, isNull);
      expect(state.isClearHistoryShown, isFalse);
      expect(state.searchString, '');
    });

    test('songLoadingId is resolved from the getter before being stored', () {
      final MusicSearchState state = MusicSearchState().copyWith(songLoadingId: () => 'song-42');

      expect(state.songLoadingId, 'song-42');
    });

    test('the cubit clears songLoadingId with a getter returning null', () {
      final MusicSearchState loading = MusicSearchState().copyWith(songLoadingId: () => 'song-42');

      final MusicSearchState cleared = loading.copyWith(songLoadingId: () => null);
      expect(cleared.songLoadingId, isNull);
    });

    test('omitted arguments keep the current values', () {
      final MusicSearchState state = MusicSearchState(
        isLoading: true,
        songList: [SongItem(id: 'a', title: 'A')],
        isClearHistoryShown: true,
        searchString: 'query',
      );

      final MusicSearchState copied = state.copyWith(songList: const []);
      final MusicSearchState untouched = state.copyWith();

      expect(copied.songList, isEmpty);
      expect(copied.isLoading, isTrue);
      expect(copied.isClearHistoryShown, isTrue);
      expect(copied.searchString, 'query');

      expect(untouched.songLoadingId, isNull);
      expect(untouched.songList, state.songList);
      expect(untouched.isLoading, isTrue);
    });
  });
}