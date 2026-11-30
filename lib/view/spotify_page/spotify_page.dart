import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_cubit.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_state.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/services/spotify_api_provider.dart';
import 'package:djsona_mobile/utils/image_utils.dart';
import 'package:djsona_mobile/utils/theme_utils/elements_spacing_extension.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:djsona_mobile/view/shared_components/appbar_widget.dart';
import 'package:djsona_mobile/view/shared_components/button_master.dart';
import 'package:djsona_mobile/view/shared_components/network_img.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class SpotifyPage extends StatelessWidget {
  const SpotifyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => SpotifyCubit(serviceLocator.get<SpotifyApiProvider>())..init(),
      child: BlocBuilder<SpotifyCubit, SpotifyState>(
        builder: _mapStateToWidget,
      ),
    );
  }

  Widget _mapStateToWidget(BuildContext context, SpotifyState state) {
    return Scaffold(
      backgroundColor: ImageUtils.lightenColor(Theme.of(context).colorScheme.secondary, 0.6),
      resizeToAvoidBottomInset: false,
      appBar: AppBarWidget(
        leading: _getAppBarIcon(context, state),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _getAppBarTitles(context, state),
            if (state.isLoggedIn) ...{
              _getLogoutButton(context),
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
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: _getContent(context, state),
        ),
      ),
    );
  }

  Widget? _getAppBarIcon(BuildContext context, SpotifyState state) {
    return state.isLoggedIn
        ? CircleAvatar(
            backgroundColor: Theme.of(context).colorScheme.secondary,
            child: ClipRRect(
              borderRadius: StyleConstants.radius100,
              child: NetworkImg(
                state.userDetails!.images.firstOrNull?.url,
                width: AppBarWidget.leadingSize,
                height: AppBarWidget.leadingSize,
                fit: BoxFit.cover,
              ),
            ),
          )
        : null;
  }

  Widget _getAppBarTitles(BuildContext context, SpotifyState state) {
    if (state.isLoggedIn) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            state.userDetails!.displayName ?? "",
            style: Theme.of(context).textTheme.bodyXLBold.copyWith(color: ColorConstants.white),
          ),
          Text(
            state.userDetails!.email ?? "",
            style: Theme.of(context).textTheme.bodyLBold.copyWith(color: ColorConstants.paleGrey01),
          ),
        ].withVerticalElementsSpacing(4),
      );
    } else {
      return Text(
        "Spotify",
        style: Theme.of(context).textTheme.bodyXLBold.copyWith(color: ColorConstants.white),
      );
    }
  }

  Widget _getLogoutButton(BuildContext context) {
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
            IconConstants.logOut,
            size: AppBarWidget.leadingSize / 1.6,
            color: ColorConstants.white,
          ),
          onPressed: BlocProvider.of<SpotifyCubit>(context).logout,
          padding: EdgeInsets.zero,
          splashColor: Theme.of(context).colorScheme.secondary.withValues(alpha: 1),
          splashRadius: AppBarWidget.leadingSize / 2,
        ),
      ),
    );
  }

  Widget _getContent(BuildContext context, SpotifyState state) {
    if (state.isLoggedIn) {
      return Padding(
        padding: StyleConstants.edgeInsets16,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Text(
              "Welcome to Spotify, ${state.userDetails?.displayName ?? ""}",
              style: Theme.of(context).textTheme.bodyXLBold.copyWith(color: ColorConstants.spotifyBlack),
            ),
            Text(
              "You can now enjoy your favorite music and playlists.",
              style: Theme.of(context).textTheme.bodyL.copyWith(color: ColorConstants.spotifyBlack),
            ),
          ].withVerticalElementsSpacing(16),
        ),
      );
    } else {
      return Padding(
        padding: StyleConstants.edgeInsets16,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Text(
              "Please login to spotify to continue",
              style: Theme.of(context).textTheme.bodyXLBold.copyWith(color: ColorConstants.spotifyBlack),
            ),
            ButtonMaster(
              filledColor: ColorConstants.spotifyGreen,
              text: "Login to Spotify",
              prefixIcon: const Icon(IconConstants.spotifyFilled, color: ColorConstants.white, size: 24),
              onPressed: context.read<SpotifyCubit>().init,
              isLoading: state.isLoading,
            ),
          ].withVerticalElementsSpacing(16),
        ),
      );
    }
  }
}
