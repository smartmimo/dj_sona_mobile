import 'package:auto_route/auto_route.dart';
import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/router/app_router.dart';
import 'package:djsona_mobile/services/audio_player_service.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/utils/image_utils.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/utils/theme_utils/elements_spacing_extension.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:djsona_mobile/view/shared_components/add_playlist_widget.dart';
import 'package:djsona_mobile/view/shared_components/appbar_widget.dart';
import 'package:djsona_mobile/view/shared_components/playlist_card.dart';
import 'package:djsona_mobile/view/shared_components/popup_dialog_layout.dart';
import 'package:djsona_mobile/view/shared_components/responsive/max_width_box.dart';
import 'package:djsona_mobile/view/shared_components/responsive/responsive_card_list.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class PlaylistsPage extends StatelessWidget {
  PlaylistsPage({super.key});
  final AppStateCubit _appStateCubit = serviceLocator.get<AppStateCubit>();
  final AudioPlayerService audioService = serviceLocator.get<AudioPlayerService>();

  @override
  Widget build(context) {
    return BlocBuilder<AppStateCubit, AppState>(
      bloc: _appStateCubit,
      // The page only renders the playlist list and per-playlist loading state;
      // theme/connectivity changes are handled by nested widgets.
      buildWhen: (previous, current) =>
          previous.playlistsAndLikedSongs != current.playlistsAndLikedSongs ||
          previous.playlistLoadingName != current.playlistLoadingName,
      builder: _mapStateToWidget,
    );
  }

  Widget _mapStateToWidget(BuildContext context, AppState state) {
    return Scaffold(
      backgroundColor: ImageUtils.lightenColor(Theme.of(context).colorScheme.secondary, 0.6),
      resizeToAvoidBottomInset: false,
      appBar: AppBarWidget(
        height: context.responsive.appBarHeight,
        content: _getAppBarContent(context, state),
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage("assets/images/dj_sona_icon.png"),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: _getContent(context, state),
        ),
      ),
    );
  }

  Widget _getAppBarContent(BuildContext context, AppState state) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _getAppBarTitles(context, state),
        _getNewPlaylistButton(context),
      ],
    );
  }

  Column _getAppBarTitles(BuildContext context, AppState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Your playlists",
          style: Theme.of(context).textTheme.bodyXLBold.copyWith(color: ColorConstants.white),
        ),
        Text(
          "${state.playlists.length} playlists",
          style: Theme.of(context).textTheme.bodyLBold.copyWith(color: ColorConstants.paleGrey01),
        ),
      ].withVerticalElementsSpacing(4),
    );
  }

  Widget _getNewPlaylistButton(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.5),
        borderRadius: StyleConstants.radius100,
        boxShadow: StyleConstants.standardShadow,
      ),
      width: AppBarWidget.leadingSize,
      height: AppBarWidget.leadingSize,
      child: Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        clipBehavior: Clip.hardEdge,
        child: IconButton(
          icon: const Icon(
            IconConstants.plus,
            size: AppBarWidget.leadingSize / 1.6,
            color: ColorConstants.white,
          ),
          onPressed: () => showDialog(
            context: context,
            builder: (context) => PopupDialogLayout(
              title: Text(
                "New playlist",
                style: Theme.of(context).textTheme.heading5.copyWith(
                      color: ColorConstants.blackish,
                    ),
              ),
              body: AddPlaylistWidget(onCreatePressed: _appStateCubit.newPlaylist),
            ),
          ),
          padding: EdgeInsets.zero,
          splashColor: Theme.of(context).colorScheme.secondary.withValues(alpha: 1),
          splashRadius: AppBarWidget.leadingSize / 2,
        ),
      ),
    );
  }

  Widget _getContent(BuildContext context, AppState state) {
    final ResponsiveMetrics metrics = context.responsive;
    // StreamBuilder on queueTitle so the "now playing" highlight refreshes when
    // playback starts or is cleared: reading queueTitle.value during build had
    // no listener attached and could go stale — e.g. playing a single song from
    // search clears the queue title without emitting any AppState change.
    return StreamBuilder<String>(
      stream: audioService.queueTitle,
      initialData: audioService.queueTitle.value,
      builder: (context, snapshot) {
        final String playingPlaylistName = snapshot.data ?? "";
        // One column on a phone, a grid from tablet up. The cards drop their
        // own horizontal margin here so the list owns the gutter and the
        // between-card spacing instead of adding it on top of the card's.
        return MaxWidthBox(
          maxWidth: metrics.contentMaxWidth,
          child: ResponsiveCardList(
            padding: EdgeInsets.fromLTRB(
              metrics.pagePadding,
              metrics.pagePadding,
              metrics.pagePadding,
              metrics.cardSpacing,
            ),
            itemCount: state.playlists.length,
            itemBuilder: (context, index) {
              return PlaylistCard(
                playlist: state.playlists[index],
                margin: EdgeInsets.zero,
                isCurrentlyPlaying: playingPlaylistName == state.playlists[index].name,
                onPressed: () {
                  context.navigateTo(
                    PlaylistScreenRoute(playlistName: state.playlists[index].name),
                  );
                },
                onDelete: () => _appStateCubit.deletePlaylist(state.playlists[index].name),
                isDisabled: state.playlists[index].songList.isEmpty,
                onPlay: () => _appStateCubit.startPlaylist(
                  playlistName: state.playlists[index].name,
                  audioService: audioService,
                ),
                isLoading: state.playlistLoadingName == state.playlists[index].name,
              );
            },
          ),
        );
      },
    );
  }
}
