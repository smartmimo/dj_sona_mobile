import 'package:djsona_mobile/types/spotify_user_details.dart';

class SpotifyState {
  SpotifyState({
    this.isLoading = false,
    this.isLoggedIn = false,
    this.userDetails,
    this.accessToken,
  });

  final bool isLoading;
  final bool isLoggedIn;
  final SpotifyUserDetails? userDetails;
  final String? accessToken;

  SpotifyState copyWith({
    bool? isLoading,
    bool? isLoggedIn,
    SpotifyUserDetails? userDetails,
    String? accessToken,
  }) {
    return SpotifyState(
      isLoading: isLoading ?? this.isLoading,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      userDetails: userDetails ?? this.userDetails,
      accessToken: accessToken ?? this.accessToken,
    );
  }
}
