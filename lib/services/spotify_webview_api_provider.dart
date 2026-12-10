import 'dart:async';
import 'package:djsona_mobile/services/api/api_service.dart';
import 'package:djsona_mobile/types/spotify_playlist.dart';
import 'package:djsona_mobile/types/spotify_track.dart';
import 'package:djsona_mobile/types/spotify_user_details.dart';
import 'package:djsona_mobile/utils/string_utils.dart';
import 'package:html/parser.dart' as html;

typedef JsonMap = Map<String, dynamic>;

typedef ArrayPath = JsonMap Function(JsonMap response);

typedef CleanUpItem = JsonMap? Function(dynamic item);

typedef ProcessResults = Future<List<dynamic>> Function(
  List<dynamic> items,
  String query,
  ArrayPath arrayPath,
  CleanUpItem cleanUpItems,
  JsonMap variables,
);

class SpotifyWebviewApiProvider {
  SpotifyWebviewApiProvider(this._apiService) {
    _getSha256QueryMap().then((res) => _sha256Map = res);
  }

  static const int maxConcurrent = 100;

  late Map<String, String> _sha256Map;
  final ApiService _apiService;

  /// GraphQL endpoint used by the original captured fetch request.
  ///
  /// This can be either a path expected by ApiService.post(), or you can adapt
  /// ApiService.post() to accept complete URLs if needed.
  late String _requestPath;

  /// Equivalent of the _headers from window.fetchArgs.
  late Map<String, dynamic> _headers;

  final _RequestLimiter _limiter = _RequestLimiter(maxConcurrent);

  void refreshHeadersAndPath({required Map<String, dynamic> headers, required String requestPath}) {
    _headers = headers;
    _requestPath = requestPath;
  }

  /// Dart equivalent of window.getData(sha256Map).
  ///
  /// Returns the data that the JavaScript implementation sent to Flutter using:
  ///
  /// FlutterLog.postMessage({
  ///   type: 'result',
  ///   query: 'libraryV3',
  ///   data: {'items': ...}
  /// });

  Future<SpotifyUserDetails> getCurrentUser() async {
    // throw "zaba";
    final result = await _apiService.post<dynamic>(
      _requestPath,
      headers: _headers,
      body: {
        'variables': {},
        'operationName': 'profileAttributes',
        'extensions': {
          'persistedQuery': {
            'version': 1,
            'sha256Hash': _sha256Map['profileAttributes'],
          },
        },
      },
      skipInterceptor: true,
    );

    return SpotifyUserDetails.fromJson({
      "display_name": result.data["data"]["me"]["profile"]["name"],
      "social_handle": result.data["data"]["me"]["profile"]["social_handle"],
      "images": result.data["data"]["me"]["profile"]["avatar"] != null ? result.data["data"]["me"]["profile"]["avatar"]["sources"] : [],
      "id": result.data["data"]["me"]["profile"]["uri"]
    });
  }

  Future<List<SpotifyEntry>> getData() async {
    final List<Map<String, dynamic>> items = await _sendRequest(
      query: 'libraryV3',
      arrayPath: (response) {
        return _asJsonMap(
          _asJsonMap(
            _asJsonMap(response['data'])['me'],
          )['libraryV3'],
        );
      },
      cleanUpItems: _cleanUpPlaylistsAndFolders,
      variables: const {
        'filters': ['Playlists'],
        'order': "Recents"
      },
      processResults: _detectFoldersFromPayloadAndFetchChildrenPlaylistsAndTracks,
    );

    return items.asMap().entries.map((e) => SpotifyEntry.fromJson(e.value, e.key)).toList();
  }

  Future<List<SpotifyTrack>> getPlaylistTracks(String uri) async {
    final List<Map<String, dynamic>> items = await _fetchTracks(uri);
    return items.map((e) => SpotifyTrack.fromJson(e)).toList();
  }

  Future<JsonMap?> _fetchPage({
    required String query,
    required String sha256,
    required ArrayPath arrayPath,
    required JsonMap variables,
    required int offset,
    int retries = 3,
  }) async {
    for (var attempt = 1; attempt <= retries; attempt++) {
      try {
        final response = await _limiter.run(
          () => _apiService.post<dynamic>(
            _requestPath,
            headers: _headers,
            body: {
              'variables': {
                ...variables,
                'offset': offset,
              },
              'operationName': query,
              'extensions': {
                'persistedQuery': {
                  'version': 1,
                  'sha256Hash': sha256,
                },
              },
            },
            skipInterceptor: true,
          ),
        );

        final responseData = _asJsonMap(response.data);
        return arrayPath(responseData);
      } catch (error) {
        if (attempt == retries) {
          rethrow;
        }
      }
    }

    return null;
  }

