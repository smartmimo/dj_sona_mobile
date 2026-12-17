import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/services/search_api_provider.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/types/media_item_extras.dart';
import 'package:djsona_mobile/types/media_item_wrapper.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/types/spotify_track.dart';
import 'package:djsona_mobile/utils/image_utils.dart';
import 'package:djsona_mobile/utils/local_storage_manager.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:djsona_mobile/utils/youtube_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class AudioPlayerService extends BaseAudioHandler with QueueHandler, SeekHandler {
  /// The player driving playback right now. Swapped out by [_replaceAudioPlayer].
  AudioPlayer _audioPlayer = AudioPlayer();

  /// Keeps [playbackState] fed from whichever [_audioPlayer] is current.
  StreamSubscription<PlaybackState>? _playbackStateSubscription;

  /// Serialises source changes; see [_setAudioSource].
  Future<void> _sourceChangeQueue = Future<void>.value();

  /// Last [PlaybackEvent.currentIndex]. Cached because [_buildPlaybackState]
  /// also runs without an event -- a mode toggle has to keep reporting the index
  /// the player was already on.
  int? _lastQueueIndex;

  /// The [AudioPlayer] used for playback.
  ///
  /// A getter rather than a plain field because [_replaceAudioPlayer] swaps the
  /// instance out; every existing `audioPlayer.<x>` call site keeps working.
  AudioPlayer get audioPlayer => _audioPlayer;

  final SearchApiProvider _searchApiProvider = serviceLocator.get<SearchApiProvider>();
  final LocalStorageManager _localStorageManager = serviceLocator.get<LocalStorageManager>();
  final AppStateCubit _appStateCubit = serviceLocator.get<AppStateCubit>();
  static const int _maxSpotifyTracksInQueue = 3;

  // Bumped whenever playback starts fresh (single song, playlist session,
  // stop) and whenever a new autoplay begins, so an in-flight
  // autoPlayFromCurrentItem can detect that it is stale and abort instead of
  // wiping the new queue with clearQueue().
  int _autoplayGeneration = 0;

  AudioPlayerService() {
    _bindPlaybackState();
    mediaItem.listen((value) {
      if (value == null) return;

      final bool isLastInQueue = queue.value.isEmpty || queue.value.indexOf(value) == queue.value.length - 1;
      final bool mustAutoPlay = isLastInQueue && !_hasPendingPlaylistItems;
      final bool canAutoPlay = _appStateCubit.state.connectivityResult != ConnectivityResult.none;

      if (mustAutoPlay && canAutoPlay) {
        autoPlayFromCurrentItem(value);
      }
    });
  }

  /// Forwards the current player's events into [playbackState].
  ///
  /// `Stream.pipe` returns a Future rather than a subscription, so this listens
  /// directly to keep a handle that [_replaceAudioPlayer] can cancel before the
  /// outgoing player closes its stream controllers.
  void _bindPlaybackState() {
    _playbackStateSubscription = _audioPlayer.playbackEventStream
        .map(_transformEvent)
        .listen(
      playbackState.add,
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('AudioPlayerService: playback event stream error: $error');
      },
    );
  }

  /// Replaces [_audioPlayer] with a fresh one, before a new source is set.
  ///
  /// just_audio_web decodes every AudioSourceMessage into an AudioSourcePlayer
  /// and memoises it in `_audioSourcePlayers`, keyed by
  /// `AudioSourceMessage.id`. `AudioPlayer` holds a single
  /// `final ConcatenatingAudioSource _playlist` for its whole lifetime and
  /// `AudioSource._id` is final, so that key never changes. Because
  /// `decodeAudioSource` reads `children` only once -- at construction -- the
  /// memoised player keeps the FIRST call's children forever. Every later
  /// setAudioSource therefore resolves back to the first song's player, which
  /// hands the shared <audio> element the src it is already playing; `loadUri`
  /// treats an unchanged src as a no-op (no request, no error, no console
  /// output) and `play` then rewinds it to `_resumePos`. Net effect: the first
  /// song plays forever, whatever the metadata says -- including for a song
  /// picked fresh from search, which is why this never looked queue-related.
  ///
  /// The cache lives on the platform player, so disposing this one takes it
  /// with it and a fresh player starts empty. just_audio_web 0.4.16 is the
  /// latest release and carries no fix for this.
  Future<void> _replaceAudioPlayer() async {
    // Cancel first: dispose() closes the outgoing player's stream controllers.
    _playbackStateSubscription?.cancel();
    _playbackStateSubscription = null;
    final AudioPlayer outgoing = _audioPlayer;
    _audioPlayer = AudioPlayer();
    _bindPlaybackState();
    await outgoing.dispose();
  }

  Future<MediaItemWrapper> _getMediaItemFromSongItem(SongItem songItem) {
    if (_localStorageManager.isSongDownloaded(songItem.id)) {
      return Future.value(songItem.toMediaItemWrapper(
        extras: MediaItemExtras(
          streamUrl: _localStorageManager.getSongDownloadPath(songItem.id),
          fileSize: 69, // not needed for downloaded songs
          spotifyId: songItem.spotifyId,
        ),
      ));
    }
    return YoutubeUtils.getMediaItemFromSongItem(songItem);
  }

  AudioSource _getAudioSourceFromUrl(String url) {
    // Every playback path funnels through here, which makes it the one place a
    // broken skip becomes visible: this prints the URL the player is being asked
    // to load, so a skip that keeps handing back the song already playing is
    // obvious even though just_audio_web reports nothing at all when the src is
    // unchanged.
    debugPrint('AudioPlayerService: source <- $url');
    if (url.startsWith("http")) {
      return AudioSource.uri(Uri.parse(url));
    } else {
      return AudioSource.uri(Uri.file(url));
    }
  }

  /// Loads [source] on a player whose source cache is guaranteed empty.
  ///
  /// Callers MUST await this before playing: both the player swap and the load
  /// have to land first, otherwise `play()` runs against the outgoing player.
  /// Changes are serialised so two rapid skips cannot interleave one
  /// replacement with another's setAudioSource.
  Future<void> _setAudioSource(AudioSource source) {
    final Future<void> change = _sourceChangeQueue.then((_) async {
      // Carry the user's repeat/shuffle choice across the swap. A fresh
      // AudioPlayer starts at LoopMode.off with shuffle disabled, so without
      // this a track change would silently reset both buttons -- and would also
      // disarm the loopMode=all guard in skipToNext.
      final LoopMode loopMode = _audioPlayer.loopMode;
      final bool shuffleEnabled = _audioPlayer.shuffleModeEnabled;
      await _replaceAudioPlayer();
      try {
        await _audioPlayer.setAudioSource(source);
        if (loopMode != LoopMode.off) {
          await _audioPlayer.setLoopMode(loopMode);
        }
        if (shuffleEnabled) {
          await _audioPlayer.setShuffleModeEnabled(true);
        }
      } catch (error) {
        debugPrint('AudioPlayerService: setAudioSource failed: $error');
        _appStateCubit.onPlaybackError(error);
      }
    });
    // The chain has to survive a failure, or one bad URL would wedge playback
    // for the rest of the session.
    _sourceChangeQueue = change.catchError((Object error) {
      debugPrint('AudioPlayerService: source change failed: $error');
    });
    return change;
  }

  Future<MediaItemWrapper> playSong(SongItem songItem) async {
    // Invalidate any in-flight autoplay before the queue is reset below: a
    // stale autoplay resuming after an await would clearQueue() over this song.
    _autoplayGeneration++;

    final MediaItemWrapper item = await _getMediaItemFromSongItem(songItem);

    await _setAudioSource(_getAudioSourceFromUrl(item.extras.streamUrl));

    clearQueue();
    // Queue the broadcast item instead of discarding it. The skip handlers
    // locate the current song with queue.indexOf(mediaItem.value), and an item
    // that was never added reads back as -1 -- which is how "next" came to
    // resolve to queue[0], the first song, on every press.
    final MediaItem queued = item.toMediaItem().copyWith(artist: "Search");
    addQueueItem(queued);
    broadcastMediaItem(queued);
    if (!audioPlayer.playing) play();
    return item;
  }

  Future<SongItem?> _spotifyTrackToSongItem(SpotifyTrack playlistTrack) async {
    try {
      final SpotifyTrack track = playlistTrack;
      final String query = "${track.name} - ${track.artistNames}";
      // final String query = "${track.name} - ${track.artistNames}${StringUtils.isNotEmpty(track.album?.name) ? " ${track.album?.name}" : ""}";
      final List<SongItem> results = await _searchApiProvider.searchByText(query);
      return results.firstOrNull?.copyWith(spotifyId: () => track.id);
    } catch (e) {
      _appStateCubit.onPlaybackError(e);
      return null;
    }
  }

  // Future<void> playPlaylist({
  //   required List<SongItem> playlistItems,
  //   required String playlistName,
  //   int? startAt,
  // }) async {
  //   final playableItems = List<SongItem>.from(
  //     playlistItems.where((song) => _appStateCubit.isSongIdPlayable(song.id)),
  //   );
  //   if (playableItems.isEmpty) return;

  //   final List<SongItem> shuffledItems = List<SongItem>.from(playableItems)..shuffle();
  //   late final List<SongItem> songItems;
  //   clearQueue();

  //   if (audioPlayer.shuffleModeEnabled) {
  //     songItems = shuffledItems;
  //   } else {
  //     songItems = List<SongItem>.from(playableItems);
  //   }

  //   if (startAt != null) {
  //     final int startAtFromPlayableItems = playableItems.indexWhere((song) => song.id == playlistItems[startAt].id);
  //     if (startAtFromPlayableItems != -1) {
  //       var tmp = songItems[0];
  //       songItems[0] = songItems[startAtFromPlayableItems];
  //       songItems[startAtFromPlayableItems] = tmp;
  //     }
  //   }

  //   final MediaItemWrapper firstMediaItem = await _getMediaItemFromSongItem(
  //     songItems[0],
  //     originalIndex: playableItems.indexWhere((e) => e.id == songItems[0].id),
  //     shuffledIndex: shuffledItems.indexWhere((e) => e.id == songItems[0].id),
  //   );
  //   queueTitle.value = playlistName;
  //   addQueueItem(firstMediaItem.toMediaItem().copyWith(artist: playlistName));

  //   if (songItems.length <= 1) {
  //     _setAudioSource(_getAudioSourceFromUrl(firstMediaItem.extras.streamUrl));
  //     broadcastMediaItem(firstMediaItem.toMediaItem().copyWith(artist: playlistName));
  //     if (!audioPlayer.playing) audioPlayer.play();
  //     return;
  //   }

  //   final MediaItemWrapper secondMediaItem = await _getMediaItemFromSongItem(
  //     songItems[1],
  //     originalIndex: playableItems.indexWhere((e) => e.id == songItems[1].id),
  //     shuffledIndex: shuffledItems.indexWhere((e) => e.id == songItems[1].id),
  //   );
  //   addQueueItem(secondMediaItem.toMediaItem().copyWith(artist: playlistName));

  //   _setAudioSource(_getAudioSourceFromUrl(firstMediaItem.extras.streamUrl));
  //   broadcastMediaItem(firstMediaItem.toMediaItem().copyWith(artist: playlistName));
  //   if (!audioPlayer.playing) audioPlayer.play();

  //   List<MediaItemWrapper> mediaItemList = await Future.wait<MediaItemWrapper>(
  //     songItems.getRange(2, songItems.length).map(
  //           (songItem) => _getMediaItemFromSongItem(
  //             songItem,
  //             originalIndex: playableItems.indexWhere((e) => songItem.id == e.id),
  //             shuffledIndex: shuffledItems.indexWhere((e) => songItem.id == e.id),
  //           ),
  //         ),
  //   );

  //   addQueueItems(mediaItemList.map((item) => item.toMediaItem().copyWith(artist: playlistName)).toList());
  //   return;
  // }

  /**
   * [PLAYLISTS] AI SLOP START
   */
  // ---- fields ----
  static const int _resolveConcurrency = 8;
  static const int _refillThreshold = 1; // refill when <= this many upcoming items are queued
  _PlaylistSession? _session;
  final List<StreamSubscription<dynamic>> _sessionSubs = [];

  bool _isActive(_PlaylistSession s) => identical(_session, s);

  void _cancelSession() {
    _session = null;
    for (final sub in _sessionSubs) {
      sub.cancel();
    }
    _sessionSubs.clear();
  }

  bool get _hasPendingPlaylistItems {
    final s = _session;
    return s != null && (s.pending.isNotEmpty || s.filling);
  }
