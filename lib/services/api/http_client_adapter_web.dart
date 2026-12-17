/// Browser HTTP adapter, selected for every web compile target by
/// `lib/services/api/http_client_adapter.dart`.
///
/// Deliberately has no `dart:io` import: on web that library is only a stub,
/// and reaching it is what produced the `Platform._version` failure.
library;

import 'package:dio/dio.dart';

/// Creates the adapter `ApiService` installs on its `Dio`.
///
/// Delegates to dio's own `HttpClientAdapter()` factory instead of naming
/// `BrowserHttpClientAdapter` directly, so the web build follows dio's default
/// selection rather than pinning one: `dio/lib/src/adapter.dart` conditionally
/// imports `src/adapters/browser_adapter.dart` when `dart.library.js_interop`
/// is available, and that re-exports `createAdapter` from `dio_web_adapter`.
///
/// The native-only tuning in `http_client_adapter_io.dart` has no browser
/// equivalent — connections are managed by the platform's XHR/`fetch` stack, so
/// there is no `maxConnectionsPerHost` and no `idleTimeout` to set. Requests
/// here are also subject to the browser's CORS rules, which the native
/// `dart:io` client is not.
HttpClientAdapter createHttpClientAdapter() {
  return HttpClientAdapter();
}