import 'package:auto_route/auto_route.dart';
import 'package:bloc_presentation/bloc_presentation.dart';
import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/router/error_widget.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/view/shared_components/snack_bar_widget.dart';
import 'package:material_ui/material_ui.dart' hide ErrorWidget;
import 'package:flutter_bloc/flutter_bloc.dart';

class AppWrapper extends StatelessWidget {
  const AppWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => serviceLocator.get<AppStateCubit>(),
      child: SafeArea(
        top: false,
        child: BlocPresentationListener<AppStateCubit, AppStateEvent>(
          listener: (context, event) {
            switch (event.runtimeType) {
              case AppStatePlaybackErrorEvent:
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBarWidget.error(
                      context: context,
                      text: (event as AppStatePlaybackErrorEvent).errorMessage,
                    ),
                  );
              case AppStateGlobalErrorEvent:
                showModalBottomSheet(
                  context: context,
                  showDragHandle: true,
                  builder: (context) => ErrorWidget(error: (event as AppStateGlobalErrorEvent).error),
                  scrollControlDisabledMaxHeightRatio: 0.8,
                );
            }
          },
          child: BlocBuilder<AppStateCubit, AppState>(
            // _getContent only reads the theme-related fields; rebuilding the
            // whole router scaffold on every playlist/connectivity change is
            // wasted work.
            buildWhen: (previous, current) =>
                previous.primaryColor != current.primaryColor ||
                previous.secondaryColor != current.secondaryColor ||
                previous.isSpotifyPage != current.isSpotifyPage,
            builder: (context, state) {
              return _getContent(state);
            },
          ),
        ),
      ),
    );
  }

  AnimatedTheme _getContent(AppState state) {
    return AnimatedTheme(
      data: ThemeData(
        colorScheme: ColorScheme.light(
          primary: state.isSpotifyPage ? ColorConstants.spotifyGreen : state.primaryColor,
          secondary: state.isSpotifyPage ? ColorConstants.white : state.secondaryColor,
        ),
        fontFamily: "DiGrotesk",
      ),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOut,
      child: const Scaffold(
        resizeToAvoidBottomInset: false,
        body: AutoRouter(),
      ),
    );
  }
}
