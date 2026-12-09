import 'package:material_ui/material_ui.dart';
import 'dart:math';

import 'package:djsona_mobile/types/media_item_extras.dart';
import 'package:djsona_mobile/types/media_item_wrapper.dart';
import 'package:djsona_mobile/utils/local_storage_manager.dart';
import 'package:djsona_mobile/utils/string_utils.dart';

class SongItem {
  final String id;
  final String title;
  final String? durationString;
  final String? publishedTimeString;
  final String? viewsString;
  final String? thumbnailUrl;
  final String? spotifyId;

  Duration get duration {
    final List<int> durationFragments = durationString!
        .split(":")
        .map(
          (fragment) => int.parse(fragment),
        )
        .toList()
        .reversed
        .toList();
    return Duration(seconds: durationFragments.reduce((a, b) {
      final num firstElementInSeconds = a * pow(60, durationFragments.indexOf(a));
      final num secondElementInSeconds = b * pow(60, durationFragments.indexOf(b));
      return (firstElementInSeconds + secondElementInSeconds).toInt();
    }));
  }

  SongItem({
    required this.id,
    required this.title,
    this.durationString,
    this.publishedTimeString,
    this.viewsString,
    this.thumbnailUrl,
    this.spotifyId,
  });

  factory SongItem.fromJson(Map<String, dynamic> json) {
    return SongItem(
      id: json['id'],
      title: json['title'],
      durationString: json['durationString'],
      publishedTimeString: json['publishedTimeString'],
      viewsString: json['viewsString'],
      thumbnailUrl: json['thumbnailUrl'],
    );
  }

  factory SongItem.fromMediaItem(MediaItemWrapper mediaItem) {
    return SongItem(
      id: mediaItem.id,
      title: mediaItem.title,
      durationString: StringUtils.prettyDuration(mediaItem.duration),
      publishedTimeString: mediaItem.extras.publishedTimeString,
      viewsString: mediaItem.extras.viewsString,
      thumbnailUrl: mediaItem.artUri?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'durationString': durationString,
      'publishedTimeString': publishedTimeString,
      'viewsString': viewsString,
      'thumbnailUrl': thumbnailUrl,
    };
  }

  MediaItemWrapper toMediaItemWrapper({
    required MediaItemExtras extras,
  }) {
    return MediaItemWrapper(
      id: id,
      title: title,
      duration: duration,
      artUri: thumbnailUrl != null ? Uri.parse(thumbnailUrl!) : null,
      extras: extras.copyWith(publishedTimeString: publishedTimeString, viewsString: viewsString),
    );
  }

  bool isDownloaded(LocalStorageManager localStorageManager) {
    return localStorageManager.isSongDownloaded(id);
  }

  SongItem copyWith({
    String? id,
    String? title,
    ValueGetter<String?>? durationString,
    ValueGetter<String?>? publishedTimeString,
    ValueGetter<String?>? viewsString,
    ValueGetter<String?>? thumbnailUrl,
    ValueGetter<String?>? spotifyId,
  }) {
    return SongItem(
      id: id ?? this.id,
      title: title ?? this.title,
      durationString: durationString != null ? durationString() : this.durationString,
      publishedTimeString: publishedTimeString != null ? publishedTimeString() : this.publishedTimeString,
      viewsString: viewsString != null ? viewsString() : this.viewsString,
      thumbnailUrl: thumbnailUrl != null ? thumbnailUrl() : this.thumbnailUrl,
      spotifyId: spotifyId != null ? spotifyId() : this.spotifyId,
    );
  }
}
