import 'dart:async';

import 'package:bloc_presentation/bloc_presentation.dart';
import 'package:djsona_mobile/cubits/music_search_cubit/music_search_state.dart';
import 'package:djsona_mobile/services/audio_player_service.dart';
import 'package:djsona_mobile/services/search_api_provider.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/utils/debounce.dart';
import 'package:djsona_mobile/utils/local_storage_manager.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class MusicSearchCubit extends Cubit<MusicSearchState> with BlocPresentationMixin<MusicSearchState, MusicSearchEvent> {
  MusicSearchCubit(
    this._searchApiProvider,
    this._audioService,
    this._localStorageManager,
  ) : super(MusicSearchState());

  final SearchApiProvider _searchApiProvider;
  final AudioPlayerService _audioService;
  final LocalStorageManager _localStorageManager;

  StreamSubscription<List<SongItem>>? searchStream;
  final Debounce _debounce = Debounce();

  // Signature kept synchronous (onSearchChanged returns it directly): the
  // history disk read now runs as async I/O and emits as soon as it completes.
  void init() {
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final List<SongItem> history = await _localStorageManager.listHistory();
    // The cubit may have been closed while the folder was being read.
    if (isClosed) return;
    emit(
      state.copyWith(
        songList: history,
        isLoading: false,
        isClearHistoryShown: true,
        searchString: "",
      ),
    );
  }

  void onSongPressed(SongItem songItem) async {
    emit(state.copyWith(
      songLoadingId: () => songItem.id,
    ));
    try {
      await _audioService.playSong(songItem);
      // Awaited: the history write now completes before the loading flag clears.
      await _localStorageManager.addToHistory(songItem);
    } catch (e) {
      emitPresentation(SongPlaybackErrorEvent(songItem, e.toString()));
      rethrow;
    } finally {
      // The page may have been disposed while the song was starting.
      if (!isClosed) {
        emit(state.copyWith(
          songLoadingId: () => null,
        ));
      }
    }
  }

  void onSearchChanged(String? text) {
    searchStream?.cancel();

    if (StringUtils.isEmpty(text)) return init();

    emit(state.copyWith(isLoading: true, isClearHistoryShown: false));
    searchStream = _debounce(
      () => _searchApiProvider.searchByText(text!).asStream().listen((songList) {
        emit(state.copyWith(
          songList: songList,
          isLoading: false,
          searchString: text,
        ));
      }),
    );
  }

  Future<void> clearHistory() async {
    // Awaited so init() reloads an already-cleared folder.
    await _localStorageManager.clearHistory();
    init();
  }

  @override
  Future<void> close() {
    // Cancel any in-flight search and the pending debounce timer so nothing
    // can emit on an already-closed cubit.
    searchStream?.cancel();
    _debounce.dispose();
    return super.close();
  }
}

class SongPlaybackErrorEvent extends MusicSearchEvent {
  final SongItem songItem;
  final String errorMessage;

  SongPlaybackErrorEvent(this.songItem, this.errorMessage);
}

class MusicSearchEvent {}