// Also call _cancelSession() from your stop().

// ---- public API ----
  Future<void> playPlaylist({
    required List<SongItem> playlistItems,
    required String playlistName,
    int? startAt,
  }) {
    final playable = playlistItems.where((s) => _appStateCubit.isSongIdPlayable(s.id)).toList();

    int? startIndex;
    if (startAt != null && startAt >= 0 && startAt < playlistItems.length) {
      final i = playable.indexWhere((s) => s.id == playlistItems[startAt].id);
      if (i != -1) startIndex = i;
    }

    return _playSource<SongItem>(
      items: playable,
      playlistName: playlistName,
      startIndex: startIndex,
      toSongItem: (s) async => s,
    );
  }

  Future<void> playSpotifyPlaylist({
    required List<SpotifyTrack> tracks,
    required String playlistName,
    int? startAt,
  }) {
    return _playSource<SpotifyTrack>(
      items: tracks,
      playlistName: playlistName,
      startIndex: (startAt != null && startAt >= 0 && startAt < tracks.length) ? startAt : null,
      maxQueued: max(2, _maxSpotifyTracksInQueue),
      toSongItem: (track) async {
        final song = await _spotifyTrackToSongItem(track);
        return (song != null && _appStateCubit.isSongIdPlayable(song.id)) ? song : null;
      },
    );
  }

  Future<void> _playSource<T>({
    required List<T> items,
    required String playlistName,
    required Future<SongItem?> Function(T item) toSongItem,
    int? startIndex,
    int? maxQueued,
  }) async {
    if (items.isEmpty) return;

    _cancelSession();
    // Same invalidation as playSong: the session replaces whatever the queue
    // was doing, so an in-flight autoplay must not resume over it.
    _autoplayGeneration++;
    clearQueue();
    queueTitle.value = playlistName;

    final n = items.length;
    final s = _PlaylistSession(
      itemCount: n,
      playlistName: playlistName,
      maxQueued: maxQueued,
      resolveItem: (i) async {
        try {
          final song = await toSongItem(items[i]);
          return song == null ? null : await _getMediaItemFromSongItem(song);
        } catch (e) {
          return null;
        }
      },
    );
    s.pending = _orderFor(
      [for (var i = 0; i < n; i++) i],
      total: n,
      shuffle: audioPlayer.shuffleModeEnabled,
      anchor: startIndex ?? 0,
      first: startIndex,
    );
    s.filling = true; // blocks refills until the initial fill is done
    _session = s;

    // Start resolving the first two in parallel so the second is ready right after the first.
    for (final i in s.pending.take(2)) {
      s.resolve(i);
    }

    // 1. First playable item -> play immediately.
    final first = await _takeFirst(s);
    if (!_isActive(s)) return;
    if (first == null) {
      s.filling = false;
      return;
    }

    _sessionSubs
      ..add(mediaItem.listen((item) {
        if (item == null || !_isActive(s)) return;
        _markCurrent(s, item.id);
        _maybeRefill(s);
      }))
      ..add(queue.listen((_) => _maybeRefill(s)));

    final firstItem = _enqueue(s, [first]).single;
    _markCurrent(s, firstItem.id);
    await _setAudioSource(_getAudioSourceFromUrl(first.$2.extras.streamUrl));
    broadcastMediaItem(firstItem);
    if (!audioPlayer.playing) audioPlayer.play();

    // 2. Second item first (queue = 2 ASAP), then the rest of the initial batch.
    //    Spotify: initial queue is maxQueued items; the rest is lazy.
    await _fill(s, (maxQueued ?? n) - 1, firstBatch: 1);
  }

  /// Orders [candidates]. Shuffle on: random, with [first] forced to the front.
  /// Shuffle off: original order starting at [anchor], wrapping around.
  List<int> _orderFor(
    List<int> candidates, {
    required int total,
    required bool shuffle,
    required int anchor,
    int? first,
  }) {
    final order = List<int>.of(candidates);
    if (shuffle) {
      order.shuffle();
      if (first != null && order.remove(first)) order.insert(0, first);
    } else {
      int offset(int i) => (i - anchor + total) % total;
      order.sort((a, b) => offset(a).compareTo(offset(b)));
    }
    return order;
  }

  Future<(int, MediaItemWrapper)?> _takeFirst(_PlaylistSession s) async {
    while (s.pending.isNotEmpty) {
      final i = s.pending.removeAt(0);
      final w = await s.resolve(i);
      if (!_isActive(s)) return null;
      if (w != null) return (i, w);
    }
    return null;
  }

  /// Adds the items to the queue. Skips duplicate media ids (the library keys on id).
  List<MediaItem> _enqueue(_PlaylistSession s, List<(int, MediaItemWrapper)> entries) {
    final added = <MediaItem>[];
    for (final (i, w) in entries) {
      final item = w.toMediaItem().copyWith(artist: s.playlistName);
      if (s.indexByMediaId.containsKey(item.id)) {
        s.done.add(i); // duplicate song: consumed, never re-queued
        continue;
      }
      s.indexByMediaId[item.id] = i;
      s.upcoming.add(i);
      added.add(item);
    }
    if (added.isNotEmpty) addQueueItems(added);
    return added;
  }

  void _markCurrent(_PlaylistSession s, String mediaId) {
    final i = s.indexByMediaId[mediaId];
    if (i == null) return; // e.g. a replayed value from a previous playlist
    s.current = i;
    s.done.add(i);
    s.upcoming.remove(i);
  }

  /// Resolves and queues [count] playable items from the front of `pending`.
  Future<void> _fill(_PlaylistSession s, int count, {int firstBatch = _resolveConcurrency}) async {
    if (count <= 0) {
      s.filling = false;
      return;
    }
    final version = s.version;
    s.filling = true;
    try {
      var added = 0;
      var batch = firstBatch;
      while (added < count && s.pending.isNotEmpty) {
        final take = min(min(count - added, batch), s.pending.length);
        batch = _resolveConcurrency;
        final chunk = s.pending.sublist(0, take);
        final results = await Future.wait(chunk.map(s.resolve));

        // A reorder or a new playlist happened while waiting: drop this work.
        if (!_isActive(s) || s.version != version) return;

        s.pending.removeRange(0, take);
        added += _enqueue(s, [
          for (var k = 0; k < take; k++)
            if (results[k] != null) (chunk[k], results[k]!),
        ]).length;
      }
    } finally {
      if (s.version == version) s.filling = false;
    }
    if (_isActive(s) && s.version == version) _maybeRefill(s);
  }

  void _maybeRefill(_PlaylistSession s) {
    final max = s.maxQueued;
    if (max == null || !_isActive(s) || s.filling || s.pending.isEmpty) return;

    // Count only what is really still queued (robust to items audio_service or the user removed).
    final upcoming = queue.value.where((m) {
      final i = s.indexByMediaId[m.id];
      return i != null && s.upcoming.contains(i);
    }).length;
    if (upcoming > _refillThreshold) return;

    _fill(s, max); // intentionally not awaited
  }
  /**
   * AI SLOP END
   */

  @override
  Future<void> play() {
    try {
      return audioPlayer.play();
    } catch (e) {
      return Future.delayed(const Duration(seconds: 1), play);
    }
  }

  Future<void> replay() => audioPlayer.seek(Duration.zero).then((_) => play());

  @override
  Future<void> pause() => audioPlayer.pause();

  @override
  Future<void> seek(Duration position) => audioPlayer.seek(position);

  @override
  Future<void> stop() async {
    await audioPlayer.stop();
    // Tear down the active playlist session so its queue listeners and any
    // in-flight fill cannot keep refilling the queue after a stop.
    _cancelSession();
    // Invalidate any in-flight autoplay for the same reason.
    _autoplayGeneration++;
  }

  /// Index of [item] within the queue, or -1 when it is not queued at all.
  ///
  /// -1 is not a "before the first item" sentinel, and treating it as one is
  /// what broke skipping. `currentIndex + 1` on a -1 reads `queue[0]`, so a
  /// broadcast item that was never added to the queue made every skip resolve
  /// to the FIRST song. (Whether that first song actually started playing was a
  /// separate bug -- see [_replaceAudioPlayer] -- which is why the two looked
  /// like one symptom.)
  int _queueIndexOf(MediaItem? item) {
    if (item == null) return -1;
    return queue.value.indexOf(item);
  }

  /// Switches playback to [item], broadcasts it and resumes if paused.
  ///
  /// Shared by both skip handlers so their source/broadcast/play ordering
  /// cannot drift apart.
  Future<void> _playQueuedItem(MediaItem item) async {
    await _setAudioSource(
      _getAudioSourceFromUrl(
        MediaItemWrapper.fromMediaItem(item).extras.streamUrl,
      ),
    );
    broadcastMediaItem(item);
    if (!audioPlayer.playing) play();
  }

  @override
  Future<void> skipToNext() async {
    // Log the decision, not just the outcome. The three ways out of here look
    // identical from the UI -- metadata moves, audio does not -- and only these
    // values say which one ran.
    final MediaItem? current = mediaItem.value;
    final int currentIndex = _queueIndexOf(current);
    final bool sameInstanceQueued =
        current != null && queue.value.any((MediaItem m) => identical(m, current));
    debugPrint(
      'AudioPlayerService: skipToNext '
      'loopMode=${audioPlayer.loopMode} '
      'current=${current?.id} '
      'currentIndex=$currentIndex '
      'sameInstanceQueued=$sameInstanceQueued '
      'queueLength=${queue.value.length}',
    );

    if (audioPlayer.loopMode == LoopMode.all) {
      debugPrint('AudioPlayerService: skipToNext -> replay() because loopMode=all');
      return replay();
    }
    if (currentIndex < 0 || currentIndex + 1 > queue.value.length - 1) {
      debugPrint(
        'AudioPlayerService: skipToNext -> no-op '
        '(currentIndex=$currentIndex, queueLength=${queue.value.length})',
      );
      return;
    }

    final MediaItem nextItem = queue.value[currentIndex + 1];
    debugPrint(
      'AudioPlayerService: skipToNext -> queue[$currentIndex + 1] '
      'id=${nextItem.id} url=${MediaItemWrapper.fromMediaItem(nextItem).extras.streamUrl}',
    );
    await _playQueuedItem(nextItem);
  }

  @override
  Future<void> skipToPrevious() async {
    final int currentIndex = _queueIndexOf(mediaItem.value);
    if (currentIndex < 0 ||
        currentIndex - 1 < 0 ||
        audioPlayer.position > const Duration(seconds: 5)) {
      seek(Duration.zero);
      return;
    }

    await _playQueuedItem(queue.value[currentIndex - 1]);
  }

  // @override
  // Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
  //   final bool isShuffleEnabled = shuffleMode != AudioServiceShuffleMode.none;
  //   audioPlayer.setShuffleModeEnabled(isShuffleEnabled);

  //   if (StringUtils.isNotEmpty(queueTitle.value)) {
  //     final shuffleParameter = isShuffleEnabled ? "shuffledIndex" : "originalIndex";
  //     queue.value.sort((a, b) => a.extras![shuffleParameter] - b.extras![shuffleParameter]);
  //   }
  // }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;
    await audioPlayer.setShuffleModeEnabled(enabled);
    // setShuffleModeEnabled only touches just_audio's sequenceState subject, so
    // no playback event follows and the button would keep the old icon.
    _emitPlaybackState();

    final s = _session;
    if (s == null) return;

    s.version++; // invalidate in-flight fills
    // Keep refills locked while the reorder below runs: the queue.add() below
    // fires the session's queue listener synchronously (BehaviorSubject), and
    // with filling=false it would start a refill against the stale pending
    // order, corrupting the new order once that refill resumes after its await.
    s.filling = true;

    // Remove queued-but-unplayed items (they stay memoized, so re-adding is free).
    final dropIds = {
      for (final e in s.indexByMediaId.entries)
        if (s.upcoming.contains(e.value)) e.key,
    };
    if (dropIds.isNotEmpty) {
      queue.add(queue.value.where((m) => !dropIds.contains(m.id)).toList());
    }
    s.upcoming.clear();

    // Shuffle on: random order of everything not yet played.
    // Shuffle off: continue in original order after the current song, wrapping around.
    s.pending = _orderFor(
      [
        for (var i = 0; i < s.itemCount; i++)
          if (!s.done.contains(i)) i
      ],
      total: s.itemCount,
      shuffle: enabled,
      anchor: s.current ?? 0,
    );

    // Reorder is done: unlock refills and top the queue back up in the new order.
    s.filling = false;
    await _fill(s, s.maxQueued ?? s.itemCount, firstBatch: 1);
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    await audioPlayer.setLoopMode(
      repeatMode == AudioServiceRepeatMode.none ? LoopMode.off : LoopMode.all,
    );
    // Same as shuffle: setLoopMode emits no playback event, so push the state.
    _emitPlaybackState();
  }

  void broadcastMediaItem(MediaItem item) async {
    final String? cachedThumbnail = await _localStorageManager.getCachedImagePath(item.artUri.toString());
    late final Uri? thumbToProcess;

    if (cachedThumbnail != null) {
      item = item.copyWith(artUri: Uri.file(cachedThumbnail));
      thumbToProcess = Uri.file(cachedThumbnail);
    } else if (_appStateCubit.state.connectivityResult != ConnectivityResult.none) {
      thumbToProcess = item.artUri;
    } else {
      thumbToProcess = null;
    }

    if (thumbToProcess != null) {
      ImageUtils.getDominantColorsFromImageUrl(thumbToProcess.toString()).then((value) {
        _appStateCubit.updateColors(
          primary: value.darkVibrantColor?.color ??
              ImageUtils.darkenColor(
                ImageUtils.getAverageColorFromList(value.colors.toList()),
              ),
          secondary: value.lightMutedColor?.color ??
              ImageUtils.lightenColor(
                ImageUtils.getAverageColorFromList(value.colors.toList()),
              ),
        );
      });
    }

    mediaItem.add(item);
  }

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) async {
    if (name == 'toggleLikeToCurrentItem') {
      if (mediaItem.value == null) return;
      _appStateCubit.toggleSongLike(
        SongItem.fromMediaItem(
          MediaItemWrapper.fromMediaItem(mediaItem.value!),
        ),
      );
    }
  }

  PlaybackState _transformEvent(PlaybackEvent event) {
    _lastQueueIndex = event.currentIndex;
    if (event.processingState == ProcessingState.completed) Future.delayed(const Duration(seconds: 1), skipToNext);
    return _buildPlaybackState();
  }

  /// Builds the current [PlaybackState] straight from the player, with no event.
  ///
  /// just_audio routes loopMode and shuffleMode through its sequenceState
  /// subject rather than its playback event subject, so toggling repeat or
  /// shuffle produces no playback event -- and therefore no new PlaybackState.
  /// The shuffle and repeat buttons read those two fields off playbackState, so
  /// without an explicit emit they keep rendering the previous mode. Splitting
  /// the build out of [_transformEvent] lets a caller push the state itself.
  PlaybackState _buildPlaybackState() {
    return PlaybackState(
      controls: [
        if (mediaItem.value != null) ...{
          MediaControl(
            androidIcon: _appStateCubit.isSongIdLiked(
              mediaItem.value!.id,
            )
                ? 'drawable/heart_filled'
                : 'drawable/heart',
            label: 'Previous',
            action: MediaAction.custom,
            customAction: const CustomMediaAction(name: "toggleLikeToCurrentItem"),
          ),
        },
        MediaControl.skipToPrevious.copyWith(androidIcon: "drawable/previous"),
        if (audioPlayer.playing)
          MediaControl.pause.copyWith(androidIcon: "drawable/pause")
        else
          MediaControl.play.copyWith(androidIcon: "drawable/play"),
        MediaControl.skipToNext.copyWith(androidIcon: "drawable/next"),
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.skipToNext,
        MediaAction.skipToPrevious,
      },
      androidCompactActionIndices: mediaItem.value != null ? const [1, 2, 3] : const [0, 1, 2],
      processingState: {
        ProcessingState.idle: mediaItem.value != null ? AudioProcessingState.ready : AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[audioPlayer.processingState]!,
      playing: audioPlayer.playing,
      updatePosition: audioPlayer.position,
      bufferedPosition: audioPlayer.bufferedPosition,
      speed: audioPlayer.speed,
      queueIndex: _lastQueueIndex,
      shuffleMode: audioPlayer.shuffleModeEnabled ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
      repeatMode: audioPlayer.loopMode == LoopMode.all ? AudioServiceRepeatMode.all : AudioServiceRepeatMode.none,
    );
  }

  /// Pushes a freshly built [PlaybackState] to listeners.
  ///
  /// Call this after awaiting the matching player call, so the getters read
  /// inside [_buildPlaybackState] already reflect the new mode.
  void _emitPlaybackState() {
    playbackState.add(_buildPlaybackState());
  }

  void autoPlayFromCurrentItem(MediaItem currentItem) async {
    // Take a generation token: if a newer playback started while the awaits
    // below are in flight (playSong/_playSource/stop, or a newer autoplay),
    // this call must abort instead of interleaving stale items into the queue.
    final int generation = ++_autoplayGeneration;
    final List<String> relatedVideoIds = await _searchApiProvider.getRelatedVideosFromId(currentItem.id);
    if (generation != _autoplayGeneration) return; // newer playback started while fetching
    if (relatedVideoIds.isEmpty) return;

    clearQueue();
    addQueueItem(currentItem);
    for (final String videoId in relatedVideoIds) {
      try {
        final AudioOnlyStreamInfo audioStreamInfo = await YoutubeUtils.getAudioStreamFromVideoId(videoId);
        final Video videoDetails = await YoutubeUtils.getVideoDatafromId(videoId);

        // A newer playback started while this video was resolving: stop filling.
        if (generation != _autoplayGeneration) return;

        final MediaItemWrapper item = MediaItemWrapper(
          id: videoId,
          title: videoDetails.title,
          duration: videoDetails.duration,
          artUri: Uri.parse(videoDetails.thumbnails.highResUrl),
          extras: MediaItemExtras(
            streamUrl: audioStreamInfo.url.toString(),
            publishedTimeString: StringUtils.timeAgo(videoDetails.publishDate),
            viewsString: StringUtils.viewsToKMBFormat(videoDetails.engagement.viewCount),
            fileSize: audioStreamInfo.size.totalBytes,
          ),
        );
        addQueueItem(item.toMediaItem().copyWith(artist: "Autoplay"));
      } catch (e) {
        continue;
      }
    }
  }

  void clearQueue() {
    queueTitle.value = "";
    queue.value = [];
  }
}

class _PlaylistSession {
  _PlaylistSession({
    required this.itemCount,
    required this.playlistName,
    required this.resolveItem,
    this.maxQueued,
  });

  final int itemCount;
  final String playlistName;
  final int? maxQueued; // null = queue everything up front
  final Future<MediaItemWrapper?> Function(int index) resolveItem;

  // Memoized: a shuffle toggle or a stale fill never repeats network work.
  final Map<int, Future<MediaItemWrapper?>> _cache = {};
  Future<MediaItemWrapper?> resolve(int i) => _cache.putIfAbsent(i, () => resolveItem(i));

  List<int> pending = []; // original indices not yet queued, in play order
  final Set<int> upcoming = {}; // queued, not yet played
  final Set<int> done = {}; // current, played, or skipped as duplicate
  final Map<String, int> indexByMediaId = {};
  int? current;
  int version = 0; // bumped on every reorder; invalidates in-flight fills
  bool filling = false;
}
