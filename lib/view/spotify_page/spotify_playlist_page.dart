import 'package:djsona_mobile/cubits/spotify_cubit/spotify_cubit.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class SpotifyPlaylistPage extends StatelessWidget {
  const SpotifyPlaylistPage({
    super.key,
    required this.playlist,
  });

  final SpotifyPlaylist playlist;

  @override
  Widget build(BuildContext context) {
    return Text(playlist.name, style: Theme.of(context).textTheme.titleLarge);
  }
}
