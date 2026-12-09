import 'package:auto_route/auto_route.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/constants/color_constants.dart';
import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/constants/style_constants.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state.dart';
import 'package:djsona_mobile/cubits/app_state_cubit/app_state_cubit.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_cubit.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_playlist_filters.dart';
import 'package:djsona_mobile/cubits/spotify_cubit/spotify_state.dart';
import 'package:djsona_mobile/router/app_router.dart';
import 'package:djsona_mobile/services/service_locator.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:djsona_mobile/utils/theme_utils/elements_spacing_extension.dart';
import 'package:djsona_mobile/utils/theme_utils/text_theme_extension.dart';
import 'package:djsona_mobile/view/shared_components/filter_chip_widget.dart';
import 'package:djsona_mobile/view/shared_components/network_img.dart';
import 'package:djsona_mobile/view/shared_components/sort_button.dart';
import 'package:djsona_mobile/view/shared_components/txt_field.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide FilterChip;

class SpotifyPlaylistsWidget extends StatelessWidget {
  SpotifyPlaylistsWidget({
    super.key,
  });

  static const double _textFieldIconsSize = 18;
  static const double _textFieldHeight = 40;
  static const double _playlistCoverSize = 56;
  static final TextEditingController _textController = TextEditingController();
  final AppStateCubit _appStateCubit = serviceLocator.get<AppStateCubit>();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SpotifyCubit, SpotifyState>(
      buildWhen: (prev, curr) =>
          prev.entities != curr.entities || prev.playlistsStatus != curr.playlistsStatus || prev.playlistFilters != curr.playlistFilters,
      builder: _mapStateToWidget,
    );
  }

  Widget _mapStateToWidget(BuildContext context, SpotifyState state) {
    // In this context, user is logged in, so we can safely assume that userDetails is not null.
    final cubit = context.read<SpotifyCubit>();

    if (state.playlistsStatus == PlaylistsStatus.failure) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load entities'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => AutoRouter.of(context).push(SpotifyLoginWebviewRoute(cubit: cubit)),
              // onPressed: cubit.loadPlaylists,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (state.playlistsStatus == PlaylistsStatus.loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final List<SpotifyEntry> filteredPlaylists = state.playlistFilters.applyFilters(
      state.entities,
      state.userDetails?.id ?? "",
    );

    return Column(
      children: [
        _getFilters(context, state),
        Expanded(
          child: BlocBuilder<AppStateCubit, AppState>(
            bloc: _appStateCubit,
            buildWhen: (previous, current) => previous.connectivityResult != current.connectivityResult,
            builder: (context, state) => RefreshIndicator(
              onRefresh: state.connectivityResult == ConnectivityResult.none ? Future.value : cubit.loadPlaylists,
              child: _ExpandableEntriesList(
                entries: filteredPlaylists,
                cubit: cubit,
                readOnly: state.connectivityResult == ConnectivityResult.none,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _getFilters(BuildContext context, SpotifyState state) {
    return Row(
      children: [
        _getSearchField(context, state),
        _getFilterChips(context, state),
        _getSortChips(context, state),
      ].withHorizontalElementsSpacing(4),
    );
  }

  Widget _getSearchField(BuildContext context, SpotifyState state) {
    return Expanded(
      child: TxtFormField(
        controller: _textController,
        hintText: "By name",
        prefixIcon: const Icon(IconConstants.search, size: _textFieldIconsSize),
        suffixIcon: _getTextFieldSuffixIcon(context, state),
        borderRadius: StyleConstants.radius100,
        borderColor: ColorConstants.spotifyGreen,
        textFieldHeight: _textFieldHeight,
        padding: StyleConstants.edgeInsetsH8,
        onChanged: BlocProvider.of<SpotifyCubit>(context).onPlaylistSearchChanged,
        borderWidth: 2,
        textAndIconsSpacing: 4,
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
            BlocProvider.of<SpotifyCubit>(context).onPlaylistSearchChanged(StringUtils.emptyString);
          },
          icon: const Icon(IconConstants.close, size: _textFieldIconsSize),
          splashColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
        ),
      ),
    );
  }

  Widget _getFilterChips(BuildContext context, SpotifyState state) {
    return Row(
      children: [
        FilterChipWidget(
          label: "Only mine",
          icon: IconConstants.user,
          isSelected: state.playlistFilters.isMine,
          onSelected: () => BlocProvider.of<SpotifyCubit>(context).onFiltersChanged(
            filters: state.playlistFilters.copyWith(isMine: true),
          ),
          onDeselected: () => BlocProvider.of<SpotifyCubit>(context).onFiltersChanged(
            filters: state.playlistFilters.copyWith(isMine: false),
          ),
          selectedColor: ColorConstants.spotifyGreen,
        ),
      ].withHorizontalElementsSpacing(4),
    );
  }

  Widget _getSortChips(BuildContext context, SpotifyState state) {
    return SortButton<SpotifyPlaylistFiltersSortOption>(
      options: SpotifyPlaylistFiltersSortOption.values,
      selected: state.playlistFilters.sortOption,
      onSelect: (option) => BlocProvider.of<SpotifyCubit>(context).onFiltersChanged(
        filters: state.playlistFilters.copyWith(sortOption: option),
      ),
      labelOf: (option) => option.label,
      iconOf: (option) => option.iconData,
    );
  }
}

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.readOnly = false,
    this.depth = 0,
    this.indentPerLevel = 20,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool readOnly;
  final int depth;
  final double indentPerLevel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Opacity(
      opacity: readOnly ? 0.5 : 1,
      child: InkWell(
        onTap: readOnly ? null : onTap,
        borderRadius: StyleConstants.radius8,
        child: Padding(
          padding: StyleConstants.edgeInsets8,
          child: Padding(
            padding: EdgeInsets.only(left: depth * indentPerLevel),
            child: Row(
              children: [
                leading,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyXLBold.copyWith(color: ColorConstants.spotifyBlack),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyM.copyWith(
                          color: ColorConstants.spotifyBlack.withValues(alpha: 0.7),
                        ),
                      ),
                    ].withVerticalElementsSpacing(2),
                  ),
                ),
                if (trailing != null) trailing!,
              ].withHorizontalElementsSpacing(12),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoverBox extends StatelessWidget {
  const _CoverBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: SpotifyPlaylistsWidget._playlistCoverSize,
      height: SpotifyPlaylistsWidget._playlistCoverSize,
      decoration: BoxDecoration(
        color: ColorConstants.spotifyGreen,
        borderRadius: BorderRadius.circular(4),
      ),
      child: child,
    );
  }
}

class _PlaylistCover extends StatelessWidget {
  const _PlaylistCover({required this.playlist, this.isExpanded = false});
  final SpotifyEntry playlist;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    if (playlist.id == AppConstants.likedSongsPlaylistId) {
      return const _LikedCover();
    }
    if (playlist is SpotifyPlaylist) {
      if ((playlist as SpotifyPlaylist).images.isEmpty) {
        return const _CoverBox(
            child: Icon(
          IconConstants.playlist,
          color: ColorConstants.white,
        ));
      }
      return ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: NetworkImg(
          (playlist as SpotifyPlaylist).images.first.url,
          width: SpotifyPlaylistsWidget._playlistCoverSize,
          height: SpotifyPlaylistsWidget._playlistCoverSize,
          fit: BoxFit.cover,
          defaultImageIcon: IconConstants.playlist,
          defaultImageIconColor: ColorConstants.white,
          defaultImageIconBackgroundColor: ColorConstants.spotifyGreen,
        ),
      );
    } else {
      return _CoverBox(child: Icon(isExpanded ? Icons.folder_open : Icons.folder, color: ColorConstants.white));
    }
  }
}

