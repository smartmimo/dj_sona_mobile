import 'package:audio_service/audio_service.dart';
import 'package:auto_route/auto_route.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_cubit.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_state.dart';
import 'package:djsona_mobile/router/app_router.dart';
import 'package:djsona_mobile/services/audio_player_service.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_track.dart';
import 'package:djsona_mobile/utils/image_utils.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:djsona_mobile/utils/theme_utils/elements_spacing_extension.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:djsona_mobile/view/shared_components/appbar_widget.dart';
import 'package:djsona_mobile/view/shared_components/button_master.dart';
import 'package:djsona_mobile/view/shared_components/loading_widget.dart';
import 'package:djsona_mobile/view/shared_components/network_img.dart';
import 'package:djsona_mobile/view/shared_components/now_playing_bars.dart';
import 'package:djsona_mobile/view/shared_components/popup_dialog_layout.dart';
import 'package:djsona_mobile/view/shared_components/responsive/max_width_box.dart';
import 'package:djsona_mobile/view/shared_components/txt_field.dart';
import 'package:djsona_mobile/view/spotify_page/spotify_import_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class SpotifyPlaylistPage extends StatefulWidget {
  const SpotifyPlaylistPage({
    super.key,
    required this.spotifyCubit,
    required this.playlist,
  });

  final SpotifyCubit spotifyCubit;
  final SpotifyPlaylist playlist;

  // Kept on the widget class because _TrackCover (a separate widget below)
  // reads it for its cover size.
  static const double _trackPictureSize = 48;

  @override
  State<SpotifyPlaylistPage> createState() => _SpotifyPlaylistPageState();
}

class _SpotifyPlaylistPageState extends State<SpotifyPlaylistPage> {
  final _scroll = ScrollController();

  final AppStateCubit _appStateCubit = serviceLocator.get<AppStateCubit>();
  final AudioPlayerService _audioService = serviceLocator.get<AudioPlayerService>();

  static const double _textFieldIconsSize = 18;
  static const double _textFieldHeight = 40;
  static final TextEditingController _textController = TextEditingController();
  static const bool _importEnabled = false;

  @override
  void initState() {
    super.initState();
    // Kick off the track fetch once per page instance. It used to run as a
    // cascade side effect inside build(), which re-fetched the tracks on
    // every rebuild (getPlaylistTracks only short-circuits while a fetch for
    // the same playlist is already in flight).
    widget.spotifyCubit.getPlaylistTracks(widget.playlist.id);
  }

