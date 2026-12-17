/// Platform split for the HTTP client adapter that backs `ApiService`.
///
/// `ApiService` builds the one shared `Dio` every provider goes through, so the
/// adapter is chosen here rather than at each call site:
///
/// * **native (iOS / Android / desktop)** — `http_client_adapter_io.dart`,
///   dio's `IOHttpClientAdapter` over a `dart:io` `HttpClient` tuned with
///   `maxConnectionsPerHost` and `idleTimeout`.
/// * **web** — `http_client_adapter_web.dart`, dio's own default adapter, which
///   resolves to `BrowserHttpClientAdapter` (XHR/`fetch`) through the
///   conditional import in `dio/lib/src/adapter.dart`.
///
/// The web branch is required, not just nicer. `dart:io` is declared for *every*
/// platform in this SDK (see `dart-sdk/lib/libraries.json` — vm, wasm and js,
/// the latter two as stubs with `support_conditional_import: false`), so
/// `import 'dart:io'` compiles on web but every member throws at runtime.
/// `ApiService` used to force `IOHttpClientAdapter` unconditionally, which put a
/// stubbed `dart:io` `HttpClient` into the browser request path; the first
/// request there failed as `DioException [unknown]` wrapping
/// `Unsupported operation: Platform._version` — the stub throw for
/// `Platform.version`, declared as `external static String _version()` in
/// `dart-sdk/lib/io/platform_impl.dart`. Splitting the adapter keeps that whole
/// path out of the web bundle instead of merely guarding it.
///
/// The guard is therefore `dart.library.js_interop` (web-only) and **not**
/// `dart.library.io` (true everywhere, including the web stubs) — the same
/// reasoning as the `LocalStorageManager` split in `lib/utils/`.
///
/// Both implementations expose the identical `createHttpClientAdapter()` entry
/// point, so `api_service.dart` and every consumer of it are unchanged.
library;

export 'http_client_adapter_io.dart'
    if (dart.library.js_interop) 'http_client_adapter_web.dart';