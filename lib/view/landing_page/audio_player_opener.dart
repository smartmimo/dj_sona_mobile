import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:djsona_mobile/constants/layout_constants.dart';
import 'package:djsona_mobile/services/audio_player_service.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/view/landing_page/audio_player_widget.dart';
import 'package:material_ui/material_ui.dart' hide SearchBar;

class AudioPlayerOpener extends StatefulWidget {
  const AudioPlayerOpener({super.key});

  static const double defaultBoxHeight = LayoutConstants.playerCollapsedHeight;
  static const double openedBoxHeight = LayoutConstants.playerExpandedHeight;

  @override
  State<AudioPlayerOpener> createState() => _AudioPlayerOpenerState();
}

class _AudioPlayerOpenerState extends State<AudioPlayerOpener> {
  static const double _heightToTriggerOpen = 200;
  static const double _shakeOffset = 20;
  static const Duration _animationDuration = Duration(milliseconds: 300);

  late final AudioPlayerService _audioService = serviceLocator.get<AudioPlayerService>();

  StreamSubscription<MediaItem?>? _mediaItemSub;
  StreamSubscription<PlaybackState>? _playbackStateSub;
  Timer? _shakeTimer;
  Timer? _positionTicker;

  MediaItem? _mediaItem;
  PlaybackState? _playbackState;
  double _boxHeight = AudioPlayerOpener.defaultBoxHeight;
  bool _isBarDragging = false;

  /// True once the current gesture has already opened/closed the player,
  /// so the remaining drag events of that gesture are ignored.
  bool _isGestureConsumed = false;

  bool get _isOpen => _boxHeight > _heightToTriggerOpen;

  bool get _isHidden => _playbackState == null || _mediaItem == null || _playbackState!.processingState == AudioProcessingState.idle;

  @override
  void initState() {
    super.initState();
    _mediaItemSub = _audioService.mediaItem.stream.listen((mediaItem) {
      if (mounted) setState(() => _mediaItem = mediaItem);
    });
    _playbackStateSub = _audioService.playbackState.stream.listen((state) {
      if (mounted) setState(() => _playbackState = state);
      _syncPositionTicker();
    });
  }

  @override
  void dispose() {
    _mediaItemSub?.cancel();
    _playbackStateSub?.cancel();
    _shakeTimer?.cancel();
    _positionTicker?.cancel();
    super.dispose();
  }

  // PlaybackState.position is an extrapolated snapshot (updatePosition +
  // elapsed wall time) that is only re-evaluated when this widget rebuilds.
  // The playbackState stream is piped from just_audio's playbackEventStream,
  // but on Android that stream is driven by ExoPlayer's buffer watcher,
  // which only sends an event when the buffered position changes: events
  // flow while the download buffer is growing (song start, catch-up after a
  // stall) — which is why the time ticks steadily right after a song starts
  // — but stop once the buffer saturates and the playhead moves through
  // already-buffered data, freezing the displayed time until an unrelated
  // rebuild (shake animation, song skip) re-evaluates the projection.
  // just_audio's real periodic ticker is positionStream, which this app
  // never subscribes to. This timer rebuilds once per second while playing
  // so the time and progress bar keep advancing regardless of buffer
  // dynamics. The service is deliberately not fed high-frequency
  // PlaybackStates: every add would flood the Android notification.
  void _syncPositionTicker() {
    // Only tick during steady playback: while buffering/loading the real
    // position is frozen and the extrapolation would over-report; the next
    // discrete event (buffering ended) emits a fresh state that corrects
    // the display, and pausing stops the tick so the time stays put.
    final bool shouldTick = _playbackState?.playing == true &&
        _playbackState?.processingState == AudioProcessingState.ready;
    if (shouldTick) {
      _positionTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _positionTicker?.cancel();
      _positionTicker = null;
    }
  }

  // --- Gesture handling ---

  void _onVerticalDragStart(DragStartDetails _) {
    _shakeTimer?.cancel();
    if (_isOpen) {
      _isGestureConsumed = true;
      _closeAudioPlayer();
    } else {
      setState(() => _isBarDragging = true);
    }
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_isGestureConsumed) return;

    final double newHeight = (_boxHeight - details.delta.dy)
        .clamp(
          AudioPlayerOpener.defaultBoxHeight,
          AudioPlayerOpener.openedBoxHeight,
        )
        .toDouble();

    if (newHeight > _heightToTriggerOpen) {
      _isGestureConsumed = true;
      _openAudioPlayer();
      return;
    }

    setState(() => _boxHeight = newHeight);
  }

  void _onVerticalDragEnd(DragEndDetails _) => _finishDrag();

  void _onVerticalDragCancel() => _finishDrag();

  void _finishDrag() {
    _isGestureConsumed = false;
    if (_isOpen) return;
    setState(() {
      _isBarDragging = false;
      _boxHeight = AudioPlayerOpener.defaultBoxHeight;
    });
  }

  // --- Open / close / shake ---

  void _openAudioPlayer() {
    setState(() {
      _isBarDragging = false;
      _boxHeight = AudioPlayerOpener.openedBoxHeight;
    });
  }

  void _closeAudioPlayer() {
    setState(() {
      _isBarDragging = false;
      _boxHeight = AudioPlayerOpener.defaultBoxHeight;
    });
  }

  void _triggerShakeAnimation() {
    // if (_isOpen) return;
    final double initialHeight = _isOpen ? AudioPlayerOpener.openedBoxHeight : AudioPlayerOpener.defaultBoxHeight;
    _shakeTimer?.cancel();
    setState(() => _boxHeight = initialHeight + _shakeOffset);
    _shakeTimer = Timer(_animationDuration, () {
      if (mounted) setState(() => _boxHeight = initialHeight);
    });
  }

  // --- Build ---

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onVerticalDragStart: _onVerticalDragStart,
      onVerticalDragUpdate: _onVerticalDragUpdate,
      onVerticalDragEnd: _onVerticalDragEnd,
      onVerticalDragCancel: _onVerticalDragCancel,
      onTap: _triggerShakeAnimation,
      child: _buildAnimatedPlayer(),
    );
  }

  Widget _buildAnimatedPlayer() {
    final bool isHidden = _isHidden;
    return AnimatedContainer(
      duration: _isBarDragging ? Duration.zero : _animationDuration,
      height: isHidden ? 0 : _boxHeight,
      curve: Curves.easeInOut,
      child: isHidden
          ? const SizedBox.shrink()
          : AudioPlayerWidget(
              state: _playbackState!,
              mediaItem: _mediaItem!,
            ),
    );
  }
}
