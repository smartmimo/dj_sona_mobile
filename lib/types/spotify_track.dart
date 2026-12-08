import 'package:djsona_mobile/types/spotify_user_details.dart';
import 'package:djsona_mobile/utils/string_utils.dart';

class SpotifyAlbumSimple {
  final String? id;
  final String name;
  final DateTime? addedAt;
  final List<SpotifyImage> images;

  const SpotifyAlbumSimple({
    this.id,
    required this.name,
    this.addedAt,
    this.images = const [],
  });

  factory SpotifyAlbumSimple.fromJson(Map<String, dynamic> json) {
    return SpotifyAlbumSimple(
      id: json['id'],
      name: json['name'] ?? '',
      addedAt: DateTime.tryParse(json['added_at']),
      images: (json['images'] as List<dynamic>? ?? []).map((e) => SpotifyImage.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }
}

class SpotifyTrack {
  final String? id; // null for local files
  final String name;
  final int durationMs;
  final bool explicit;
  final List<String> artists;
  final SpotifyAlbumSimple? album;
  final DateTime? addedAt;

  const SpotifyTrack({
    this.id,
    required this.name,
    this.durationMs = 0,
    this.explicit = false,
    this.artists = const [],
    this.album,
    this.addedAt,
  });

  factory SpotifyTrack.fromJson(Map<String, dynamic> json) {
    return SpotifyTrack(
      id: json['id'],
      name: json['name'] ?? '',
      durationMs: json['duration_ms'] ?? 0,
      explicit: json['explicit'] ?? false,
      artists: List<String>.from(json['artists'] ?? []),
      // Episodes have `show` instead of `album`, so album stays null for them.
      album: json['album'] != null ? SpotifyAlbumSimple.fromJson(json['album']) : null,
      addedAt: DateTime.tryParse(json['added_at']),
    );
  }
  String get artistNames => artists.join(', ');

  String? get coverUrl => (album?.images.isNotEmpty ?? false) ? album!.images.first.url : null;

  Duration get duration => Duration(milliseconds: durationMs);

  /// "3:45"
  String get durationLabel => StringUtils.prettyDuration(duration);
}
