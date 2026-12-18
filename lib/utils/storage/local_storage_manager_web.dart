import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/types/playlist.dart';
import 'package:djsona_mobile/types/song_item.dart';

/// The browser's synchronous key/value store.
///
/// Top-level and `@JS`-annotated on purpose: dart2js rejects a JS interop
/// annotation on an instance member whose enclosing class is not itself
/// `@JS()`-annotated ("Member has a JS interop annotation but the enclosing
/// class does not"), so the binding has to live at library scope.
@JS('window.localStorage')
external JSObject get _localStorage;

/// `localStorage`-backed implementation of `LocalStorageManager`, selected for
/// every web compile target by `lib/utils/local_storage_manager.dart`.
///
/// The native implementation stores one GZipped JSON file per song under a
/// directory tree. There is no filesystem in a browser, so the same data is
/// stored as flat key/value records instead:
///
/// ```text
/// djsona:history:<songId>            -> {"savedAt":<ms>,"song":{...}}
/// djsona:playlist:<name>::meta       -> {"name":<name>,"createdAt":<ms>}
/// djsona:playlist:<name>:<songId>    -> {"savedAt":<ms>,"song":{...}}
/// ```
///
/// `savedAt` replaces the file mtime the native impl sorts and prunes by, and
/// the playlist `::meta` record replaces the playlist directory (it also gives
/// empty playlists a creation date, which a directory mtime alone could not).
///
/// `::` is used as the meta separator because it never occurs inside a song id
/// (YouTube ids are base64url, Spotify ids use single colons), so no escaping
/// is needed and a song id can never be mistaken for a playlist's meta record.
///
/// Only `dart:js_interop` / `dart:js_interop_unsafe` are used — SDK libraries,
/// so no new package dependency and no `dart:html` deprecation lint. Note that
/// `extension type` interop is unavailable here: the project's
/// `sdk: '>=3.1.5'` floor keeps the `inline-class` language feature off, so
/// this file sticks to `JSObject` + dynamic `callMethod`.

class LocalStorageManager {
  LocalStorageManager._();

  static const int _maxItemsInHistory = 30;

  static const String _keyPrefix = 'djsona:';
  static const String _historyPrefix = '$_keyPrefix${AppConstants.historyFolderName}:';
  static const String _playlistPrefix = '${_keyPrefix}playlist:';
  static const String _playlistMetaSuffix = '::meta';
  static const String _downloadsDirName = 'downloads';

  /// `localStorage` is synchronous, so unlike the native impl nothing here has
  /// to be async for I/O reasons. The `Future` return types are kept purely to
  /// preserve the shared API (and because callers already `await` them).
  static Future<LocalStorageManager> create() async => LocalStorageManager._();

  // ------------------------------------------------------------------
  // localStorage primitives
  // ------------------------------------------------------------------
  //
  // Every value crosses the interop boundary through a *typed* `callMethod` /
  // `getProperty` result instead of an `is` / `as` check on `JSAny`. The wasm
  // dry run rejects runtime checks between two JS interop types
  // (invalid_runtime_check_with_js_interop_types) because their representation
  // is not guaranteed to be platform-consistent.

  static void _writeRaw(String key, String value) {
    _localStorage.callMethod<JSAny?>('setItem'.toJS, key.toJS, value.toJS);
  }

  static String? _readRaw(String key) {
    // getItem yields null for a missing key, which lands here as a null
    // JSString? — no null-check-then-cast needed.
    final JSString? value = _localStorage.callMethod<JSString?>('getItem'.toJS, key.toJS);
    return value?.toDart;
  }

  static void _removeRaw(String key) {
    // Removing a key that isn't there is a no-op in localStorage, which is
    // exactly the "missing file means nothing to remove" contract the native
    // impl implements with an exists() check.
    _localStorage.callMethod<JSAny?>('removeItem'.toJS, key.toJS);
  }

  static List<String> _allKeys() {
    final JSNumber? count = _localStorage.getProperty<JSNumber?>('length'.toJS);
    final int total = count?.toDartInt ?? 0;

    final List<String> keys = [];
    for (int i = 0; i < total; i++) {
      final JSString? key = _localStorage.callMethod<JSString?>('key'.toJS, i.toJS);
      if (key != null) keys.add(key.toDart);
    }
    return keys;
  }

  static void _removeKeysWhere(bool Function(String key) test) {
    // Snapshot before mutating: removing entries while walking the live
    // Storage object would shift the indices handed back by key(i).
    for (final String key in _allKeys().where(test).toList()) {
      _removeRaw(key);
    }
  }

  // ------------------------------------------------------------------
  // Record (de)serialisation
  // ------------------------------------------------------------------

  String _encodeRecord(SongItem item) {
    return jsonEncode(<String, Object?>{
      'savedAt': DateTime.now().millisecondsSinceEpoch,
      'song': item.toJson(),
    });
  }

