/// Browser thumbnail loader, selected for every web compile target by
/// `lib/utils/thumbnail_source.dart`.
///
/// Deliberately imports neither `dart:io` nor `package:flutter/services.dart`:
/// on web the first is only a stub, and the second is what drags in
/// `NetworkAssetBundle`, whose constructor creates a stubbed `dart:io`
/// `HttpClient`. See `thumbnail_source.dart` for the failure that produced.
library;

import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Fetches the bytes of the thumbnail at [imageUrl].
///
/// There is no `file://` branch, and that is not an omission: a browser cannot
/// open a local path, and `LocalStorageManager.getCachedImagePath` returns null
/// on web, so every caller here passes a remote art URI.
///
/// No proxy route is needed for this, unlike the YouTube API and media origins
/// in `lib/services/api/web_proxy.dart`: YouTube's thumbnail host is directly
/// reachable from a browser. Verified — `i.ytimg.com` answered `200` with
/// `Access-Control-Allow-Origin: *` to a request carrying an `Origin`.
Future<Uint8List> loadThumbnailBytes(String imageUrl) async {
  final http.Response response = await http.get(Uri.parse(imageUrl));

  // Mirrors NetworkAssetBundle.load, which throws when the status is not 200
  // rather than handing back an error page as though it were image bytes.
  if (response.statusCode != 200) {
    throw http.ClientException(
      'Thumbnail request for $imageUrl failed with status ${response.statusCode}',
    );
  }

  return response.bodyBytes;
}