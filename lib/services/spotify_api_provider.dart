import 'package:djsona_mobile/services/api/api_service.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';

class SpotifyApiProvider {
  final ApiService _apiService;
  const SpotifyApiProvider(this._apiService);

  Future<SpotifyUserDetails> loginToSpotify(String accessToken) async {
    final result = await _apiService.get("https://api.spotify.com/v1/me", headers: {
      "Authorization": "Bearer $accessToken",
    });

    return SpotifyUserDetails.fromJson(result.data);
  }

  Future<SpotifyPlaylist> getUserPlaylists(String accessToken) async {
    final result = await _apiService.get("https://api.spotify.com/v1/me/playlists", headers: {
      "Authorization": "Bearer $accessToken",
    });

    return SpotifyUserDetails.fromJson(result.data);
  }
}
