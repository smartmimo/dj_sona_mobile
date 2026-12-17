import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/services/audio_player_service.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/types/media_item_wrapper.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/utils/theme_utils/elements_spacing_extension.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:auto_route/auto_route.dart';
import 'package:djsona_mobile/view/landing_page/seeker_widget.dart';
import 'package:djsona_mobile/view/shared_components/add_song_to_playlist_widget.dart';
import 'package:djsona_mobile/view/shared_components/network_img.dart';
import 'package:djsona_mobile/view/shared_components/popup_dialog_layout.dart';

/// Persistent transport bar for tablet and desktop.
///
/// Replaces the mobile player, which is a bar the user has to discover can be
/// dragged vertically to reveal its controls. A mouse gives no such hint, so on
/// wide screens every control is visible at once: artwork and title on the
/// left, shuffle / previous / play-pause / next / repeat and the seek bar in
/// the middle, like and queue status on the right.
///
/// The bar collapses to zero height while nothing is loaded, so an idle app
/// does not reserve space for a player.
class DesktopAudioPlayerBar extends StatefulWidget {
  const DesktopAudioPlayerBar({super.key});

  @override
  State<DesktopAudioPlayerBar> createState() => _DesktopAudioPlayerBarState();
}

class _DesktopAudioPlayerBarState extends State<DesktopAudioPlayerBar> {
  late final AudioPlayerService _audioService = serviceLocator.get<AudioPlayerService>();
  final AppStateCubit _appStateCubit = serviceLocator.get<AppStateCubit>();

  StreamSubscription<MediaItem?>? _mediaItemSub;
  StreamSubscription<PlaybackState>? _playbackStateSub;
  Timer? _positionTicker;

  MediaItem? _mediaItem;
  PlaybackState? _playbackState;

