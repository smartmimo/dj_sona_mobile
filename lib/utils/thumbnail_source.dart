/// Platform split for reading a track thumbnail's bytes.
///
/// `ImageUtils.getDominantColorsFromImageUrl` needs a `Uint8List` before it can
/// decode the image and generate a palette, and the two platforms get those
/// bytes in fundamentally different ways:
///
/// * **native (iOS / Android / desktop)** — a `file://` path read with
///   `dart:io`, or an http URL read with `NetworkAssetBundle`.
/// * **web** — an http URL fetched over the network. There is no `file://` case
///   here: `LocalStorageManager.getCachedImagePath` always returns null on web,
///   so `AudioPlayerService.broadcastMediaItem` falls back to the remote art
///   URI, which is the correct source in a browser.
///
/// The web branch is required, not just nicer — and BOTH native paths are broken
/// in a browser:
///
/// * `dart:io` is declared for *every* platform in this SDK (see
///   `dart-sdk/lib/libraries.json` — vm, wasm and js, the latter two as stubs
///   with `support_conditional_import: false`), so `import 'dart:io'` compiles
///   on web but `File` throws at runtime.
/// * `NetworkAssetBundle` looks safe because it is a Flutter class, but its
///   constructor eagerly builds a `dart:io` `HttpClient`:
///   `NetworkAssetBundle(Uri baseUrl) : _baseUrl = baseUrl, _httpClient =
///   HttpClient();`. In a browser that is the stub, and constructing it is what
///   produced `Unsupported operation: Platform._version` — the stub throw for
///   `Platform.version`, declared as `external static String _version()` in
///   `dart-sdk/lib/io/platform_impl.dart`. This is the same cause and the same
///   failure as the `Dio` adapter split in
///   `lib/services/api/http_client_adapter.dart`, which is why the reasoning is
///   repeated here rather than cross-referenced: the two look unrelated at the
///   call site and are not.
///
/// So the web implementation imports neither library. It fetches with
/// `package:http`, whose web client goes through XHR/`fetch`.
///
/// The guard is therefore `dart.library.js_interop` (web-only) and **not**
/// `dart.library.io` (true everywhere, including the web stubs).
///
/// Both implementations expose the identical `loadThumbnailBytes()` entry point,
/// so `image_utils.dart` and every consumer of it are unchanged.
library;

export 'thumbnail_source_io.dart'
    if (dart.library.js_interop) 'thumbnail_source_web.dart';