class _LikedCover extends StatelessWidget {
  const _LikedCover();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: SpotifyPlaylistsWidget._playlistCoverSize,
      height: SpotifyPlaylistsWidget._playlistCoverSize,
      decoration: BoxDecoration(
        borderRadius: StyleConstants.radius4,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4500F5), Color(0xFFC4EFD9)],
        ),
      ),
      child: const Icon(IconConstants.customHeartFilled, color: Colors.white),
    );
  }
}

class _ExpandableEntriesList extends StatefulWidget {
  const _ExpandableEntriesList({
    required this.entries,
    required this.cubit,
    required this.readOnly,
  });

  final List<SpotifyEntry> entries;
  final SpotifyCubit cubit;
  final bool readOnly;

  @override
  State<_ExpandableEntriesList> createState() => _ExpandableEntriesListState();
}

class _ExpandableEntriesListState extends State<_ExpandableEntriesList> {
  static const double _indentPerLevel = 20;

  // Survives rebuilds triggered by filters, search and connectivity changes.
  final Set<String> _expandedFolderIds = {};

  List<({SpotifyEntry entry, int depth})> _flatten(List<SpotifyEntry> entries, [int depth = 0]) {
    final rows = <({SpotifyEntry entry, int depth})>[];
    for (final entry in entries) {
      rows.add((entry: entry, depth: depth));
      if (entry is SpotifyFolder && _expandedFolderIds.contains(entry.id)) {
        rows.addAll(_flatten(entry.entries, depth + 1));
      }
    }
    return rows;
  }

  void _toggleFolder(SpotifyFolder folder) {
    setState(() {
      if (!_expandedFolderIds.remove(folder.id)) _expandedFolderIds.add(folder.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = _flatten(widget.entries);

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final (:entry, :depth) = rows[i];
        final folder = entry is SpotifyFolder ? entry : null;
        final isExpanded = folder != null && _expandedFolderIds.contains(folder.id);

        return _LibraryTile(
          key: ValueKey(entry.id),
          leading: _PlaylistCover(playlist: entry, isExpanded: isExpanded),
          title: entry.name,
          subtitle: _subtitle(entry),
          depth: depth,
          indentPerLevel: _indentPerLevel,
          trailing: (folder != null && folder.entries.isNotEmpty)
              ? AnimatedRotation(
                  turns: isExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more),
                )
              : null,
          readOnly: widget.readOnly,
          onTap: () {
            if (entry is SpotifyPlaylist) {
              context.pushRoute(SpotifyPlaylistRoute(playlist: entry, spotifyCubit: widget.cubit));
            } else if (folder != null) {
              _toggleFolder(folder);
            }
          },
        );
      },
    );
  }

  String _subtitle(SpotifyEntry p) {
    if (p is SpotifyPlaylist) {
      final SpotifyUserDetails? owner = p.owner;
      return StringUtils.isEmpty(owner?.displayName) ? 'Playlist' : 'Playlist • ${owner!.displayName}';
    } else {
      p as SpotifyFolder;
      return "Folder • ${p.entries.length} ${StringUtils.pluralize('entry', p.entries.length)}";
    }
  }
}
