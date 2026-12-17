/// Filesystem-backed implementation of `LocalStorageManager`, selected for
/// every non-web compile target by `lib/utils/local_storage_manager.dart`.
///
/// Stores one GZipped JSON record per song under
/// `<library|documents>/{history,playlists/<name>}/`, plus the raw MP3 bytes of
/// downloaded tracks under `<library|documents>/downloads/`. This is the
/// original implementation, unchanged apart from moving here and gaining the
/// `create()` entry point the web sibling mirrors.
///
/// Never compiled for web: `dart:io` resolves there only as a stub (see the
/// note in `lib/utils/local_storage_manager.dart`), and `path_provider` has no
/// web implementation, so `Platform.isIOS` / `getLibraryDirectory()` could not
/// work in a browser.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/types/playlist.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

class LocalStorageManager {
  static const int _maxItemsInHistory = 30;

  late final Directory _basePath;

  LocalStorageManager._(this._basePath);

  // In-memory index of downloaded song ids. Keeps isSongDownloaded an O(1)
  // lookup with no filesystem syscall (it runs on every SongCard build) and
  // is kept in sync by saveSongToDownloads / clearDownloads.
  final Set<String> _downloadedSongIds = {};

  // In-memory size (in bytes) index for downloaded songs, kept in sync with
  // _downloadedSongIds so getCurrentDownloadFolderSize never has to
  // list/stat the downloads folder.
  final Map<String, int> _downloadedFileSizes = {};

  static Future<LocalStorageManager> create() async {
    Directory basePath = Platform.isIOS ? await getLibraryDirectory() : await getApplicationDocumentsDirectory();

    final Directory playlistsDir = Directory("${basePath.path}/playlists");
    final Directory downloadsDir = Directory("${basePath.path}/downloads");
    // Async I/O: startup no longer blocks on synchronous directory setup.
    if (!await playlistsDir.exists()) await playlistsDir.create();
    if (!await downloadsDir.exists()) await downloadsDir.create();

    final LocalStorageManager manager = LocalStorageManager._(basePath);

    // Index the songs already downloaded in a previous app run, once.
    // Sizes are captured here too so getCurrentDownloadFolderSize can stay a
    // pure memory read (it runs on every AppInfoPage build).
    for (final FileSystemEntity songFile in await downloadsDir.list().toList()) {
      final String fileName = songFile.path.split("/").last;
      if (fileName.endsWith(".mp3")) {
        final String songId = fileName.substring(0, fileName.length - ".mp3".length);
        manager._downloadedSongIds.add(songId);
        // stat() exists on FileSystemEntity (length() is File-only).
        manager._downloadedFileSizes[songId] = (await songFile.stat()).size;
      }
    }

    return manager;
  }

  Future<String?> getCachedImagePath(String url) async {
    try {
      final file = await DefaultCacheManager().getSingleFile(url);
      return file.path;
    } catch (e) {
      return null;
    }
  }

  Future<void> _writeFile(String path, Map<String, dynamic> content) async {
    List<int> compressedData = GZipCodec().encode(
      utf8.encode(
        jsonEncode(content),
      ),
    );

    // Awaited instead of fire-and-forget: the write now completes before the
    // caller proceeds, so a crash can't silently lose a playlist/history edit.
    await File(path).writeAsBytes(compressedData);
  }

  Future<Map<String, dynamic>> _readFile(String path) async {
    return jsonDecode(
      utf8.decode(
        GZipCodec().decode(await File(path).readAsBytes()),
      ),
    );
  }

  /// Sorts [files] by last-modified time, newest first, and returns the
  /// resolved mtimes so callers can reuse them (e.g. playlist creationDate).
  /// Resolves each file's mtime once instead of calling stat inside the
  /// comparator, which would stat the same files O(n log n) times.
  /// The stats are awaited concurrently so no syscall blocks the UI isolate.
  Future<Map<FileSystemEntity, DateTime>> _sortByModifiedTimeDesc(List<FileSystemEntity> files) async {
    final List<FileStat> stats = await Future.wait(files.map((file) => file.stat()));
    final Map<FileSystemEntity, DateTime> modifiedAt = {
      for (var i = 0; i < files.length; i++) files[i]: stats[i].changed,
    };
    files.sort((a, b) => modifiedAt[b]!.compareTo(modifiedAt[a]!));
    return modifiedAt;
  }

  Future<void> _addSongToFolder({
    required SongItem item,
    required String path,
    int? maxItems,
  }) async {
    final Directory dir = Directory("${_basePath.path}/$path");
    // Idempotent recursive create: a no-op when the folder already exists, so
    // concurrent callers can't lose a race on the exists-check-then-create
    // window the async conversion introduced (the synchronous original was
    // atomic within one isolate turn; a lost race here would throw
    // "directory already exists" and skip the caller's state emit).
    await dir.create(recursive: true);

    final List<FileSystemEntity> files = await dir.list().toList();
    await _sortByModifiedTimeDesc(files);

    // Awaited: the pruning delete used to be a fire-and-forget future.
    if (maxItems != null && files.length >= maxItems) await files.last.delete();

    await _writeFile("${dir.path}/${item.id}.json", item.toJson());
  }

  Future<void> _addSongsToFolder({required List<SongItem> items, required String path}) async {
    final Directory dir = Directory("${_basePath.path}/$path");
    // Idempotent recursive create, same race rationale as _addSongToFolder.
    await dir.create(recursive: true);

    // Each file is independent: write them concurrently instead of one by one.
    await Future.wait(
      items.map((item) => _writeFile("${dir.path}/${item.id}.json", item.toJson())),
    );
  }

