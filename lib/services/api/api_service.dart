import 'package:dio/dio.dart';
import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/services/api/http_client_adapter.dart';
import 'package:djsona_mobile/services/api/request_interceptor.dart';
import 'package:djsona_mobile/services/api/web_proxy.dart';
import 'package:flutter/foundation.dart';

class ApiService {
  ApiService();

  /// Prefix prepended to scheme-less request paths.
  ///
  /// Native keeps [AppConstants.youtubeBasePath] exactly as it has always been.
  /// On web the same paths go to the local wrapper instead, because the browser
  /// cannot reach youtube.com directly — see `web_proxy.dart`.
  String get basePath {
    if (!kIsWeb) return AppConstants.youtubeBasePath;
    return webProxyBasePath;
  }

  static const Duration _connectTimeout = Duration(milliseconds: 30000);
  static const Duration _receiveTimeout = Duration(milliseconds: 30000);

  // The adapter comes from a conditional export, so this file never imports
  // `dart:io` or names `IOHttpClientAdapter` — both compile on web but throw
  // at runtime there. See http_client_adapter.dart.
  final dio = Dio()..httpClientAdapter = createHttpClientAdapter();
  void init() {
    dio.interceptors.add(RequestInterceptor());
    dio.options.connectTimeout = _connectTimeout;
    dio.options.receiveTimeout = _receiveTimeout;
  }

  /// Turns a caller-supplied [path] into the URL dio actually requests.
  ///
  /// Two cases, and the proxy only ever touches the second:
  ///
  /// * **No scheme** — a path like `"results"`. [basePath] is prepended, which on
  ///   web is the wrapper's prefix, so the browser calls its own origin.
  /// * **Has a scheme** — an absolute URL. Native passes it through untouched. On
  ///   web it is offered to the route table: a URL naming a routed origin is
  ///   rewritten to that route's prefix, and anything else — the deprecated
  ///   `api.spotify.com` URLs, the signed Google-Video hosts
  ///   `DownloaderApiProvider` uses — is returned as-is.
  ///
  /// This is the one place both verbs resolve a URL, which is why the Spotify
  /// webview provider's runtime-captured `_requestPath` and its scraped
  /// `webPlayerJSUrl` are covered without either of them knowing the proxy
  /// exists. Note the branch keeps the original `== false` test rather than a
  /// `?? false`: a path that fails to parse used to fall through to the
  /// absolute branch, and that behaviour is preserved.
  String _resolveUrl(String path) {
    if (Uri.tryParse(path)?.hasScheme == false) return "$basePath/$path";
    if (!kIsWeb) return path;
    return rewriteForProxy(path);
  }

  /// Resolves an absolute external URL for transport by this service's dio.
  ///
  /// [get] and [post] take a *path* and resolve it above, but a caller that
  /// already holds a full URL — the signed Google-Video address a download
  /// needs — has no path to resolve. This is that other half of the same table:
  /// the URL is offered to the route table and comes back rewritten on web, or
  /// untouched on native.
  ///
  /// The platform decision is made inside [resolveExternalUrl] rather than here,
  /// so the `kIsWeb` gate exists in exactly one place and cannot drift between
  /// the two. It matters: the rewritten form is a relative path, which a native
  /// transport cannot send.
  Uri resolveExternalUri(String url) => Uri.parse(resolveExternalUrl(url));

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
    bool? skipInterceptor = false,
  }) {
    return dio.get<T>(
      _resolveUrl(path),
      queryParameters: {...?queryParameters, "hl": "en"},
      options: Options(
        headers: headers,
        extra: {
          'skipInterceptor': skipInterceptor,
        },
      ),
    );
  }

  Future<Response<T>> post<T>(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? headers,
    bool? skipInterceptor = false,
  }) {
    return dio.post<T>(
      _resolveUrl(path),
      data: body,
      options: Options(
        headers: headers,
        extra: {
          'skipInterceptor': skipInterceptor,
        },
      ),
    );
  }
}
