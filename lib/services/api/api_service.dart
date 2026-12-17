import 'package:dio/dio.dart';
import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/services/api/http_client_adapter.dart';
import 'package:djsona_mobile/services/api/request_interceptor.dart';

class ApiService {
  ApiService();

  String get basePath {
    return AppConstants.youtubeBasePath;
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

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
    bool? skipInterceptor = false,
  }) {
    late final String urlString;
    if (Uri.tryParse(path)?.hasScheme == false) {
      urlString = "$basePath/$path";
    } else {
      urlString = path;
    }
    return dio.get<T>(
      urlString,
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
    late final String urlString;
    if (Uri.tryParse(path)?.hasScheme == false) {
      urlString = "$basePath/$path";
    } else {
      urlString = path;
    }
    return dio.post<T>(
      urlString,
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
