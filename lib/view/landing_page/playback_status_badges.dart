import 'package:audio_service/audio_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/services/audio_player_service.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:djsona_mobile/utils/theme_utils/elements_spacing_extension.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';

/// Floating badges drawn over the page content.
///
/// Surfaces three pieces of playback context that are otherwise invisible:
/// the artist of the current track, how many items are queued, and whether the
/// app has gone offline. The mobile layout and the desktop sidebar layout both
/// render this so they show exactly the same information; only the placement
/// differs, which the caller decides.
///
/// The [MediaItem] is read through a [StreamBuilder] rather than
/// `mediaItem.value` during build: reading the value without attaching a
/// listener left the badges stale until something else rebuilt the page.
class PlaybackStatusBadges extends StatelessWidget {
  // Not const: the service is resolved from the locator, which is a call.
  PlaybackStatusBadges({super.key});

  final AudioPlayerService _audioPlayerService = serviceLocator.get<AudioPlayerService>();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MediaItem?>(
      stream: _audioPlayerService.mediaItem,
      initialData: _audioPlayerService.mediaItem.value,
      builder: (context, snapshot) {
        final MediaItem? currentItem = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _getArtistBadge(context, currentItem),
            if (currentItem != null) _getQueueBadge(context),
          ].withVerticalElementsSpacing(2),
        );
      },
    );
  }

  Widget _getArtistBadge(BuildContext context, MediaItem? item) {
    if (item == null || StringUtils.isEmpty(item.artist)) return const SizedBox.shrink();
    return _buildBadge(
      context,
      child: Text(
        item.artist!,
        style: Theme.of(context).textTheme.bodyS.copyWith(
              color: ColorConstants.white,
              height: 1,
            ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _getQueueBadge(BuildContext context) {
    return StreamBuilder<List<MediaItem>>(
      stream: _audioPlayerService.queue,
      initialData: _audioPlayerService.queue.value,
      builder: (context, snapshot) {
        final List<MediaItem> queue = snapshot.data ?? [];

        return InkWell(
          // Tapping the queue badge resumes playback from the current item,
          // which is only meaningful while more than one item is queued.
          onTap: queue.length > 1
              ? null
              : () => _audioPlayerService.autoPlayFromCurrentItem(
                    _audioPlayerService.mediaItem.value!,
                  ),
          child: _buildBadge(
            context,
            child: Text(
              "Queue: ${queue.length} items",
              style: Theme.of(context).textTheme.bodyS.copyWith(
                    color: ColorConstants.white,
                    height: 1,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
        );
      },
    );
  }

  Widget _buildBadge(BuildContext context, {required Widget child}) {
    return Container(
      alignment: Alignment.center,
      height: 20,
      decoration: BoxDecoration(
        borderRadius: StyleConstants.radius4,
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.9),
        boxShadow: StyleConstants.standardShadow,
      ),
      padding: StyleConstants.edgeInsetsH8,
      child: child,
    );
  }
}

/// Pill shown in the corner while the device has no connectivity.
///
/// Collapses to nothing when online, so callers can place it unconditionally.
class ConnectivityBadge extends StatelessWidget {
  // Not const: the cubit is resolved from the locator, which is a call.
  ConnectivityBadge({super.key});

  final AppStateCubit _appStateCubit = serviceLocator.get<AppStateCubit>();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppStateCubit, AppState>(
      bloc: _appStateCubit,
      buildWhen: (previous, current) => previous.connectivityResult != current.connectivityResult,
      builder: (context, state) {
        if (state.connectivityResult != ConnectivityResult.none) return const SizedBox.shrink();

        return Container(
          alignment: Alignment.center,
          height: 20,
          decoration: BoxDecoration(
            borderRadius: StyleConstants.radius4,
            color: ColorConstants.roofTerracotta,
            boxShadow: StyleConstants.standardShadow,
          ),
          padding: StyleConstants.edgeInsetsH8V4,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(IconConstants.noNetwork, color: ColorConstants.white, size: 12),
              Text(
                "Offline mode",
                style: Theme.of(context).textTheme.bodyS.copyWith(
                      color: ColorConstants.white,
                      letterSpacing: 0.3,
                      height: 1,
                    ),
                textAlign: TextAlign.center,
              ),
            ].withHorizontalElementsSpacing(4),
          ),
        );
      },
    );
  }
}