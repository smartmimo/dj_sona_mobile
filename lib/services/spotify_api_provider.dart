import 'package:djsona_mobile/services/api/api_service.dart';
import 'package:djsona_mobile/types/page.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_track.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';

@Deprecated("spotify api no longer used, we force our way in now")
class SpotifyApiProvider {
  final ApiService _apiService;
  const SpotifyApiProvider(this._apiService);

  static const int PLAYLIST_LIMIT_PER_PAGE = 50;

  static const int TRACK_LIMIT_PER_PAGE = 100;
  static const int TRACK_LIMIT_LIKED_SONGS_PER_PAGE = 50;
  Future<SpotifyUserDetails> loginToSpotify(String accessToken) async {
    final result = await _apiService.get("https://api.spotify.com/v1/me", headers: {
      "Authorization": "Bearer $accessToken",
    });

    return SpotifyUserDetails.fromJson(result.data);
  }

  Future<Page<SpotifyPlaylist>> getUserPlaylists(
    String accessToken, {
    int offset = 0,
  }) async {
    final result = await _apiService.get(
      "https://api.spotify.com/v1/me/playlists?limit=$PLAYLIST_LIMIT_PER_PAGE&offset=$offset",
      headers: {"Authorization": "Bearer $accessToken"},
    );

    return Page.fromJson(result.data, (json) => SpotifyPlaylist.fromJson(json, 0));
  }

  Future<Page<SpotifyTrack>> getPlaylistTracks(
    String accessToken,
    String playlistId, {
    int offset = 0,
  }) async {
    final String baseUrl = playlistId == "-1" ? "https://api.spotify.com/v1/me/tracks" : "https://api.spotify.com/v1/playlists/$playlistId/tracks";

    final result = await _apiService.get(
      baseUrl,
      queryParameters: {
        "limit": playlistId == "-1" ? TRACK_LIMIT_LIKED_SONGS_PER_PAGE : TRACK_LIMIT_PER_PAGE,
        "offset": offset,
        "market": "from_token",
        "additional_types": "track,episode"
      },
      headers: {"Authorization": "Bearer $accessToken"},
    );

    return Page.fromJson(result.data, SpotifyTrack.fromJson);
  }

  Future<int> getLikedTracksCount(String accessToken) async {
    final result = await _apiService.get(
      "https://api.spotify.com/v1/me/tracks?limit=1",
      headers: {"Authorization": "Bearer $accessToken"},
    );

    return result.data['total'] ?? 0;
  }
}