  Future<void> _removeSongFromFolder({
    required SongItem item,
    required String path,
  }) async {
    final Directory dir = Directory("${_basePath.path}/$path");
    // Awaited: the delete used to be a fire-and-forget future.
    // Guarded: a missing file used to surface as an unhandled async error,
    // and now that the delete is awaited it would throw and skip the
    // caller's state emit, freezing the like/unlike heart on screen. A
    // missing file means there is nothing to remove, so treat it as done.
    final File file = File("${dir.path}/${item.id}.json");
    if (await file.exists()) await file.delete();
  }

  Future<List<SongItem>> _listSongsFromFolder({
    required String path,
    bool isFullPath = false,
  }) async {
    final Directory dir = Directory(
      isFullPath ? path : "${_basePath.path}/$path",
    );
    if (!await dir.exists()) return [];

    final List<FileSystemEntity> files = await dir.list().toList();
    await _sortByModifiedTimeDesc(files);

    // Songs are decoded concurrently instead of one blocking read at a time.
    return Future.wait(files.map((file) async {
      return SongItem.fromJson(
        await _readFile(file.absolute.path),
      );
    }));
  }

  Future<void> addToHistory(SongItem item) {
    return _addSongToFolder(
      item: item,
      path: AppConstants.historyFolderName,
      maxItems: _maxItemsInHistory,
    );
  }

  Future<List<SongItem>> listHistory() {
    return _listSongsFromFolder(path: AppConstants.historyFolderName);
  }

  Future<void> clearHistory() async {
    final Directory dir = Directory("${_basePath.path}/${AppConstants.historyFolderName}");
    // Awaited: the recursive delete used to be a fire-and-forget future.
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<void> addToPlaylist({required String playlistName, required SongItem item}) {
    return _addSongToFolder(
      item: item,
      path: "playlists/$playlistName",
    );
  }

  Future<void> addBulkToPlaylist({required String playlistName, required List<SongItem> items}) {
    return _addSongsToFolder(
      items: items,
      path: "playlists/$playlistName",
    );
  }

  Future<void> removeFromPlaylist({required String playlistName, required SongItem item}) {
    return _removeSongFromFolder(item: item, path: "playlists/$playlistName");
  }

  String _getDownloadDirectory() {
    return "${_basePath.path}/downloads";
  }

  Future<List<SongItem>> getPlaylistSongs({required String playlistName}) {
    return _listSongsFromFolder(path: "playlists/$playlistName");
  }

  Future<List<Playlist>> listPlaylists() async {
    final String rootPath = _basePath.path;
    final Directory playlistsDir = Directory("$rootPath/playlists");

    final List<FileSystemEntity> playlistFolders = await playlistsDir.list().toList();
    final Map<FileSystemEntity, DateTime> modifiedAt = await _sortByModifiedTimeDesc(playlistFolders);

    // Every playlist's songs are read concurrently instead of sequentially.
    return List<Playlist>.from(
      await Future.wait(
        playlistFolders.map(
          (folder) async => Playlist(
            name: folder.path.split("/").last,
            creationDate: modifiedAt[folder]!,
            songList: await _listSongsFromFolder(
              path: folder.path,
              isFullPath: true,
            ),
          ),
        ),
      ),
    );
  }

  // Left synchronous on purpose: AppStateCubit.newPlaylist must return a
  // Playlist synchronously (AddPlaylistWidget's onCreatePressed contract) and
  // this is a single cheap mkdir syscall, unlike the GZip JSON reads/writes
  // that were converted to async I/O in this file.
  void newPlaylist(String playlistName) {
    final String rootPath = _basePath.path;
    final Directory playlistsDir = Directory("$rootPath/playlists");

    return Directory("${playlistsDir.path}/$playlistName").createSync();
  }

  Future<void> deletePlaylist(String playlistName) async {
    final String rootPath = _basePath.path;
    final Directory dir = Directory("$rootPath/playlists/$playlistName");
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<void> saveSongToDownloads(String songId, Uint8List bytes) async {
    // Awaited instead of fire-and-forget so the id/size indexes below are
    // only updated once the bytes are actually on disk.
    await File(getSongDownloadPath(songId)).writeAsBytes(bytes);
    _downloadedSongIds.add(songId);
    _downloadedFileSizes[songId] = bytes.length;
  }

  bool isSongDownloaded(String songId) {
    // In-memory lookup instead of a filesystem existsSync on every call.
    return _downloadedSongIds.contains(songId);
  }

  String getSongDownloadPath(String songId) {
    final String downloadsPath = _getDownloadDirectory();
    return '$downloadsPath/$songId.mp3';
  }

  Future<void> clearDownloads() async {
    final Directory downloads = Directory(_getDownloadDirectory());
    final List<FileSystemEntity> songFiles = await downloads.list().toList();
    for (FileSystemEntity songFile in songFiles) {
      await songFile.delete();
    }
    _downloadedSongIds.clear();
    _downloadedFileSizes.clear();
  }

  int getCurrentDownloadFolderSize() {
    // Summed from the in-memory size index instead of listing/statting the
    // folder on every call: this runs inside AppInfoPage's build.
    int totalSize = 0;
    for (final int size in _downloadedFileSizes.values) {
      totalSize += size;
    }
    return totalSize;
  }
}
