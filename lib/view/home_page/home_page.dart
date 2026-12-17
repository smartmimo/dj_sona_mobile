import 'package:audio_service/audio_service.dart';
import 'package:bloc_presentation/bloc_presentation.dart';
import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/cubits/music_search_cubit/music_search_cubit.dart';
import 'package:djsona_mobile/cubits/music_search_cubit/music_search_state.dart';
import 'package:djsona_mobile/services/audio_player_service.dart';
import 'package:djsona_mobile/services/search_api_provider.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/utils/image_utils.dart';
import 'package:djsona_mobile/utils/local_storage_manager.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:djsona_mobile/view/home_page/search_appbar.dart';
import 'package:djsona_mobile/view/shared_components/appbar_widget.dart';
import 'package:djsona_mobile/view/shared_components/responsive/max_width_box.dart';
import 'package:djsona_mobile/view/shared_components/responsive/responsive_card_list.dart';
import 'package:djsona_mobile/view/shared_components/snack_bar_widget.dart';
import 'package:djsona_mobile/view/shared_components/song_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class HomePage extends StatelessWidget {
  HomePage({super.key});
  final AudioPlayerService audioService = serviceLocator.get<AudioPlayerService>();

  @override
  Widget build(context) {
    return BlocProvider(
      create: (_) => MusicSearchCubit(
        serviceLocator.get<SearchApiProvider>(),
        audioService,
        serviceLocator.get<LocalStorageManager>(),
      )..init(),
      child: BlocPresentationListener<MusicSearchCubit, MusicSearchEvent>(
        listener: (context, event) {
          switch (event) {
            case SongPlaybackErrorEvent():
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBarWidget.error(
                    context: context,
                    text: event.errorMessage,
                  ),
                );
          }
        },
      child: BlocBuilder<MusicSearchCubit, MusicSearchState>(
          // searchString is only read by the unused _getSearchString, so the
          // builder effectively depends on these four fields alone.
          buildWhen: (previous, current) =>
              previous.songList != current.songList ||
              previous.isLoading != current.isLoading ||
              previous.songLoadingId != current.songLoadingId ||
              previous.isClearHistoryShown != current.isClearHistoryShown,
          builder: _mapStateToWidget,
        ),
      ),
    );
  }

  Widget _mapStateToWidget(BuildContext context, MusicSearchState state) {
    final cubit = BlocProvider.of<MusicSearchCubit>(context);
    return Scaffold(
      backgroundColor: ImageUtils.lightenColor(Theme.of(context).colorScheme.secondary, 0.6),
      resizeToAvoidBottomInset: false,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: state.isClearHistoryShown ? _getClearHistoryButton(context) : null,
      appBar: AppBarWidget(
        height: context.responsive.appBarHeight,
        content: SearchAppbar(
          onChanged: cubit.onSearchChanged,
          isLoading: state.isLoading,
        ),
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
          // child: Column(
          //   children: [
          //     Padding(
          //       padding: StyleConstants.edgeInsetsH16T16,
          //       child: _getSearchString(context, state),
          //     ),
          //     Expanded(child: _getSongList(context, state)),
          //   ],
          // ),
          child: _getSongList(context, state),
        ),
      ),
    );
  }

  // ignore: unused_element
  Widget _getSearchString(BuildContext context, MusicSearchState state) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    if (StringUtils.isEmpty(state.searchString)) {
      return Container();
    }

    return RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: "Search results for: ",
            style: textTheme.bodyXL.copyWith(color: ColorConstants.blackish),
          ),
          TextSpan(
            text: state.searchString,
            style: textTheme.bodyXLBold.copyWith(color: ColorConstants.blackish, fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }

  Widget _getSongList(BuildContext context, MusicSearchState state) {
    final cubit = BlocProvider.of<MusicSearchCubit>(context);
    final ResponsiveMetrics metrics = context.responsive;
    return StreamBuilder<MediaItem?>(
      stream: audioService.mediaItem,
      builder: (context, snapshot) {
        final MediaItem? currentlyPlaying = snapshot.data;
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
            itemCount: state.songList.length,
            itemBuilder: (context, index) {
              return SongCard(
                songItem: state.songList[index],
                margin: EdgeInsets.zero,
                isCurrentlyPlaying: currentlyPlaying?.id == state.songList[index].id,
                isLoading: state.songLoadingId == state.songList[index].id,
                onPressed: state.songLoadingId == null ? () => cubit.onSongPressed(state.songList[index]) : null,
              );
            },
          ),
        );
      },
    );
  }

  Widget _getClearHistoryButton(BuildContext context) {
    return SizedBox(
      height: 30,
      child: FloatingActionButton.extended(
        icon: const Icon(
          IconConstants.delete,
          color: ColorConstants.white,
          size: 20,
        ),
        label: Text(
          "Clear history",
          style: Theme.of(context).textTheme.bodyL.copyWith(
                color: ColorConstants.white,
                letterSpacing: 0,
              ),
        ),
        extendedIconLabelSpacing: 8,
        extendedPadding: StyleConstants.edgeInsetsH16V8,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onPressed: BlocProvider.of<MusicSearchCubit>(context).clearHistory,
        backgroundColor: Theme.of(context).colorScheme.primary,
        shape: RoundedRectangleBorder(
          borderRadius: StyleConstants.radius46,
        ),
        elevation: 10,
      ),
    );
  }
}
