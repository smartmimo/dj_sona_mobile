import 'package:djsona_mobile/cubits/spotify_cubit/spotify_state.dart';
import 'package:djsona_mobile/services/spotify_api_provider.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SpotifyCubit extends Cubit<SpotifyState> {
  SpotifyCubit(this._spotifyLoginApiProvider) : super(SpotifyState());

  final FlutterAppAuth _appAuth = const FlutterAppAuth();
  final SpotifyApiProvider _spotifyLoginApiProvider;

  static const String _SPOTIFY_CLIENT_ID = 'c385c98cfff24e4988e4ef79a1481e3d';
  static const AuthorizationServiceConfiguration _SPOTIFY_CONFIG = AuthorizationServiceConfiguration(
    authorizationEndpoint: 'https://accounts.spotify.com/authorize',
    tokenEndpoint: 'https://accounts.spotify.com/api/token',
  );
  static const String _SPOTIFY_REFRESH_TOKEN_KEY = 'spotify_refresh_token';

  void init() async {
    const FlutterSecureStorage secureStorage = FlutterSecureStorage();
    emit(state.copyWith(isLoading: true));

    try {
      final String? savedRefreshToken = await secureStorage.read(key: _SPOTIFY_REFRESH_TOKEN_KEY);
      String? accessToken;

      if (StringUtils.isNotEmpty(savedRefreshToken)) {
        final TokenResponse tokenResponse = await _refreshSpotifyToken(savedRefreshToken!);
        accessToken = tokenResponse.accessToken;
      }

      if (StringUtils.isEmpty(accessToken)) {
        final AuthorizationTokenResponse? result = await _loginToSpotify();
        accessToken = result?.accessToken;
        if (StringUtils.isNotEmpty(result?.refreshToken)) {
          await secureStorage.write(key: _SPOTIFY_REFRESH_TOKEN_KEY, value: result?.refreshToken);
        }
      }

      if (StringUtils.isEmpty(accessToken)) {
        emit(state.copyWith(isLoading: false));
        return;
      }

      emit(state.copyWith(
        isLoading: false,
        isLoggedIn: true,
        userDetails: await _spotifyLoginApiProvider.loginToSpotify(accessToken!),
      ));
    } on Exception {
      emit(state.copyWith(isLoading: false));
    }
  }

  Future<AuthorizationTokenResponse?> _loginToSpotify() {
    return _appAuth.authorizeAndExchangeCode(
      AuthorizationTokenRequest(
        _SPOTIFY_CLIENT_ID,
        'djsona://spotify-auth-callback',
        serviceConfiguration: _SPOTIFY_CONFIG,
        scopes: [
          'user-read-private',
          'user-read-email',
          'playlist-read-private',
          'user-modify-playback-state',
        ],
      ),
    );
  }

  Future<TokenResponse> _refreshSpotifyToken(String savedRefreshToken) async {
    return _appAuth.token(TokenRequest(
      _SPOTIFY_CLIENT_ID,
      'djsona://spotify-auth-callback',
      refreshToken: savedRefreshToken,
      serviceConfiguration: _SPOTIFY_CONFIG, // same as above
    ));
  }

  void logout() {
    const FlutterSecureStorage secureStorage = FlutterSecureStorage();
    secureStorage.delete(key: _SPOTIFY_REFRESH_TOKEN_KEY);
    emit(state.copyWith(isLoggedIn: false, userDetails: null));
  }
}
