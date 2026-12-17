import 'package:auto_route/auto_route.dart';
import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_cubit.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_state.dart';
import 'package:djsona_mobile/router/app_router.dart';
import 'package:djsona_mobile/services/search_api_provider.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/services/spotify_webview_api_provider.dart';
import 'package:djsona_mobile/utils/image_utils.dart';
import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:djsona_mobile/utils/theme_utils/elements_spacing_extension.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:djsona_mobile/view/shared_components/appbar_widget.dart';
import 'package:djsona_mobile/view/shared_components/button_master.dart';
import 'package:djsona_mobile/view/shared_components/network_img.dart';
import 'package:djsona_mobile/view/shared_components/responsive/max_width_box.dart';
import 'package:djsona_mobile/view/spotify_page/spotify_playlists_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class SpotifyPage extends StatelessWidget {
  const SpotifyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      // The cubit is created once, when the provider is first built: creating
      // it inside build() allocated a fresh (unused, never closed) cubit on
      // every rebuild of this page.
      create: (context) {
        final SpotifyCubit cubit = SpotifyCubit(
          serviceLocator.get<SpotifyWebviewApiProvider>(),
          serviceLocator.get<SearchApiProvider>(),
          serviceLocator.get<AppStateCubit>(),
        );
        cubit.initLogin().then((bool? redirectToWebview) {
          if (redirectToWebview == true && context.mounted && !kIsWeb) {
            AutoRouter.of(context).push(SpotifyLoginWebviewRoute(cubit: cubit));
          }
        });
        return cubit;
      },
      child: BlocBuilder<SpotifyCubit, SpotifyState>(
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
            opacity: 0.1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          // Capped and guttered here rather than inside each branch, so the
          // logged-in, logged-out and error states all share one width.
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
    return state.isLoggedIn
        ? CircleAvatar(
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
          )
        : null;
  }

  Widget _getAppBarTitles(BuildContext context, SpotifyState state) {
    if (state.isLoggedIn) {
      if (StringUtils.isNotEmpty(state.userDetails?.socialHandle)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              state.userDetails?.displayName ?? "",
              style: Theme.of(context).textTheme.bodyXLBold.copyWith(color: ColorConstants.white),
            ),
            Text(
              state.userDetails!.socialHandle!,
              style: Theme.of(context).textTheme.bodyLBold.copyWith(color: ColorConstants.paleGrey01),
            ),
          ].withVerticalElementsSpacing(4),
        );
      } else {
        return Text(
          state.userDetails?.displayName ?? "",
          style: Theme.of(context).textTheme.bodyXLBold.copyWith(color: ColorConstants.white),
        );
      }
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
    // The horizontal gutter now comes from the page wrapper, so these branches
    // only add vertical breathing room.
    final EdgeInsets padding = EdgeInsets.symmetric(vertical: context.responsive.sectionSpacing);
    if (state.isLoggedIn) {
      return Padding(
        padding: padding,
        child: SpotifyPlaylistsWidget(),
      );
    } else {
      return Padding(
        padding: padding,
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
              onPressed: () => AutoRouter.of(context).push(SpotifyLoginWebviewRoute(cubit: context.read<SpotifyCubit>())),
              // onPressed: context.read<SpotifyCubit>().init,
              isLoading: state.isLoading,
            ),
            ButtonMaster.outlined(
              filledColor: ColorConstants.spotifyGreen,
              text: "Login from scratch",
              prefixIcon: const Icon(IconConstants.spotifyFilled, color: ColorConstants.spotifyBlack, size: 24),
              onPressed: () => AutoRouter.of(context).push(SpotifyLoginWebviewRoute(cubit: context.read<SpotifyCubit>(), purgeSession: true)),
              // onPressed: context.read<SpotifyCubit>().init,
              isLoading: state.isLoading,
            ),
          ].withVerticalElementsSpacing(16),
        ),
      );
    }
  }
}
