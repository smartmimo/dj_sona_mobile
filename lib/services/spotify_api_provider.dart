import 'package:djsona_mobile/services/api/api_service.dart';
import 'package:djsona_mobile/types/page.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';

class SpotifyApiProvider {
  final ApiService _apiService;
  const SpotifyApiProvider(this._apiService);

  static const int PLAYLIST_LIMIT_PER_PAGE = 50;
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

    return Page.fromJson(result.data, SpotifyPlaylist.fromJson);
  }
}
