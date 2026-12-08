import 'package:djsona_mobile/types/spotify_track.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';

class SpotifyPlaylist extends SpotifyEntry {
  final List<SpotifyImage> images;
  final SpotifyUserDetails? owner;

  @Deprecated("we fetch tracks seperately if we fetch from dart instead of JS")
  final List<SpotifyTrack> tracks;

  SpotifyPlaylist({
    required super.entryIndex,
    required super.id,
    required super.name,
    required super.addedAt,
    this.images = const [],
    this.owner,
    this.tracks = const [],
  });

  factory SpotifyPlaylist.fromJson(Map<String, dynamic> json, int index) {
    return SpotifyPlaylist(
      id: json['id'],
      name: json['name'] ?? '',
      images: (json['images'] as List<dynamic>? ?? []).map((e) => SpotifyImage.fromJson(e as Map<String, dynamic>)).toList(),
      owner: json['owner'] != null ? SpotifyUserDetails.fromJson(json['owner']) : null,
      tracks: (json['tracks'] as List<dynamic>? ?? []).where((e) => e != null).map((e) => SpotifyTrack.fromJson(e as Map<String, dynamic>)).toList(),
      addedAt: DateTime.tryParse(json['added_at']) ?? DateTime(1970),
      entryIndex: index,
    );
  }

  SpotifyPlaylist copyWith({
    String? name,
    List<SpotifyImage>? images,
    List<SpotifyTrack>? tracks,
    DateTime? addedAt,
  }) {
    return SpotifyPlaylist(
      id: id,
      name: name ?? this.name,
      images: images ?? this.images,
      owner: owner,
      tracks: tracks ?? this.tracks,
      addedAt: addedAt ?? this.addedAt,
      entryIndex: entryIndex,
    );
  }

  int get totalTracks => tracks.length;
}

class SpotifyFolder extends SpotifyEntry {
  final List<SpotifyEntry> entries;

  SpotifyFolder({
    required super.id,
    required super.name,
    required super.addedAt,
    required super.entryIndex,
    required this.entries,
  });

  factory SpotifyFolder.fromJson(Map<String, dynamic> json, int index) {
    return SpotifyFolder(
      id: json['id'],
      name: json['name'] ?? '',
      addedAt: DateTime.tryParse(json['added_at']) ?? DateTime(1970),
      entries: (json['entries'] as List<dynamic>? ?? [])
          .where((e) => e != null)
          .toList()
          .asMap()
          .entries
          .map((e) => SpotifyEntry.fromJson(e.value, e.key))
          .toList(),
      entryIndex: index,
    );
  }
}

sealed class SpotifyEntry {
  final String id;
  final String name;
  final DateTime addedAt;
  final int entryIndex;

  const SpotifyEntry({
    required this.id,
    required this.name,
    required this.addedAt,
    required this.entryIndex,
  });

  factory SpotifyEntry.fromJson(Map<String, dynamic> json, int index) {
    final data = json['data'] as Map<String, dynamic>;

    return switch (json['type']) {
      'Folder' => SpotifyFolder.fromJson(data, index),
      'Playlist' => SpotifyPlaylist.fromJson(data, index),
      final type => throw FormatException('Unknown entry type: $type'),
    };
  }
}