  /// Reads and decodes [keys], silently skipping anything that isn't a record
  /// this version understands. A single corrupt entry (an older schema, or a
  /// value truncated by a quota error) must not take a whole list down with it.
  List<_Record> _readRecords(Iterable<String> keys) {
    final List<_Record> records = [];
    for (final String key in keys) {
      final String? raw = _readRaw(key);
      if (raw == null) continue;

      try {
        final Object? decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final Object? song = decoded['song'];
        final Object? savedAt = decoded['savedAt'];
        if (song is! Map || savedAt is! int) continue;

        records.add(
          _Record(
            key: key,
            savedAt: savedAt,
            song: SongItem.fromJson(Map<String, dynamic>.from(song)),
          ),
        );
      } catch (_) {
        continue;
      }
    }
    return records;
  }

  /// Newest first, matching the native impl's `_sortByModifiedTimeDesc`.
  void _sortNewestFirst(List<_Record> records) {
    records.sort((a, b) => b.savedAt.compareTo(a.savedAt));
  }

  // ------------------------------------------------------------------
  // History
  // ------------------------------------------------------------------

  Future<void> addToHistory(SongItem item) {
    // Keyed by song id, so re-playing a song refreshes its record instead of
    // duplicating it — same as overwriting the file natively.
    _writeRaw('$_historyPrefix${item.id}', _encodeRecord(item));
    _pruneHistory();
    return Future.value();
  }

  Iterable<String> _historyKeys() =>
      _allKeys().where((String key) => key.startsWith(_historyPrefix));

  // Mirrors the native pruning: the history never grows past
  // _maxItemsInHistory. The native impl deletes the oldest file *before*
  // writing (when count >= max) so the total lands on max; writing first and
  // trimming the overflow back to max reaches the same state.
  void _pruneHistory() {
    final List<_Record> records = _readRecords(_historyKeys());
    if (records.length <= _maxItemsInHistory) return;

    _sortNewestFirst(records);
    for (final _Record record in records.skip(_maxItemsInHistory)) {
      _removeRaw(record.key);
    }
  }

  Future<List<SongItem>> listHistory() async {
    final List<_Record> records = _readRecords(_historyKeys());
    _sortNewestFirst(records);
    return records.map((record) => record.song).toList();
  }

  Future<void> clearHistory() async {
    _removeKeysWhere((String key) => key.startsWith(_historyPrefix));
  }

  // ------------------------------------------------------------------
  // Playlists
  // ------------------------------------------------------------------

  String _playlistMetaKey(String playlistName) =>
      '$_playlistPrefix$playlistName$_playlistMetaSuffix';

  String _playlistSongPrefix(String playlistName) =>
      '$_playlistPrefix$playlistName:';

