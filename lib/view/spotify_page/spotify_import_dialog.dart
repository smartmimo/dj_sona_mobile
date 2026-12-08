import 'package:auto_route/auto_route.dart';
import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_track.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';
import 'package:djsona_mobile/utils/theme_utils/elements_spacing_extension.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:djsona_mobile/view/shared_components/button_master.dart';
import 'package:djsona_mobile/view/shared_components/network_img.dart';
import 'package:material_ui/material_ui.dart';

class SpotifyImportDialog extends StatefulWidget {
  final SpotifyPlaylist playlist;
  final List<SpotifyTrack> tracks;

  final Future<List<SongItem>> Function(
    List<SpotifyTrack> trackList, {
    int concurrency,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) importSpotifyPlaylist;

  const SpotifyImportDialog({
    super.key,
    required this.playlist,
    required this.tracks,
    required this.importSpotifyPlaylist,
  });

  @override
  State<SpotifyImportDialog> createState() => _SpotifyImportDialogState();
}

enum _ImportPhase { confirm, importing, failed }

class _SpotifyImportDialogState extends State<SpotifyImportDialog> {
  static const double _coverSize = 56;

  _ImportPhase _phase = _ImportPhase.confirm;
  int _done = 0;
  bool _cancelled = false;
  String _errorMessage = '';

  int get _total => widget.tracks.length;

  @override
  void dispose() {
    // Closing the dialog by any route (back gesture, barrier tap) stops the workers.
    _cancelled = true;
    super.dispose();
  }

  Future<void> _startImport() async {
    setState(() {
      _phase = _ImportPhase.importing;
      _done = 0;
      _cancelled = false;
    });

    try {
      final songs = await widget.importSpotifyPlaylist(
        widget.tracks,
        onProgress: (done, total) {
          if (!mounted || _cancelled) return;
          setState(() => _done = done);
        },
        isCancelled: () => _cancelled,
      );

      if (!mounted || _cancelled) return;

      if (songs.isEmpty) {
        setState(() {
          _errorMessage = 'None of the tracks could be matched.';
          _phase = _ImportPhase.failed;
        });
        return;
      }

      AutoRouter.of(context).pop(songs); // the caller receives List<SongItem>
    } catch (_) {
      if (!mounted || _cancelled) return;
      setState(() {
        _errorMessage = 'Something went wrong during the import.';
        _phase = _ImportPhase.failed;
      });
    }
  }

  void _cancel() {
    _cancelled = true;
    AutoRouter.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _getPlaylistHeader(context),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: KeyedSubtree(
              key: ValueKey(_phase),
              child: switch (_phase) {
                _ImportPhase.confirm => _getConfirmContent(context),
                _ImportPhase.importing => _getProgressContent(context),
                _ImportPhase.failed => _getFailedContent(context),
              },
            ),
          ),
        ),
      ].withVerticalElementsSpacing(16),
    );
  }

  // Same look as _LibraryTile: cover, title, "Playlist • owner".
  Widget _getPlaylistHeader(BuildContext context) {
    final theme = Theme.of(context);
    final SpotifyUserDetails? owner = widget.playlist.owner;

    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: NetworkImg(
            widget.playlist.images.firstOrNull?.url,
            width: _coverSize,
            height: _coverSize,
            fit: BoxFit.cover,
            defaultImageIcon: IconConstants.playlist,
            defaultImageIconColor: ColorConstants.white,
            defaultImageIconBackgroundColor: ColorConstants.spotifyGreen,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyXLBold.copyWith(color: ColorConstants.spotifyBlack),
              ),
              Text(
                owner == null ? 'Playlist' : 'Playlist • ${owner.displayName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyM.copyWith(
                  color: ColorConstants.spotifyBlack.withValues(alpha: 0.7),
                ),
              ),
            ].withVerticalElementsSpacing(2),
          ),
        ),
      ].withHorizontalElementsSpacing(12),
    );
  }

  Widget _getConfirmContent(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _total == 1 ? '1 track will be imported' : '$_total tracks will be imported',
          style: theme.textTheme.bodyLBold.copyWith(color: ColorConstants.spotifyBlack),
        ),
        Text(
          'Are you sure you want to proceed? This might take a while.',
          style: theme.textTheme.bodyL.copyWith(color: ColorConstants.spotifyBlack),
        ),
        Row(
          children: [
            Expanded(
              child: ButtonMaster.outlined(
                text: "Cancel",
                onPressed: AutoRouter.of(context).pop,
                prefixIcon: const Icon(IconConstants.close, size: 18),
              ),
            ),
            Expanded(
              child: ButtonMaster(
                text: "Import",
                // Nothing to import means nothing to confirm.
                onPressed: _startImport,
                prefixIcon: const Icon(IconConstants.playlist, size: 18),
                filledColor: ColorConstants.spotifyGreen,
              ),
            ),
          ].withHorizontalElementsSpacing(12),
        ),
      ].withVerticalElementsSpacing(12),
    );
  }

  Widget _getProgressContent(BuildContext context) {
    final theme = Theme.of(context);
    final progress = _total == 0 ? 0.0 : _done / _total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Importing $_done / $_total',
              style: theme.textTheme.bodyLBold.copyWith(color: ColorConstants.spotifyBlack),
            ),
            Text(
              '${(progress * 100).round()}%',
              style: theme.textTheme.bodyLBold.copyWith(color: ColorConstants.spotifyGreen),
            ),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            color: ColorConstants.spotifyGreen,
            backgroundColor: ColorConstants.spotifyGreen.withValues(alpha: 0.2),
          ),
        ),
        Text(
          'Keep this screen open until the import finishes.',
          style: theme.textTheme.bodyM.copyWith(
            color: ColorConstants.spotifyBlack.withValues(alpha: 0.7),
          ),
        ),
        ButtonMaster.outlined(
          text: "Cancel",
          onPressed: _cancel,
          prefixIcon: const Icon(IconConstants.close, size: 18),
        ),
      ].withVerticalElementsSpacing(12),
    );
  }

  Widget _getFailedContent(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _errorMessage,
          style: theme.textTheme.bodyLBold.copyWith(color: ColorConstants.spotifyBlack),
        ),
        Row(
          children: [
            Expanded(
              child: ButtonMaster.outlined(
                text: "Close",
                onPressed: AutoRouter.of(context).pop,
                prefixIcon: const Icon(IconConstants.close, size: 18),
              ),
            ),
            Expanded(
              child: ButtonMaster(
                text: "Try again",
                onPressed: _startImport,
                prefixIcon: const Icon(IconConstants.playlist, size: 18),
              ),
            ),
          ].withHorizontalElementsSpacing(12),
        ),
      ].withVerticalElementsSpacing(12),
    );
  }
}