  Future<List<JsonMap>> _sendRequest({
    required String query,
    required ArrayPath arrayPath,
    required CleanUpItem cleanUpItems,
    JsonMap variables = const {},
    ProcessResults? processResults,
  }) async {
    final sha256 = _sha256Map[query];

    if (sha256 == null || sha256.isEmpty) {
      throw ('No hash found for query: $query');
    }

    final first = await _fetchPage(
      query: query,
      sha256: sha256,
      arrayPath: arrayPath,
      variables: variables,
      offset: 0,
    );

    final firstItems = _asList(first?['items']);

    if (first == null || firstItems.isEmpty) {
      return [];
    }

    final pageSize = firstItems.length;
    final totalCount = _asInt(first['totalCount']);

    final pagingInfo = _asJsonMap(first['pagingInfo']);
    final firstOffset = _asInt(pagingInfo['offset']);
    final startOffset = firstOffset + pageSize;

    final offsets = <int>[];

    for (var offset = startOffset; offset < totalCount; offset += pageSize) {
      offsets.add(offset);
    }

    /*
     * Future.wait preserves the order of the supplied futures, just as
     * Promise.all does.
     */
    final pages = await Future.wait<JsonMap?>([
      Future.value(first),
      ...offsets.map(
        (offset) => _fetchPage(
          query: query,
          sha256: sha256,
          arrayPath: arrayPath,
          variables: variables,
          offset: offset,
        ),
      ),
    ]);

    final processor = processResults ?? _defaultProcessResults;

    /*
     * Process all pages concurrently. Future.wait preserves page order.
     */
    final processedPages = await Future.wait<List<dynamic>>(
      pages.whereType<JsonMap>().where((page) {
        return _asList(page['items']).isNotEmpty;
      }).map((page) {
        return processor(
          _asList(page['items']),
          query,
          arrayPath,
          cleanUpItems,
          variables,
        );
      }),
    );

    return processedPages.expand((page) => page).map(cleanUpItems).whereType<JsonMap>().toList();
  }

  Future<List<dynamic>> _defaultProcessResults(
    List<dynamic> items,
    String query,
    ArrayPath arrayPath,
    CleanUpItem cleanUpItems,
    JsonMap variables,
  ) async {
    return items;
  }

  Future<List<dynamic>> _detectFoldersFromPayloadAndFetchChildrenPlaylistsAndTracks(
    List<dynamic> items,
    String query,
    ArrayPath arrayPath,
    CleanUpItem cleanUpItems,
    JsonMap variables,
  ) async {
    final results = await Future.wait<dynamic>(
      items.map((rawItem) async {
        final item = _asJsonMap(rawItem);
        final itemWrapper = _asJsonMap(item['item']);
        final data = _asJsonMap(itemWrapper['data']);

        final uri = data['uri'] as String?;

        if (uri == null || uri.isEmpty) {
          return null;
        }

        if (data['__typename'] == 'Folder') {
          data['entries'] = await _sendRequest(
            query: query,
            arrayPath: arrayPath,
            cleanUpItems: cleanUpItems,
            variables: {
              ...variables,
              'folderUri': uri,
            },
            processResults: _detectFoldersFromPayloadAndFetchChildrenPlaylistsAndTracks,
          );
        } else {
          data['tracks'] = [];
          // data['tracks'] = await _fetchTracks(uri, sha256Map);
        }

        return item;
      }),
    );

    return results.whereType<JsonMap>().toList();
  }

  Future<List<Map<String, dynamic>>> _fetchTracks(String uri) {
    return _sendRequest(
      query: 'fetchPlaylist',
      arrayPath: (response) {
        return _asJsonMap(
          _asJsonMap(response['data'])['playlistV2'],
        )['content'] as JsonMap;
      },
      cleanUpItems: _cleanUpTracks,
      variables: {
        'enableWatchFeedEntrypoint': false,
        'includeEpisodeContentRatingsV2': false,
        'uri': uri,
      },
    );
  }

