import 'package:djsona_mobile/types/spotify_user_details.dart';

class SpotifyPlaylistOwner {
  final String id;
  final String? displayName;
  final String? uri;

  SpotifyPlaylistOwner({required this.id, this.displayName, this.uri});

  factory SpotifyPlaylistOwner.fromJson(Map<String, dynamic> json) {
    return SpotifyPlaylistOwner(
      id: json['id'],
      displayName: json['display_name'],
      uri: json['uri'],
    );
  }

  Map<String, dynamic> toJson() => {
        "id": id,
        "display_name": displayName,
        "uri": uri,
      };
}

class SpotifyPlaylist {
  final String id;
  final String name;
  final String? description;
  final bool? isPublic; // null when the playlist is not tied to a profile
  final bool collaborative;
  final String? snapshotId;
  final String uri;
  final String href;
  final SpotifyExternalUrls externalUrls;
  final List<SpotifyImage> images;
  final SpotifyPlaylistOwner? owner;
  final int totalTracks;

  SpotifyPlaylist({
    required this.id,
    required this.name,
    this.description,
    this.isPublic,
    this.collaborative = false,
    this.snapshotId,
    required this.uri,
    required this.href,
    required this.externalUrls,
    this.images = const [],
    this.owner,
    this.totalTracks = 0,
  });

  factory SpotifyPlaylist.fromJson(Map<String, dynamic> json) {
    // Spotify has been renaming/reshaping the track count object,
    // so accept either key and verify against the current docs.
    final tracks = (json['tracks'] ?? json['items']) as Map<String, dynamic>?;

    return SpotifyPlaylist(
      id: json['id'],
      name: json['name'] ?? '',
      description: json['description'],
      isPublic: json['public'],
      collaborative: json['collaborative'] ?? false,
      snapshotId: json['snapshot_id'],
      uri: json['uri'],
      href: json['href'],
      externalUrls: SpotifyExternalUrls.fromJson(json['external_urls'] ?? {}),
      images: (json['images'] as List<dynamic>? ?? [])
          .map((e) => SpotifyImage.fromJson(e as Map<String, dynamic>))
          .toList(),
      owner: json['owner'] != null ? SpotifyPlaylistOwner.fromJson(json['owner']) : null,
      totalTracks: tracks?['total'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        "id": id,
        "name": name,
        "description": description,
        "public": isPublic,
        "collaborative": collaborative,
        "snapshot_id": snapshotId,
        "uri": uri,
        "href": href,
        "external_urls": externalUrls.toJson(),
        "images": images.map((e) => e.toJson()).toList(),
        "owner": owner?.toJson(),
        "tracks": {"total": totalTracks},
      };

  SpotifyPlaylist copyWith({
    String? name,
    String? description,
    bool? isPublic,
    bool? collaborative,
    String? snapshotId,
    List<SpotifyImage>? images,
    int? totalTracks,
  }) {
    return SpotifyPlaylist(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      isPublic: isPublic ?? this.isPublic,
      collaborative: collaborative ?? this.collaborative,
      snapshotId: snapshotId ?? this.snapshotId,
      uri: uri,
      href: href,
      externalUrls: externalUrls,
      images: images ?? this.images,
      owner: owner,
      totalTracks: totalTracks ?? this.totalTracks,
    );
  }
}
