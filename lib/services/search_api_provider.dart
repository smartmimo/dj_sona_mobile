import 'package:djsona_mobile/services/api/api_service.dart';
import 'package:djsona_mobile/types/song_item.dart';
import 'package:djsona_mobile/utils/youtube_utils.dart';

class SearchApiProvider {
  final ApiService _apiService;
  const SearchApiProvider(this._apiService);

  Future<List<SongItem>> searchByText(String query, {bool skipInterceptor = false}) async {
    // final YoutubeExplode yt = YoutubeExplode();
    // final res = await yt.search(query);
    // return res
    //     .map((Video element) => SongItem(
    //           id: element.id.value,
    //           title: element.title,
    //           durationString: element.duration.toString(),
    //           publishedTimeString: element.publishDate?.toIso8601String(),
    //           viewsString: element.engagement.viewCount.toString() + "views",
    //           thumbnailUrl: element.thumbnails.highResUrl,
    //         ))
    //     .toList();
    final result = await _apiService.get(
      "results",
      queryParameters: {
        "search_query": query.replaceAll("Stripped", "Acoustic"), //Stripped keyword triggers age verification lmao
      },
      skipInterceptor: skipInterceptor,
    );

    return YoutubeUtils.parseSearchResponse(result.data);
  }

  Future<List<String>> getRelatedVideosFromId(String videoId) async {
    final result = await _apiService.get("watch", queryParameters: {
      "v": videoId,
    });
    return YoutubeUtils.parseAutoplayResponse(result.data);
  }
}
