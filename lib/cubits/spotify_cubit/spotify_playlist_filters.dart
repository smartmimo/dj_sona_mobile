import 'package:djsona_mobile/constants/icon_constants.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:material_ui/material_ui.dart';

enum SpotifyPlaylistFiltersSortOption {
  byOwner(IconConstants.users),
  byTrackCount(IconConstants.tracks),
  alphabetical(Icons.sort_by_alpha);

  final IconData iconData;

  String get label => StringUtils.capitalizeFirstLetter(name
      .splitMapJoin(
        RegExp(r'(?<=[a-z])(?=[A-Z])'),
        onMatch: (m) => ' ',
        onNonMatch: (n) => n,
      )
      .toLowerCase());

  int Function(SpotifyPlaylist, SpotifyPlaylist) get sortFunction => (SpotifyPlaylist a, SpotifyPlaylist b) {
        switch (this) {
          case SpotifyPlaylistFiltersSortOption.byOwner:
            return a.owner?.id.compareTo(b.owner?.id ?? '') ?? 0;
          case SpotifyPlaylistFiltersSortOption.byTrackCount:
            return b.totalTracks.compareTo(a.totalTracks);
          case SpotifyPlaylistFiltersSortOption.alphabetical:
            return a.name.compareTo(b.name);
        }
      };

  const SpotifyPlaylistFiltersSortOption(this.iconData);
}

class SpotifyPlaylistFilters {
  //filters
  final bool isMine;
  final String? searchQuery;

  //sorting
  final SpotifyPlaylistFiltersSortOption sortOption;

  const SpotifyPlaylistFilters({
    this.isMine = false,
    this.searchQuery,
    this.sortOption = SpotifyPlaylistFiltersSortOption.byTrackCount,
  });

  SpotifyPlaylistFilters copyWith({
    bool? isMine,
    String? searchQuery,
    SpotifyPlaylistFiltersSortOption? sortOption,
  }) {
    return SpotifyPlaylistFilters(
      isMine: isMine ?? this.isMine,
      searchQuery: searchQuery ?? this.searchQuery,
      sortOption: sortOption ?? this.sortOption,
    );
  }

  List<SpotifyPlaylist> applyFilters(List<SpotifyPlaylist> playlists, String currentUserId) {
    List<SpotifyPlaylist> filteredPlaylists = playlists;

    //Only filter by search if available
    if (StringUtils.isNotEmpty(searchQuery)) {
      filteredPlaylists = filteredPlaylists
          .where((playlist) => playlist.name.toLowerCase().contains(searchQuery!.toLowerCase()))
          .toList();
    } else {
      //Filter by rest
      if (isMine) {
        filteredPlaylists = filteredPlaylists.where((playlist) => playlist.owner?.id == currentUserId).toList();
      }
    }

    final SpotifyPlaylist? likedSongsPlaylist = filteredPlaylists.firstWhereOrNull((playlist) => playlist.id == "-1");

    if (likedSongsPlaylist != null) {
      filteredPlaylists.removeWhere((playlist) => playlist.id == "-1");
    }

    filteredPlaylists.sort(sortOption.sortFunction);

    //Always move liked songs to the top without changing the order of the rest of the playlists
    if (likedSongsPlaylist != null) {
      filteredPlaylists.insert(0, likedSongsPlaylist);
    }

    return filteredPlaylists;
  }
}

extension FirstWhereOrNull<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T element) test) {
    for (var element in this) {
      if (test(element)) return element;
    }
    return null;
  }
}