  /// Kept synchronous to honour `AppStateCubit.newPlaylist`'s contract: it has
  /// to build and emit a `Playlist` in the same turn (`AddPlaylistWidget`'s
  /// onCreatePressed), which is why the native impl uses `createSync()` too.
  /// `localStorage` writes are synchronous, so the guarantee carries over.
  ///
  /// Differs from the native impl in one deliberate way: this is idempotent
  /// instead of throwing when the playlist already exists. The cubit guards
  /// duplicates with `PlaylistExistsError` before ever calling this, so the
  /// throw was unreachable backstop behaviour — and an existing playlist keeps
  /// its original creation date either way.
  void newPlaylist(String playlistName) {
    final String metaKey = _playlistMetaKey(playlistName);
    if (_readRaw(metaKey) != null) return;

    _writeRaw(
      metaKey,
      jsonEncode(<String, Object?>{
        'name': playlistName,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  Future<void> addToPlaylist({required String playlistName, required SongItem item}) {
    // `_playlistSongPrefix` is a *method*, so it has to be called here. Writing
    // `$_playlistSongPrefix...` instead would interpolate the tear-off and store
    // the record under a key like
    // "Closure: (String) => String from Function '_playlistSongPrefix@1':.Liked songs<id>",
    // which no reader ever matches — the playlist would come back empty after a
    // refresh while its `::meta` record survived. Same reason
    // addBulkToPlaylist hoists the prefix into a local first.
    final String prefix = _playlistSongPrefix(playlistName);
    _writeRaw('$prefix${item.id}', _encodeRecord(item));
    return Future.value();
  }

  Future<void> addBulkToPlaylist({required String playlistName, required List<SongItem> items}) {
    final String prefix = _playlistSongPrefix(playlistName);
    for (final SongItem item in items) {
      _writeRaw('$prefix${item.id}', _encodeRecord(item));
    }
    return Future.value();
  }

  Future<void> removeFromPlaylist({required String playlistName, required SongItem item}) {
    // Called, not interpolated — see addToPlaylist. An interpolated tear-off
    // would delete a key that was never written, silently turning every unlike
    // into a no-op on disk.
    _removeRaw('${_playlistSongPrefix(playlistName)}${item.id}');
    return Future.value();
  }

  Future<List<SongItem>> getPlaylistSongs({required String playlistName}) async {
    return _readPlaylistSongs(playlistName, _allKeys());
  }

  List<SongItem> _readPlaylistSongs(String playlistName, List<String> allKeys) {
    final String prefix = _playlistSongPrefix(playlistName);
    final List<_Record> records = _readRecords(
      allKeys.where(
        (String key) => key.startsWith(prefix) && !key.endsWith(_playlistMetaSuffix),
      ),
    );
    _sortNewestFirst(records);
    return records.map((record) => record.song).toList();
  }

  Future<List<Playlist>> listPlaylists() async {
    // One scan for the whole call. listPlaylists reads every playlist's songs,
    // and re-scanning localStorage per playlist would be O(playlists * keys).
    final List<String> allKeys = _allKeys();

    final List<_PlaylistMeta> playlists = [];
    for (final String key in allKeys) {
      if (!key.startsWith(_playlistPrefix)) continue;
      if (!key.endsWith(_playlistMetaSuffix)) continue;

      final String? raw = _readRaw(key);
      if (raw == null) continue;

      // A meta record we can't date still owns a readable song list, so keep
      // it (dated to the epoch) rather than dropping the playlist entirely.
      int createdAt = 0;
      try {
        final Object? decoded = jsonDecode(raw);
        if (decoded is Map && decoded['createdAt'] is int) {
          createdAt = decoded['createdAt'] as int;
        }
      } catch (_) {
        // Leave the epoch fallback above in place.
      }

      playlists.add(
        _PlaylistMeta(
          name: key.substring(
            _playlistPrefix.length,
            key.length - _playlistMetaSuffix.length,
          ),
          createdAt: createdAt,
        ),
      );
    }

    // The native impl sorts playlist directories by mtime; here the stored
    // creation date is the equivalent and, unlike a directory mtime, is not
    // bumped when songs are later added to the playlist.
    playlists.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return [
      for (final _PlaylistMeta playlist in playlists)
        Playlist(
          name: playlist.name,
          creationDate: DateTime.fromMillisecondsSinceEpoch(playlist.createdAt),
          songList: _readPlaylistSongs(playlist.name, allKeys),
        ),
    ];
  }

  Future<void> deletePlaylist(String playlistName) async {
    final String metaKey = _playlistMetaKey(playlistName);
    final String songPrefix = _playlistSongPrefix(playlistName);
    _removeKeysWhere((String key) => key == metaKey || key.startsWith(songPrefix));
  }

  // ------------------------------------------------------------------
  // Downloads — intentionally not persisted on web
  // ------------------------------------------------------------------
  //
  // The native impl writes the raw MP3 bytes next to the metadata. That cannot
  // be mirrored here: `localStorage` is capped at roughly 5 MB per origin and
  // a single track routinely exceeds it (base64 would add another ~33%), so
  // persisting audio would need IndexedDB. Until that exists, downloads are
  // reported as unsupported rather than half-supported:
  //
  // * `isSongDownloaded` stays false, so `AudioPlayerService` always resolves a
  //   real streaming URL instead of a `file:` path a browser cannot open, and
  //   `AppStateCubit.isSongIdPlayable` falls back to connectivity alone — both
  //   correct for this platform.
  // * `getCurrentDownloadFolderSize` reports 0, so AppInfoPage shows no used
  //   space rather than a number that no longer means anything.
  //
  // Consequence to be aware of: `DownloaderApiProvider.downloadPlaylist` will
  // still fetch bytes and discard them on web. Gating the download UI on
  // `kIsWeb` (or landing IndexedDB) is the follow-up that removes that waste.

  Future<void> saveSongToDownloads(String songId, Uint8List bytes) => Future.value();

  bool isSongDownloaded(String songId) => false;

  // Never consumed on web (isSongDownloaded is always false), but kept
  // shape-compatible so a stray caller can't trip over a missing member.
  String getSongDownloadPath(String songId) => '$_downloadsDirName/$songId.mp3';

  Future<void> clearDownloads() => Future.value();

  int getCurrentDownloadFolderSize() => 0;

  // ------------------------------------------------------------------
  // Image cache
  // ------------------------------------------------------------------

  /// Always null on web.
  ///
  /// The native impl returns a `dart:io` file path from
  /// `DefaultCacheManager().getSingleFile()`, whose only caller feeds it to
  /// `Uri.file()` in `AudioPlayerService.broadcastMediaItem`. Neither half of
  /// that works in a browser, so returning null makes the caller fall back to
  /// the remote art URI — the correct source here — and keeps palette
  /// generation working when online.
  Future<String?> getCachedImagePath(String url) => Future.value();
}

/// One decoded `djsona:` record: the [key] it was read from (so pruning can
/// delete it again), its [savedAt] stamp (the mtime substitute used for
/// ordering) and the [song] it carries.
class _Record {
  final String key;
  final int savedAt;
  final SongItem song;

  const _Record({required this.key, required this.savedAt, required this.song});
}

/// A playlist's `::meta` record, collected in one pass before any song reads.
class _PlaylistMeta {
  final String name;
  final int createdAt;

  const _PlaylistMeta({required this.name, required this.createdAt});
}