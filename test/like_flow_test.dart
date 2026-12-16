import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/utils/local_storage_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// End-to-end tests for the like/unlike heart flow: a real LocalStorageManager
// on a temp directory (path_provider and connectivity channels are mocked)
// driving a real AppStateCubit. They pin the regression where a persistence
// error skipped the state emit and froze the heart, and the case where the
// liked songs playlist was not in state yet on the very first like.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  const EventChannel connectivityStatusChannel = EventChannel('dev.fluttercommunity.plus/connectivity_status');

  late Directory tempBase;

  setUp(() async {
    tempBase = await Directory.systemTemp.createTemp('dj_sona_like_flow_');
    // getApplicationDocumentsDirectory (and every other path_provider call)
    // resolves to the temp directory for the whole test.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (MethodCall call) async => tempBase.path);
    // Empty stream handler: the AppStateCubit constructor's connectivity
    // subscription gets no events and no MissingPluginException.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(connectivityStatusChannel, MockStreamHandler.inline(onListen: (Object? arguments, dynamic events) {}));
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(connectivityStatusChannel, null);
    if (tempBase.existsSync()) tempBase.deleteSync(recursive: true);
  });

  Future<AppStateCubit> buildCubit() async {
    final LocalStorageManager storage = await LocalStorageManager.create();
    return AppStateCubit(storage, ConnectivityResult.wifi);
  }

  SongItem song(String id) => SongItem(id: id, title: 'Song $id');

  String likedSongFile(String songId) =>
      '${tempBase.path}/playlists/${AppConstants.likedSongsPlaylistName}/$songId.json';

  test('like then unlike updates the heart state and the files on disk', () async {
    final AppStateCubit cubit = await buildCubit();
    addTearDown(cubit.close);
    // Seed the liked songs playlist (synchronous emit + folder creation).
    cubit.newPlaylist(AppConstants.likedSongsPlaylistName);

    final SongItem item = song('vid1');
    await cubit.toggleSongLike(item);
    expect(cubit.isSongLiked(item), isTrue);
    expect(File(likedSongFile('vid1')).existsSync(), isTrue);

    await cubit.toggleSongLike(item);
    expect(cubit.isSongLiked(item), isFalse);
    expect(File(likedSongFile('vid1')).existsSync(), isFalse);
  });

  test('unlike still emits when the song file is missing on disk', () async {
    final AppStateCubit cubit = await buildCubit();
    addTearDown(cubit.close);
    cubit.newPlaylist(AppConstants.likedSongsPlaylistName);

    final SongItem item = song('vid2');
    await cubit.toggleSongLike(item);
    expect(cubit.isSongLiked(item), isTrue);

    // Simulate a lost write (the original fire-and-forget code could lose one
    // on crash): the file is gone while the state still lists the song.
    File(likedSongFile('vid2')).deleteSync();

    // The delete must not throw and the emit must still run: heart unfills.
    await cubit.toggleSongLike(item);
    expect(cubit.isSongLiked(item), isFalse);
  });

  test('the first ever like fills the heart even when the playlist is not in state yet', () async {
    final AppStateCubit cubit = await buildCubit();
    addTearDown(cubit.close);
    // No newPlaylist call: state has no "Liked songs" entry at all.

    final SongItem item = song('vid3');
    await cubit.toggleSongLike(item);

    expect(cubit.isSongLiked(item), isTrue);
    expect(cubit.getLikedSongs().map((song) => song.id), ['vid3']);
    expect(File(likedSongFile('vid3')).existsSync(), isTrue);
  });
}