  @override
  void dispose() {
    // The scroll controller is owned by this State now, so it can be disposed.
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: widget.spotifyCubit,
      child: BlocBuilder<SpotifyCubit, SpotifyState>(
        buildWhen: (prev, curr) =>
            prev.playlistTracks != curr.playlistTracks ||
            prev.playlistTracksStatus != curr.playlistTracksStatus ||
            prev.playlistTracksFor != curr.playlistTracksFor ||
            prev.trackSearchQuery != curr.trackSearchQuery ||
            prev.selectedTracks != curr.selectedTracks,
        builder: _mapStateToWidget,
      ),
    );
  }

  Widget _mapStateToWidget(BuildContext context, SpotifyState state) {
    final ResponsiveMetrics metrics = context.responsive;
    return Scaffold(
      backgroundColor: ImageUtils.lightenColor(Theme.of(context).colorScheme.secondary, 0.6),
      resizeToAvoidBottomInset: false,
      appBar: AppBarWidget(
        height: metrics.appBarHeight,
        leading: _getAppBarIcon(context, state),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _getAppBarTitles(context, state),
            if (state.isLoggedIn) ...{
              _getPlayButton(context, state),
            },
          ],
        ),
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage("assets/images/dj_sona_icon.png"),
            opacity: 0.1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          // Capped and guttered here rather than inside each branch, so the
          // loading, failure and track-list states all share one width. The
          // track rows stay a single-column table (as on Spotify itself) rather
          // than becoming a grid: they are columns of a table, not cards.
          child: MaxWidthBox(
            maxWidth: metrics.contentMaxWidth,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: metrics.pagePadding),
              child: _getContent(context, state),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _getAppBarIcon(BuildContext context, SpotifyState state) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            if (state.isLoggedIn) ...{
              CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.secondary,
                child: ClipRRect(
                  borderRadius: StyleConstants.radius100,
                  child: NetworkImg(
                    state.userDetails?.images.firstOrNull?.url,
                    width: AppBarWidget.leadingSize,
                    height: AppBarWidget.leadingSize,
                    fit: BoxFit.cover,
                    defaultImageIcon: IconConstants.user,
                    defaultImageIconColor: ColorConstants.spotifyGreen,
                    defaultImageIconSize: AppBarWidget.leadingSize / 1.6,
                  ),
                ),
              ),
            },
            Container(
              width: AppBarWidget.leadingSize,
              height: AppBarWidget.leadingSize,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.6),
                boxShadow: StyleConstants.standardShadow,
                borderRadius: StyleConstants.radius100,
              ),
              child: InkWell(
                borderRadius: StyleConstants.radius100,
                onTap: AutoRouter.of(context).pop,
                splashColor: Theme.of(context).colorScheme.secondary,
                child: const Icon(
                  IconConstants.chevronLeft,
                  color: ColorConstants.spotifyBlack,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _getAppBarTitles(BuildContext context, SpotifyState state) {
    if (state.isLoggedIn) {
      return Flexible(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.playlist.name,
              style: Theme.of(context).textTheme.bodyXLBold.copyWith(color: ColorConstants.white),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              "${state.playlistTracksStatus == PlaylistTracksStatus.loaded ? state.playlistTracks.length : widget.playlist.totalTracks} songs${state.playlistTracksStatus == PlaylistTracksStatus.partially_loaded ? " (Loaded ${state.playlistTracks.length})" : ""}",
              style: Theme.of(context).textTheme.bodyLBold.copyWith(color: ColorConstants.paleGrey01),
            ),
          ].withVerticalElementsSpacing(4),
        ),
      );
    } else {
      return Text(
        "Spotify",
        style: Theme.of(context).textTheme.bodyXLBold.copyWith(color: ColorConstants.white),
      );
    }
  }

  Widget _getPlayButton(BuildContext context, SpotifyState spotifyState) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.5),
        borderRadius: StyleConstants.radius100,
        boxShadow: StyleConstants.standardShadow,
      ),
      width: AppBarWidget.leadingSize,
      height: AppBarWidget.leadingSize,
      child: BlocBuilder<AppStateCubit, AppState>(
        bloc: _appStateCubit,
        // The button only depends on this playlist's loading state.
        buildWhen: (previous, current) => previous.playlistLoadingName != current.playlistLoadingName,
        builder: (context, state) => state.playlistLoadingName == AppStateCubit.spotifyPlaylistNamePrefix + widget.playlist.name
            ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: LoadingWidget(color: ColorConstants.white),
                ),
              )
            : Material(
                type: MaterialType.transparency,
                shape: const CircleBorder(),
                clipBehavior: Clip.hardEdge,
                child: IconButton(
                  icon: const Icon(
                    Icons.play_arrow_rounded,
                    size: AppBarWidget.leadingSize / 1.6,
                    color: ColorConstants.white,
                  ),
                  onPressed: () => _appStateCubit.startSpotifyPlaylist(
                    playlist: widget.playlist,
                    tracks: spotifyState.playlistTracks,
                    audioService: _audioService,
                  ),
                  padding: EdgeInsets.zero,
                  splashColor: Theme.of(context).colorScheme.secondary,
                  splashRadius: AppBarWidget.leadingSize / 2,
                ),
              ),
      ),
    );
  }

  Widget _getContent(BuildContext context, SpotifyState state) {
    if (!state.isLoggedIn) {
      return const Center(child: Text('Log in to Spotify to see this playlist'));
    }

    final cubit = context.read<SpotifyCubit>();

    // Tracks in state may still belong to a previously opened playlist.
    final isThisPlaylist = state.playlistTracksFor == widget.playlist.id;
    final status = isThisPlaylist ? state.playlistTracksStatus : PlaylistTracksStatus.loading;

    switch (status) {
      case PlaylistTracksStatus.loading:
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                "Loading tracks, this may take a while for huge playlists (1000 tracks+)",
                style: Theme.of(context).textTheme.bodyLBold.copyWith(
                      color: ColorConstants.blackish,
                    ),
                textAlign: TextAlign.center,
              ),
              const CircularProgressIndicator(),
            ].withVerticalElementsSpacing(16),
          ),
        );

      case PlaylistTracksStatus.failure:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Could not load songs, retry below. If it doesn\'t work, you may need to login again',
                textAlign: TextAlign.center,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FilledButton(
                    onPressed: () => cubit.getPlaylistTracks(widget.playlist.id),
                    child: const Text('Retry'),
                  ),
                  FilledButton(
                    onPressed: () {
                      cubit.logout();
                      AutoRouter.of(context).popAndPush(SpotifyLoginWebviewRoute(cubit: cubit));
                    },
                    child: const Text('Relogin to Spotify'),
                  ),
                ].withHorizontalElementsSpacing(8),
              ),
            ].withVerticalElementsSpacing(12),
          ),
        );

      default:
        if (state.playlistTracks.isEmpty) {
          return const Center(child: Text('This playlist is empty'));
        }

        final tracks = cubit.getFilteredTracks();
        return Column(
          children: [
            _getSearchField(context, state, status),
            if (_importEnabled) ...{
              Padding(
                padding: StyleConstants.edgeInsetsH8,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _getSelectAllRow(context, state, status != PlaylistTracksStatus.partially_loaded),
                    if (state.selectedTracks.isNotEmpty)
                      SizedBox(
                        width: 160,
                        child: ButtonMaster(
                          textStyle: Theme.of(context).textTheme.bodyMBold.copyWith(color: ColorConstants.white),
                          prefixIcon: const Icon(
                            IconConstants.import,
                            color: ColorConstants.white,
                          ),
                          text: "Import selected",
                          onPressed: () => _onImportPressed(context, state.selectedTracks, widget.playlist),
                          isSecondary: true,
                        ),
                      ),
                  ],
                ),
              ),
              if (tracks.isNotEmpty && StringUtils.isNotEmpty(state.trackSearchQuery)) ...{
                _getSelectSearchResults(context, state, status != PlaylistTracksStatus.partially_loaded),
              },
            },
            _getSongList(context, state),
          ].withVerticalElementsSpacing(8),
        );
    }
  }

  BlocBuilder<AppStateCubit, AppState> _getSongList(BuildContext context, SpotifyState state) {
    final SpotifyCubit cubit = BlocProvider.of<SpotifyCubit>(context);
    final Function(SpotifyTrack) onTap = _importEnabled
        ? (item) => cubit.toggleTrackSelection(item)
        : (item) => _appStateCubit.startSpotifyPlaylist(
              playlist: widget.playlist,
              tracks: state.playlistTracks,
              startAt: state.playlistTracks.indexWhere((SpotifyTrack el) => el.id == item.id),
              audioService: _audioService,
            );

    final List<SpotifyTrack> tracks = cubit.getFilteredTracks();
    return BlocBuilder<AppStateCubit, AppState>(
      bloc: _appStateCubit,
      buildWhen: (previous, current) => previous.connectivityResult != current.connectivityResult,
      builder: (context, appState) => Expanded(
        child: RefreshIndicator(
          onRefresh: appState.connectivityResult == ConnectivityResult.none ? Future.value : () => cubit.getPlaylistTracks(widget.playlist.id),
          child: Scrollbar(
            controller: _scroll,
            interactive: true,
            thumbVisibility: true,
            thickness: 8,
            radius: const Radius.circular(4),
            child: StreamBuilder<MediaItem?>(
              stream: _audioService.mediaItem,
              builder: (context, snapshot) {
                final MediaItem? currentlyPlaying = snapshot.data;
                return ListView.builder(
                  controller: _scroll,
                  itemCount: tracks.length + (state.playlistTracksStatus == PlaylistTracksStatus.partially_loaded ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i >= tracks.length) const LoadingWidget();
                    return _TrackTile(
                      item: tracks[i],
                      readOnly: appState.connectivityResult == ConnectivityResult.none,
                      isSelected: cubit.isSelected(tracks[i]),
                      importEnabled: _importEnabled,
                      onTap: onTap,
                      audioService: currentlyPlaying?.extras?["spotifyId"] == tracks[i].id ? _audioService : null,
                      isPlaying: currentlyPlaying?.extras?["spotifyId"] == tracks[i].id,
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _getSearchField(BuildContext context, SpotifyState state, PlaylistTracksStatus status) {
    return Padding(
      // Horizontal gutter comes from the page wrapper; only the top offset and
      // the gap to the list below are left to the search field itself.
      padding: const EdgeInsets.only(top: 8),
      child: TxtFormField(
        controller: _textController,
        hintText: "By name or artist",
        prefixIcon: const Icon(IconConstants.search, size: _textFieldIconsSize),
        suffixIcon: _getTextFieldSuffixIcon(context, state),
        borderRadius: StyleConstants.radius100,
        borderColor: ColorConstants.spotifyGreen,
        textFieldHeight: _textFieldHeight,
        padding: StyleConstants.edgeInsetsH8,
        onChanged: BlocProvider.of<SpotifyCubit>(context).onTrackSearchChanged,
        borderWidth: 2,
        textAndIconsSpacing: 4,
        readOnly: status == PlaylistTracksStatus.partially_loaded,
      ),
    );
  }

  Widget _getSelectAllRow(
    BuildContext context,
    SpotifyState state,
    bool enabled,
  ) {
    final SpotifyCubit cubit = BlocProvider.of<SpotifyCubit>(context);
    final selectedCount = state.selectedTracks.length;
    final tracks = state.playlistTracks;
    final allSelected = tracks.isNotEmpty && selectedCount == tracks.length;

    return Row(
      children: [
        Checkbox(
          tristate: true,
          // true = all, null = some (dash), false = none
          value: allSelected ? true : (selectedCount == 0 ? false : null),
          activeColor: ColorConstants.spotifyGreen,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onChanged: enabled ? (_) => allSelected ? cubit.unselectAll() : cubit.selectAll() : null,
        ),
        Text(
          selectedCount == 0 ? 'Select all' : '$selectedCount selected',
          style: Theme.of(context).textTheme.bodyLBold.copyWith(color: ColorConstants.spotifyBlack),
        ),
      ].withHorizontalElementsSpacing(12),
    );
  }

  Widget _getSelectSearchResults(
    BuildContext context,
    SpotifyState state,
    bool enabled,
  ) {
    final SpotifyCubit cubit = BlocProvider.of<SpotifyCubit>(context);
    final tracks = cubit.getFilteredTracks();
    final selectedCount = state.selectedTracks.where((element) => tracks.contains(element)).length;
    final allSelected = tracks.where((e) => !cubit.isSelected(e)).isEmpty;

    return Padding(
      padding: StyleConstants.edgeInsetsH16,
      child: Row(
        children: [
          Checkbox(
            tristate: true,
            // true = all, null = some (dash), false = none
            value: allSelected ? true : (selectedCount == 0 ? false : null),
            activeColor: ColorConstants.spotifyGreen,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: enabled ? (_) => allSelected ? cubit.unselectItems(tracks) : cubit.selectItems(tracks) : null,
          ),
          Text(
            'Select visible search results',
            style: Theme.of(context).textTheme.bodyLBold.copyWith(color: ColorConstants.spotifyBlack),
          ),
        ].withHorizontalElementsSpacing(12),
      ),
    );
  }

  Widget _getTextFieldSuffixIcon(BuildContext context, SpotifyState state) {
    return Material(
      type: MaterialType.transparency,
      shape: const CircleBorder(),
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: _textFieldIconsSize,
        height: _textFieldIconsSize,
        child: IconButton(
          padding: EdgeInsets.zero,
          onPressed: () {
            _textController.clear();
            FocusScope.of(context).unfocus();
            BlocProvider.of<SpotifyCubit>(context).onTrackSearchChanged(StringUtils.emptyString);
          },
          icon: const Icon(IconConstants.close, size: _textFieldIconsSize),
          splashColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
        ),
      ),
    );
  }

  void _onImportPressed(BuildContext context, List<SpotifyTrack> selectedTracks, SpotifyPlaylist playlist) {
    showDialog<List<SongItem>?>(
      context: context,
      builder: (_) => PopupDialogLayout(
        title: Text("Import playlist to DJ sona", style: Theme.of(context).textTheme.bodyLBold.copyWith(color: ColorConstants.spotifyBlack)),
        body: SpotifyImportDialog(
          playlist: playlist,
          tracks: selectedTracks,
          importSpotifyPlaylist: BlocProvider.of<SpotifyCubit>(context).importSpotifyPlaylist,
        ),
      ),
    ).then((songItems) {
      if (songItems == null) return;
      _appStateCubit.addItemsToPlaylist(playlistName: playlist.name, items: songItems);
    });
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    required this.item,
    this.isPlaying = false,
    this.audioService,
    this.readOnly = false,
    this.isSelected = false,
    required this.importEnabled,
    required this.onTap,
  });
  final SpotifyTrack item;
  final bool readOnly;
  final bool isPlaying;
  final AudioPlayerService? audioService;
  final bool isSelected;
  final bool importEnabled;
  final Function(SpotifyTrack) onTap;

  @override
  Widget build(BuildContext context) {
    final track = item; // null entries are filtered in the cubit
    final theme = Theme.of(context);
    final unavailable = readOnly;

    final subtitleStyle = theme.textTheme.bodyM.copyWith(
      color: ColorConstants.spotifyBlack.withValues(alpha: 0.7),
    );

    return InkWell(
      onTap: () => onTap(item),
      child: Opacity(
        opacity: unavailable ? 0.5 : 1,
        child: Padding(
          padding: StyleConstants.edgeInsets8,
          child: Row(
            children: [
              if (importEnabled) ...{
                Checkbox(
                  value: isSelected,
                  onChanged: (_) => BlocProvider.of<SpotifyCubit>(context).toggleTrackSelection(item),
                  activeColor: ColorConstants.spotifyGreen,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              },
              _TrackCover(url: track.coverUrl),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (isPlaying) ...{
                          StreamBuilder(
                            stream: audioService?.playbackState,
                            builder: (context, snapshot) => NowPlayingBars(
                              isPlaying: snapshot.data?.playing ?? true,
                              color: ColorConstants.spotifyGreen,
                              size: 12,
                            ),
                          )
                        },
                        Text(
                          track.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyXLBold.copyWith(color: isPlaying ? ColorConstants.spotifyGreen : ColorConstants.spotifyBlack),
                        ),
                      ].withHorizontalElementsSpacing(4),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (track.explicit) ...[
                          const _ExplicitBadge(),
                        ],
                        Expanded(
                          child: Text(
                            track.artistNames,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: subtitleStyle,
                          ),
                        ),
                      ].withHorizontalElementsSpacing(4),
                    ),
                  ],
                ),
              ),
              Text(track.durationLabel, style: subtitleStyle),
            ].withHorizontalElementsSpacing(12),
          ),
        ),
      ),
    );
  }
}

class _TrackCover extends StatelessWidget {
  const _TrackCover({this.url});
  final String? url;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: NetworkImg(
        url,
        width: SpotifyPlaylistPage._trackPictureSize,
        height: SpotifyPlaylistPage._trackPictureSize,
        defaultImageIcon: IconConstants.playlist,
        defaultImageIconColor: ColorConstants.white,
        defaultImageIconBackgroundColor: ColorConstants.spotifyGreen,
      ),
    );
  }
}

class _ExplicitBadge extends StatelessWidget {
  const _ExplicitBadge();
  static const double size = 16;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ColorConstants.lightGrey,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Align(
        alignment: AlignmentGeometry.center,
        child: Text(
          'E',
          style: Theme.of(context).textTheme.bodySBold.copyWith(color: ImageUtils.lightenColor(Theme.of(context).colorScheme.secondary, 0.6)),
        ),
      ),
    );
  }
}