  /// Width reserved for the like / queue actions on the right.
  static const double _actionsWidth = 104;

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
    _positionTicker?.cancel();
    super.dispose();
  }

  // PlaybackState.position is an extrapolated snapshot that is only
  // re-evaluated when this widget rebuilds, and the underlying stream is driven
  // by buffer dynamics: events stop once the buffer saturates, freezing the
  // displayed time. This timer rebuilds once per second while playing so the
  // clock and the seek bar keep advancing. It is deliberately off while
  // buffering or paused, where the real position is not moving.
  // (Same reasoning as the mobile player opener.)
  void _syncPositionTicker() {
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

  bool get _isHidden =>
      _playbackState == null ||
      _mediaItem == null ||
      _playbackState!.processingState == AudioProcessingState.idle;

  @override
  Widget build(BuildContext context) {
    final ResponsiveMetrics metrics = context.responsive;
    final bool isHidden = _isHidden;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      height: isHidden ? 0 : metrics.playerBarHeight,
      child: isHidden
          ? const SizedBox.shrink()
          : Container(
              color: Theme.of(context).colorScheme.primary,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: LayoutBuilder(
                builder: (context, constraints) => _buildBar(context, constraints.maxWidth),
              ),
            ),
    );
  }

  Widget _buildBar(BuildContext context, double availableWidth) {
    // The metadata column takes a share of the width rather than a fixed value:
    // a 1024px desktop behind an expanded sidebar has ~770px left, and a fixed
    // 320px would squeeze the transport controls into nothing.
    final double nowPlayingWidth = (availableWidth * 0.3).clamp(180.0, 340.0);

    final MediaItemWrapper item = MediaItemWrapper.fromMediaItem(_mediaItem!);
    final PlaybackState state = _playbackState!;

    return Row(
      children: [
        SizedBox(width: nowPlayingWidth, child: _getNowPlaying(context, item)),
        const SizedBox(width: 16),
        Expanded(child: _getTransport(context, state, item)),
        const SizedBox(width: 16),
        SizedBox(width: _actionsWidth, child: _getActions(context, item)),
      ],
    );
  }

  // --- Left: artwork and metadata ---

  Widget _getNowPlaying(BuildContext context, MediaItemWrapper item) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        ClipRRect(
          borderRadius: StyleConstants.radius8,
          child: NetworkImg(
            item.artUri?.toString() ?? "",
            width: 56,
            height: 56,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Ellipsis rather than the mobile marquee: on a fixed column a
              // scrolling title is distracting, and the tooltip carries the
              // full text on hover.
              Tooltip(
                message: item.title,
                waitDuration: const Duration(milliseconds: 500),
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyLBold.copyWith(color: ColorConstants.white),
                ),
              ),
              if (item.artist != null && item.artist!.isNotEmpty)
                Text(
                  item.artist!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyM.copyWith(
                    color: ColorConstants.white.withValues(alpha: 0.75),
                  ),
                ),
            ].withVerticalElementsSpacing(2),
          ),
        ),
      ],
    );
  }

  // --- Middle: transport controls and seek bar ---

  Widget _getTransport(BuildContext context, PlaybackState state, MediaItemWrapper item) {
    final Duration? duration = item.duration;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _getTransportButtons(context, state),
        if (duration != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SeekerWidget(
              seek: _audioService.seek,
              totalDuration: duration,
              currentDuration: state.position,
              bufferedDuration: state.bufferedPosition,
              seekerHeight: 5,
            ),
          ),
      ],
    );
  }

  Widget _getTransportButtons(BuildContext context, PlaybackState state) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _getModeButton(
          context,
          iconData: IconConstants.shuffle,
          tooltip: "Shuffle",
          isActive: state.shuffleMode != AudioServiceShuffleMode.none,
          onPressed: () => _audioService.setShuffleMode(
            state.shuffleMode != AudioServiceShuffleMode.none
                ? AudioServiceShuffleMode.none
                : AudioServiceShuffleMode.all,
          ),
        ),
        Row(
          children: [
            _getSkipButton(
              context,
              iconData: IconConstants.previous,
              tooltip: "Previous",
              onPressed: _audioService.skipToPrevious,
            ),
            _getPlayPauseButton(context, state),
            _getSkipButton(
              context,
              iconData: IconConstants.next,
              tooltip: "Next",
              onPressed: _audioService.skipToNext,
            ),
          ].withHorizontalElementsSpacing(8),
        ),
        _getModeButton(
          context,
          iconData: IconConstants.swap,
          tooltip: "Repeat",
          isActive: state.repeatMode != AudioServiceRepeatMode.none,
          onPressed: () => _audioService.setRepeatMode(
            state.repeatMode != AudioServiceRepeatMode.none
                ? AudioServiceRepeatMode.none
                : AudioServiceRepeatMode.all,
          ),
        ),
      ],
    );
  }

  Widget _getPlayPauseButton(BuildContext context, PlaybackState state) {
    final bool isCompleted = state.processingState == AudioProcessingState.completed;
    final bool isPlaying = state.playing;

    return Tooltip(
      message: isCompleted ? "Replay" : isPlaying ? "Pause" : "Play",
      waitDuration: const Duration(milliseconds: 500),
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: ColorConstants.white,
          shape: BoxShape.circle,
          border: Border.all(color: Theme.of(context).colorScheme.secondary, width: 2),
          boxShadow: StyleConstants.standardShadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.hardEdge,
          child: IconButton(
            icon: Icon(
              isCompleted
                  ? Icons.replay_rounded
                  : isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
              size: 30,
              color: Theme.of(context).colorScheme.primary,
            ),
            onPressed: isCompleted
                ? _audioService.replay
                : isPlaying
                    ? _audioService.pause
                    : _audioService.play,
            padding: EdgeInsets.zero,
            splashColor: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.5),
            splashRadius: 1000,
          ),
        ),
      ),
    );
  }

  Widget _getSkipButton(BuildContext context, {required IconData iconData, required String tooltip, required VoidCallback onPressed}) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        clipBehavior: Clip.hardEdge,
        child: IconButton(
          icon: Icon(iconData, size: 30, color: ColorConstants.white),
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          splashColor: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.5),
          splashRadius: 20,
        ),
      ),
    );
  }

  Widget _getModeButton(
    BuildContext context, {
    required IconData iconData,
    required String tooltip,
    required bool isActive,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        clipBehavior: Clip.hardEdge,
        child: IconButton(
          icon: Icon(
            iconData,
            size: 20,
            // Active modes are tinted with the success green, matching the
            // mobile player so the two shells read the same.
            color: isActive ? ColorConstants.greenSuccess : ColorConstants.white.withValues(alpha: 0.85),
          ),
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          splashColor: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.5),
          splashRadius: 20,
        ),
      ),
    );
  }

  // --- Right: like and add to playlist ---

  Widget _getActions(BuildContext context, MediaItemWrapper item) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        _getActionIcon(
          context,
          iconData: IconConstants.addToPlaylist,
          tooltip: "Add to playlist",
          onPressed: () => _showAddToPlaylistDialog(context, item),
        ),
        const SizedBox(width: 8),
        _getLikeButton(context, item),
      ],
    );
  }

  Widget _getLikeButton(BuildContext context, MediaItemWrapper item) {
    // Only the liked-songs list affects this button, so unrelated app state
    // changes should not rebuild the whole player bar for it.
    return BlocBuilder<AppStateCubit, AppState>(
      bloc: _appStateCubit,
      buildWhen: (previous, current) => previous.playlistsAndLikedSongs != current.playlistsAndLikedSongs,
      builder: (context, state) {
        final SongItem songItem = SongItem.fromMediaItem(item);
        final bool isLiked = _appStateCubit.isSongLiked(songItem);

        return _getActionIcon(
          context,
          iconData: isLiked ? IconConstants.heartFilled : IconConstants.heart,
          tooltip: isLiked ? "Remove from liked songs" : "Like this song",
          iconColor: isLiked ? ColorConstants.errorRed : null,
          onPressed: () => _appStateCubit.toggleSongLike(songItem),
        );
      },
    );
  }

  Widget _getActionIcon(
    BuildContext context, {
    required IconData iconData,
    required String tooltip,
    required VoidCallback onPressed,
    Color? iconColor,
  }) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: ColorConstants.white,
          shape: BoxShape.circle,
          boxShadow: StyleConstants.standardShadow,
          border: Border.all(
            color: Theme.of(context).colorScheme.secondary,
            width: 2,
            strokeAlign: BorderSide.strokeAlignOutside,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.hardEdge,
          child: IconButton(
            padding: EdgeInsets.zero,
            onPressed: onPressed,
            icon: Icon(
              iconData,
              size: 18,
              color: iconColor ?? Theme.of(context).colorScheme.primary,
            ),
            splashColor: ColorConstants.blackish.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }

  void _showAddToPlaylistDialog(BuildContext context, MediaItemWrapper item) {
    showDialog(
      context: context,
      builder: (context) => GestureDetector(
        onTap: AutoRouter.of(context).pop,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: GestureDetector(
            onTap: () {},
            child: PopupDialogLayout(
              title: Text(
                "Add song to playlist",
                style: Theme.of(context).textTheme.heading5,
              ),
              margin: StyleConstants.edgeInsets8,
              padding: StyleConstants.edgeInsets8,
              headerBodySpacing: 0,
              body: AddSongToPlaylist(
                songItem: SongItem.fromMediaItem(item),
              ),
            ),
          ),
        ),
      ),
    );
  }
}