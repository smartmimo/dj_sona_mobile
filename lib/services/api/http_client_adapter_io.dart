/// `dart:io` HTTP adapter, selected for every non-web compile target by
/// `lib/services/api/http_client_adapter.dart`.
///
/// Never compiled for web: `dart:io` resolves there only as a stub, so the
/// `HttpClient` built here would throw on first use (see the note in
/// `http_client_adapter.dart`).
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Creates the adapter `ApiService` installs on its `Dio`.
///
/// `maxConnectionsPerHost` and `idleTimeout` are the knobs the app has always
/// set. `dart:io` exposes them and the browser adapter does not, which is the
/// only reason the two implementations differ.
HttpClientAdapter createHttpClientAdapter() {
  return IOHttpClientAdapter(
    createHttpClient: () {
      return HttpClient()
        ..maxConnectionsPerHost = 100
        ..idleTimeout = const Duration(seconds: 30);
    },
  );
}