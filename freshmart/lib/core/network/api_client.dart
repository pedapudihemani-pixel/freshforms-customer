import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/models/auth_tokens_model.dart';
import 'api_config.dart';
import 'api_exception.dart';
import 'token_storage.dart';

/// Standard backend envelope: `{ success, message, data, meta }`.
class ApiResponse {
  final bool success;
  final String message;
  final dynamic data;
  final dynamic meta;

  const ApiResponse({
    required this.success,
    required this.message,
    this.data,
    this.meta,
  });

  factory ApiResponse.fromBody(dynamic body) {
    if (body is Map) {
      return ApiResponse(
        success: body['success'] != false,
        message: (body['message'] ?? '').toString(),
        data: body['data'],
        meta: body['meta'],
      );
    }
    // Non-enveloped response – expose it as-is.
    return ApiResponse(success: true, message: '', data: body);
  }

  Map<String, dynamic> get dataMap =>
      data is Map ? Map<String, dynamic>.from(data as Map) : <String, dynamic>{};
}

/// Request option flags (stored in `RequestOptions.extra`).
class _Extra {
  static const skipAuth = 'skipAuth';
  static const retried = 'retried';
}

/// Shared HTTP client.
///
/// * Adds `Authorization: Bearer <access_token>` to every request.
/// * Refreshes the access token proactively when it is about to expire and
///   reactively on a `401`, then retries the original request once.
/// * Concurrent requests share a single in-flight refresh call.
/// * When refresh fails the stored session is cleared and
///   [onSessionExpired] is invoked.
class ApiClient {
  ApiClient._() {
    _dio = Dio(_baseOptions());
    _refreshDio = Dio(_baseOptions());
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: _onRequest,
      onError: _onError,
    ));
    if (kDebugMode) {
      _dio.interceptors.add(LogInterceptor(
        request: false,
        requestBody: true,
        responseBody: true,
        requestHeader: false,
        logPrint: (o) => debugPrint(o.toString()),
      ));
    }

    if (!kIsWeb) {
      _resolveReachableBaseUrl();
    }
  }

  static final ApiClient instance = ApiClient._();

  late final Dio _dio;
  late final Dio _refreshDio;
  final TokenStorage _storage = TokenStorage.instance;
  Future<String?>? _probingFuture;
  bool _hasResolvedBaseUrl = false;

  /// Probes [ApiConfig.candidateBaseUrls] in parallel and switches [_dio] and
  /// [_refreshDio] to the first reachable backend URL.
  Future<String?> _resolveReachableBaseUrl({String? excludeUrl}) {
    if (_probingFuture != null) return _probingFuture!;
    final completer = Completer<String?>();
    _probingFuture = completer.future;

    final candidates = ApiConfig.candidateBaseUrls
        .where((u) => u != excludeUrl)
        .toList();
    int remaining = candidates.length;
    if (remaining == 0) {
      _probingFuture = null;
      completer.complete(null);
      return completer.future;
    }

    final probeDio = Dio(
      BaseOptions(
        connectTimeout: const Duration(milliseconds: 2500),
        receiveTimeout: const Duration(milliseconds: 2500),
      ),
    );

    for (final candidate in candidates) {
      probeDio.get('$candidate/health').then((res) {
        if (!completer.isCompleted &&
            res.statusCode != null &&
            res.statusCode! >= 200 &&
            res.statusCode! < 300) {
          _dio.options.baseUrl = candidate;
          _refreshDio.options.baseUrl = candidate;
          _hasResolvedBaseUrl = true;
          debugPrint('ApiClient resolved reachable backend: $candidate');
          completer.complete(candidate);
        }
      }).catchError((_) {}).whenComplete(() {
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete(null);
        }
      });
    }

    completer.future.whenComplete(() {
      _probingFuture = null;
      probeDio.close();
    });
    return completer.future;
  }

  /// Called when the session can no longer be refreshed.
  VoidCallback? onSessionExpired;

  Future<AuthTokensModel?>? _refreshFuture;

  static BaseOptions _baseOptions() => BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: ApiConfig.connectTimeout,
        receiveTimeout: ApiConfig.receiveTimeout,
        // Content-Type is set per request only when there is a body – the
        // backend rejects body-less JSON requests (e.g. DELETE) with a 500.
        contentType: null,
        headers: const {
          'Accept': 'application/json',
        },
      );

  // ── Public request helpers ────────────────────────────────────────────────

  Future<ApiResponse> get(String path,
          {Map<String, dynamic>? query, bool auth = true}) =>
      _send(() => _dio.get(path,
          queryParameters: query, options: _opts(auth: auth)));

  Future<ApiResponse> post(String path,
          {Object? data, bool auth = true, Map<String, String>? headers}) =>
      _send(() => _dio.post(path,
          data: data,
          options: _opts(auth: auth, headers: headers, hasBody: data != null)));

  Future<ApiResponse> patch(String path, {Object? data, bool auth = true}) =>
      _send(() => _dio.patch(path,
          data: data, options: _opts(auth: auth, hasBody: data != null)));

  Future<ApiResponse> put(String path, {Object? data, bool auth = true}) =>
      _send(() => _dio.put(path,
          data: data, options: _opts(auth: auth, hasBody: data != null)));

  Future<ApiResponse> delete(
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    Map<String, String>? headers,
    bool auth = true,
  }) =>
      _send(() => _dio.delete(
            path,
            data: data,
            queryParameters: query,
            options:
                _opts(auth: auth, headers: headers, hasBody: data != null),
          ));

  Options _opts(
          {required bool auth,
          Map<String, String>? headers,
          bool hasBody = false}) =>
      Options(
        extra: {_Extra.skipAuth: !auth},
        headers: headers,
        contentType: hasBody ? Headers.jsonContentType : null,
      );

  Future<ApiResponse> _send(Future<Response<dynamic>> Function() call) async {
    try {
      final res = await call();
      final parsed = ApiResponse.fromBody(res.data);
      if (!parsed.success) {
        throw ApiException(
          parsed.message.isNotEmpty
              ? parsed.message
              : 'Something went wrong. Please try again.',
          statusCode: res.statusCode,
        );
      }
      return parsed;
    } on DioException catch (e) {
      if (!kIsWeb &&
          (e.type == DioExceptionType.connectionTimeout ||
              e.type == DioExceptionType.connectionError)) {
        final failedBaseUrl = e.requestOptions.baseUrl.isNotEmpty
            ? e.requestOptions.baseUrl
            : _dio.options.baseUrl;
        if (_probingFuture != null) {
          await _probingFuture;
        }
        final String? targetUrl = _dio.options.baseUrl != failedBaseUrl
            ? _dio.options.baseUrl
            : await _resolveReachableBaseUrl(excludeUrl: failedBaseUrl);
        if (targetUrl != null) {
          try {
            final retryRes = await call();
            final parsed = ApiResponse.fromBody(retryRes.data);
            if (!parsed.success) {
              throw ApiException(
                parsed.message.isNotEmpty
                    ? parsed.message
                    : 'Something went wrong. Please try again.',
                statusCode: retryRes.statusCode,
              );
            }
            return parsed;
          } on DioException catch (retryErr) {
            throw ApiException.fromDio(retryErr);
          }
        }
      }
      throw ApiException.fromDio(e);
    }
  }

  // ── Interceptor logic ─────────────────────────────────────────────────────

  bool _canRefreshFor(RequestOptions o) =>
      o.extra[_Extra.skipAuth] != true &&
      !AuthEndpoints.noRefresh.contains(o.path);

  Future<void> _onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    if (!kIsWeb && !_hasResolvedBaseUrl && _probingFuture != null) {
      await _probingFuture;
      options.baseUrl = _dio.options.baseUrl;
    }
    if (options.extra[_Extra.skipAuth] == true) {
      return handler.next(options);
    }

    var tokens = await _storage.readTokens();
    if (tokens != null &&
        tokens.isAccessTokenExpired &&
        tokens.refreshToken.isNotEmpty &&
        _canRefreshFor(options)) {
      try {
        tokens = await _refreshTokens();
      } on ApiException catch (e) {
        return handler.reject(DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: e,
        ));
      }
      if (tokens == null) {
        await _expireSession();
        return handler.reject(DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          error: const ApiException(
              'Your session has expired. Please sign in again.',
              statusCode: 401),
        ));
      }
    }

    if (tokens != null && tokens.isValid) {
      options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
    }
    handler.next(options);
  }

  Future<void> _onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final is401 = err.response?.statusCode == 401;

    if (!is401 ||
        !_canRefreshFor(options) ||
        options.extra[_Extra.retried] == true) {
      return handler.next(err);
    }

    final current = await _storage.readTokens();
    if (current == null || current.refreshToken.isEmpty) {
      await _expireSession();
      return handler.next(err);
    }

    final AuthTokensModel? refreshed;
    try {
      refreshed = await _refreshTokens();
    } on ApiException {
      return handler.next(err);
    }
    if (refreshed == null) {
      await _expireSession();
      return handler.next(err);
    }

    try {
      options.extra[_Extra.retried] = true;
      options.headers['Authorization'] = 'Bearer ${refreshed.accessToken}';
      final response = await _dio.fetch(options);
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  /// Refreshes the token pair. Concurrent callers share one network call.
  Future<AuthTokensModel?> _refreshTokens() {
    return _refreshFuture ??= _doRefresh().whenComplete(() {
      _refreshFuture = null;
    });
  }

  Future<AuthTokensModel?> _doRefresh() async {
    final current = await _storage.readTokens();
    if (current == null || current.refreshToken.isEmpty) return null;
    try {
      final res = await _refreshDio.post(
        AuthEndpoints.refreshToken,
        data: {'refreshToken': current.refreshToken},
        options: Options(contentType: Headers.jsonContentType),
      );
      final body = ApiResponse.fromBody(res.data);
      if (!body.success) return null;

      final data = body.dataMap;
      final tokenJson = data['tokens'] is Map
          ? Map<String, dynamic>.from(data['tokens'] as Map)
          : data;
      var tokens = AuthTokensModel.fromJson(tokenJson);
      if (!tokens.isValid) return null;
      // Some backends don't rotate the refresh token.
      if (tokens.refreshToken.isEmpty) {
        tokens = tokens.copyWith(refreshToken: current.refreshToken);
      }
      await _storage.saveTokens(tokens);
      return tokens;
    } on DioException catch (e) {
      // The server rejected the refresh token → session is really over.
      if (e.response != null) return null;
      // Network / timeout problem → keep the session, surface the error.
      throw ApiException.fromDio(e);
    } catch (_) {
      return null;
    }
  }

  Future<void> _expireSession() async {
    await _storage.clear();
    onSessionExpired?.call();
  }
}
