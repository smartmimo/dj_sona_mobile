/// Native thumbnail loader, selected for every non-web compile target by
/// `lib/utils/thumbnail_source.dart`.
library;

import 'dart:io';

import 'package:flutter/services.dart';

/// Reads the bytes of the thumbnail at [imageUrl].
///
/// [imageUrl] is either a `file://` URI — the cached-thumbnail path
/// `AudioPlayerService.broadcastMediaItem` builds with `Uri.file()` — or an
/// http(s) URL for remote art.
Future<Uint8List> loadThumbnailBytes(String imageUrl) async {
  if (imageUrl.startsWith('file://')) {
    // Async read: this runs on the UI isolate and cached thumbnails can be large.
    return File(imageUrl.replaceAll('file://', '')).readAsBytes();
  }

  // The key is resolved against the bundle's base URI, so passing the absolute
  // URL as both makes the base irrelevant and the query string survive.
  final ByteData data = await NetworkAssetBundle(Uri.parse(imageUrl)).load(imageUrl);
  return data.buffer.asUint8List();
}