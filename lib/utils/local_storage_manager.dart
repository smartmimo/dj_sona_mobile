/// Platform split for `LocalStorageManager`.
///
/// The manager is registered once in `service_locator.dart` and every consumer
/// imports it through this single path, so the platform choice is made here
/// rather than at each call site:
///
/// * **native (iOS / Android / desktop)** — `storage/local_storage_manager_io.dart`,
///   a directory tree of GZipped JSON records under the app's library or
///   documents folder (`path_provider`).
/// * **web** — `storage/local_storage_manager_web.dart`, key/value records in
///   the browser's `localStorage` under a `djsona:` prefix.
///
/// The web branch is required, not just nicer: `dart:io` is declared for *every*
/// platform in this SDK (see `dart-sdk/lib/libraries.json` — vm, wasm and js,
/// the latter two as stubs with `support_conditional_import: false`), so it
/// compiles on web but `Platform` / `Directory` / `File` throw at runtime, and
/// `path_provider` has no web implementation at all. That is why
/// `LocalStorageManager.create()` could never succeed in a browser.
///
/// The guard is therefore `dart.library.js_interop` (web-only) and **not**
/// `dart.library.io` (true everywhere, including the web stubs).
///
/// Both implementations expose the identical public API, so nothing outside
/// this file and `storage/` needs to change when the split is made.
library;

export 'storage/local_storage_manager_io.dart'
    if (dart.library.js_interop) 'storage/local_storage_manager_web.dart';