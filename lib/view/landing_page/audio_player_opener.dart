import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:djsona_mobile/services/audio_player_service.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/view/landing_page/audio_player_widget.dart';
import 'package:djsona_mobile/view/landing_page/landing_page.dart';
import 'package:material_ui/material_ui.dart' hide SearchBar;

class AudioPlayerOpener extends StatefulWidget {
  const AudioPlayerOpener({super.key});

  static const double defaultBoxHeight = LandingPage.bottomBarHeight;
  static const double openedBoxHeight = 300;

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
    });
  }

  @override
  void dispose() {
    _mediaItemSub?.cancel();
    _playbackStateSub?.cancel();
    _shakeTimer?.cancel();
    super.dispose();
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
