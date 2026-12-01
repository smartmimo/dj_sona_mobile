import 'package:djsona_mobile/types/spotify_user_details.dart';
import 'package:djsona_mobile/utils/string_utils.dart';

class SpotifyArtistSimple {
  final String? id; // null for some local files
  final String name;
  final String? uri;

  const SpotifyArtistSimple({this.id, required this.name, this.uri});

  factory SpotifyArtistSimple.fromJson(Map<String, dynamic> json) {
    return SpotifyArtistSimple(
      id: json['id'],
      name: json['name'] ?? '',
      uri: json['uri'],
    );
  }

  Map<String, dynamic> toJson() => {"id": id, "name": name, "uri": uri};
}

class SpotifyAlbumSimple {
  final String? id;
  final String name;
  final String? uri;
  final String? releaseDate;
  final List<SpotifyImage> images;

  const SpotifyAlbumSimple({
    this.id,
    required this.name,
    this.uri,
    this.releaseDate,
    this.images = const [],
  });

  factory SpotifyAlbumSimple.fromJson(Map<String, dynamic> json) {
    return SpotifyAlbumSimple(
      id: json['id'],
      name: json['name'] ?? '',
      uri: json['uri'],
      releaseDate: json['release_date'],
      images: (json['images'] as List<dynamic>? ?? [])
          .map((e) => SpotifyImage.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        "id": id,
        "name": name,
        "uri": uri,
        "release_date": releaseDate,
        "images": images.map((e) => e.toJson()).toList(),
      };
}

class SpotifyTrack {
  final String? id; // null for local files
  final String name;
  final String uri;
  final String? href;
  final int durationMs;
  final bool explicit;
  final bool isLocal;
  final bool? isPlayable; // only present when a market is requested
  final String? previewUrl; // often null now
  final int? trackNumber;
  final int? discNumber;
  final int? popularity;
  final String type; // "track" or "episode"
  final List<SpotifyArtistSimple> artists;
  final SpotifyAlbumSimple? album;
  final SpotifyExternalUrls externalUrls;

  const SpotifyTrack({
    this.id,
    required this.name,
    required this.uri,
    this.href,
    this.durationMs = 0,
    this.explicit = false,
    this.isLocal = false,
    this.isPlayable,
    this.previewUrl,
    this.trackNumber,
    this.discNumber,
    this.popularity,
    this.type = 'track',
    this.artists = const [],
    this.album,
    required this.externalUrls,
  });

  factory SpotifyTrack.fromJson(Map<String, dynamic> json) {
    return SpotifyTrack(
      id: json['id'],
      name: json['name'] ?? '',
      uri: json['uri'] ?? '',
      href: json['href'],
      durationMs: json['duration_ms'] ?? 0,
      explicit: json['explicit'] ?? false,
      isLocal: json['is_local'] ?? false,
      isPlayable: json['is_playable'],
      previewUrl: json['preview_url'],
      trackNumber: json['track_number'],
      discNumber: json['disc_number'],
      popularity: json['popularity'],
      type: json['type'] ?? 'track',
      artists: (json['artists'] as List<dynamic>? ?? [])
          .map((e) => SpotifyArtistSimple.fromJson(e as Map<String, dynamic>))
          .toList(),
      // Episodes have `show` instead of `album`, so album stays null for them.
      album: json['album'] != null ? SpotifyAlbumSimple.fromJson(json['album']) : null,
      externalUrls: SpotifyExternalUrls.fromJson(json['external_urls'] ?? {}),
    );
  }

  Map<String, dynamic> toJson() => {
        "id": id,
        "name": name,
        "uri": uri,
        "href": href,
        "duration_ms": durationMs,
        "explicit": explicit,
        "is_local": isLocal,
        "is_playable": isPlayable,
        "preview_url": previewUrl,
        "track_number": trackNumber,
        "disc_number": discNumber,
        "popularity": popularity,
        "type": type,
        "artists": artists.map((e) => e.toJson()).toList(),
        "album": album?.toJson(),
        "external_urls": externalUrls.toJson(),
      };

  bool get isEpisode => type == 'episode';

  String get artistNames => artists.map((a) => a.name).join(', ');

  String? get coverUrl => (album?.images.isNotEmpty ?? false) ? album!.images.first.url : null;

  Duration get duration => Duration(milliseconds: durationMs);

  /// "3:45"
  String get durationLabel => StringUtils.prettyDuration(duration);
}

/// One entry of a playlist's items: the track plus playlist-specific metadata.
class SpotifyPlaylistTrack {
  final String? addedAt;
  final bool isLocal;
  final SpotifyTrack? track; // null when the track was removed or is unavailable

  const SpotifyPlaylistTrack({
    this.addedAt,
    this.isLocal = false,
    this.track,
  });

  factory SpotifyPlaylistTrack.fromJson(Map<String, dynamic> json) {
    // Spotify has been renaming fields in this area, so accept both keys.
    final raw = json['track'] ?? json['item'];
    return SpotifyPlaylistTrack(
      addedAt: json['added_at'],
      isLocal: json['is_local'] ?? false,
      track: raw is Map<String, dynamic> ? SpotifyTrack.fromJson(raw) : null,
    );
  }

  Map<String, dynamic> toJson() => {
        "added_at": addedAt,
        "is_local": isLocal,
        "track": track?.toJson(),
      };
}