  JsonMap? _cleanUpPlaylistsAndFolders(dynamic rawItem) {
    if (rawItem == null) {
      return null;
    }

    final item = _asJsonMap(rawItem);
    final itemWrapper = _asJsonMap(item['item']);
    final data = _asJsonMap(itemWrapper['data']);

    final type = data['__typename'];
    final isFolder = type == 'Folder';

    final result = <String, dynamic>{
      'type': type,
      'data': <String, dynamic>{
        'id': data['uri'],
        'name': data['name'],
        'added_at': _asJsonMap(item['addedAt'])['isoString'],
      },
    };

    final resultData = result['data'] as JsonMap;

    if (isFolder) {
      resultData['entries'] = data['entries'];
    } else {
      resultData['tracks'] = data['tracks'];

      final owner = _asJsonMap(
        _asJsonMap(data['ownerV2'])['data'],
      );

      final avatar = owner['avatar'];
      final images = _asJsonMap(data['images']);

      resultData['owner'] = {
        'id': owner['uri'],
        'display_name': owner['name'],
        'email': null,
        'images': avatar == null ? <dynamic>[] : _asList(_asJsonMap(avatar)['sources']),
      };

      resultData['images'] = _asList(images['items'])
          .whereType<Map>()
          .map((image) {
            return _asList(
              Map<String, dynamic>.from(image)['sources'],
            );
          })
          .expand((sources) => sources)
          .toList();
    }

    return result;
  }

  JsonMap? _cleanUpTracks(dynamic rawItem) {
    if (rawItem == null) {
      return null;
    }

    final item = _asJsonMap(rawItem);
    final itemData = _asJsonMap(
      _asJsonMap(item['itemV2'])['data'],
    );

    if (itemData['__typename'] == 'RestrictedContent') {
      return null;
    }

    final album = _asJsonMap(itemData['albumOfTrack']);
    final albumDate = album['date'];
    final albumName = album['name'];

    final albumResult = albumDate == null || albumName == null
        ? null
        : <String, dynamic>{
            'id': album['uri'],
            'name': albumName,
            'added_at': _asJsonMap(albumDate)['isoString'],
            'images': _asList(
              _asJsonMap(album['coverArt'])['sources'],
            ),
          };

    final artists = _asList(
      _asJsonMap(itemData['artists'])['items'],
    )
        .map((rawArtist) {
          final artist = _asJsonMap(rawArtist);
          return _asJsonMap(artist['profile'])['name'];
        })
        .whereType<String>()
        .toList();

    return {
      'id': itemData['uri'],
      'name': itemData['name'],
      'duration_ms': _asJsonMap(
        itemData['trackDuration'],
      )['totalMilliseconds'],
      'explicit': _asJsonMap(
            itemData['contentRating'],
          )['label'] ==
          'EXPLICIT',
      'artists': artists,
      'added_at': _asJsonMap(item['addedAt'])['isoString'],
      'album': albumResult,
    };
  }

  static JsonMap _asJsonMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return <String, dynamic>{};
  }

  static List<dynamic> _asList(dynamic value) {
    return value is List ? value : const [];
  }

  static int _asInt(dynamic value) {
    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  Future<Map<String, String>> _getSha256QueryMap() async {
    final String html = (await _apiService.get<String>("https://open.spotify.com/", headers: {
      "sec-ch-ua-platform": '"Windows"',
      "sec-fetch-dest": "document",
      "sec-fetch-mode": "navigate",
      "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36",
    }))
        .data!;
    final String? webPlayerJSUrl = _findWebPlayerScriptUrl(html);
    // final String? webPlayerJSUrl = findWebPlayerScriptUrl(jsonDecode(html as String) as String);
    if (StringUtils.isEmpty(webPlayerJSUrl)) {
      return {};
    }
    final regex = RegExp(r'"([^"]+)","query","([^"]+)"');

    final Map<String, String> sha256Map = {};
    for (final match in regex.allMatches((await _apiService.get<String>(webPlayerJSUrl!)).data!)) {
      final query = match.group(1)!;
      final sha256 = match.group(2)!;
      sha256Map[query] = sha256;
    }

    return sha256Map;
  }

  String? _findWebPlayerScriptUrl(String htmlContent) {
    final document = html.parse(htmlContent);

    final regex = RegExp(
      r'/cdn/build/.*web-player\.[^.]+\.js',
    );

    for (final script in document.querySelectorAll('script[src]')) {
      final src = script.attributes['src'];
      if (src != null && regex.hasMatch(src)) {
        return src;
      }
    }

    return null;
  }
}

class _RequestLimiter {
  _RequestLimiter(this.maxConcurrent) : assert(maxConcurrent > 0);

  final int maxConcurrent;

  int _active = 0;
  final List<Completer<void>> _waiting = [];

  Future<T> run<T>(Future<T> Function() operation) async {
    await _acquire();

    try {
      return await operation();
    } finally {
      _release();
    }
  }

  Future<void> _acquire() async {
    if (_active < maxConcurrent) {
      _active++;
      return;
    }

    final completer = Completer<void>();
    _waiting.add(completer);

    /*
     * Do not increment _active after this completes. The previous request
     * transfers its occupied slot directly to this request.
     */
    await completer.future;
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      final next = _waiting.removeAt(0);
      next.complete();
    } else {
      _active--;
    }
  }
}
