import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/api_config.dart';
import 'token_storage.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;

  const ApiException({
    required this.statusCode,
    required this.message,
  });

  @override
  String toString() => message;
}

class ApiClient {
  final String baseUrl;
  final TokenStorage tokenStorage;
  final http.Client _http;
  final VoidCallback? onUnauthorized;

  Completer<bool>? _refreshCompleter;

  ApiClient({
    required this.tokenStorage,
    this.baseUrl = ApiConfig.baseUrl,
    http.Client? httpClient,
    this.onUnauthorized,
  }) : _http = httpClient ?? http.Client();

  Uri _buildUri(String path, [Map<String, dynamic>? queryParameters]) {
    final normalizedBase =
        baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$normalizedBase$normalizedPath');
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri;
    }
    final filtered = <String, String>{};
    queryParameters.forEach((k, v) {
      if (v != null) filtered[k] = v.toString();
    });
    return uri.replace(queryParameters: filtered);
  }

  Map<String, String> _headers({bool auth = true}) {
    final map = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (auth && tokenStorage.accessToken != null) {
      map['Authorization'] = 'Bearer ${tokenStorage.accessToken}';
    }
    return map;
  }

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    bool auth = true,
  }) =>
      _send('GET', path, query: query, auth: auth);

  Future<dynamic> post(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool auth = true,
  }) =>
      _send('POST', path, body: body, query: query, auth: auth);

  Future<dynamic> put(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool auth = true,
  }) =>
      _send('PUT', path, body: body, query: query, auth: auth);

  Future<dynamic> delete(
    String path, {
    Map<String, dynamic>? query,
    bool auth = true,
  }) =>
      _send('DELETE', path, query: query, auth: auth);

  Future<Uint8List> getBytes(
    String path, {
    Map<String, dynamic>? query,
    bool auth = true,
    bool isRetry = false,
  }) async {
    final uri = _buildUri(path, query);
    final headers = <String, String>{};
    if (auth && tokenStorage.accessToken != null) {
      headers['Authorization'] = 'Bearer ${tokenStorage.accessToken}';
    }
    final response =
        await _http.get(uri, headers: headers).timeout(ApiConfig.requestTimeout);

    if (response.statusCode == 401 && auth && !isRetry) {
      final refreshed = await _tryRefreshToken();
      if (refreshed) {
        return getBytes(path, query: query, auth: auth, isRetry: true);
      } else {
        onUnauthorized?.call();
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }

    throw ApiException(
      statusCode: response.statusCode,
      message: _extractErrorDetail(response.body, response.statusCode),
    );
  }

  Future<dynamic> postMultipartFile(
    String path, {
    required String fieldName,
    required List<int> bytes,
    required String filename,
    bool auth = true,
    bool isRetry = false,
  }) async {
    final uri = _buildUri(path);
    final request = http.MultipartRequest('POST', uri);
    request.headers['Accept'] = 'application/json';
    if (auth && tokenStorage.accessToken != null) {
      request.headers['Authorization'] = 'Bearer ${tokenStorage.accessToken}';
    }
    request.files.add(
      http.MultipartFile.fromBytes(fieldName, bytes, filename: filename),
    );

    final streamed = await _http.send(request).timeout(const Duration(seconds: 60));
    final response = await http.Response.fromStream(streamed);

    if (response.statusCode == 401 && auth && !isRetry) {
      final refreshed = await _tryRefreshToken();
      if (refreshed) {
        return postMultipartFile(
          path,
          fieldName: fieldName,
          bytes: bytes,
          filename: filename,
          auth: auth,
          isRetry: true,
        );
      } else {
        onUnauthorized?.call();
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty || response.statusCode == 204) return null;
      return jsonDecode(response.body);
    }

    throw ApiException(
      statusCode: response.statusCode,
      message: _extractErrorDetail(response.body, response.statusCode),
    );
  }

  String _extractErrorDetail(String body, int statusCode) {
    String detail = 'Request failed ($statusCode).';
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        final rawDetail = decoded['detail'];
        if (rawDetail is String) {
          detail = rawDetail;
        } else if (rawDetail is List && rawDetail.isNotEmpty) {
          final first = rawDetail.first;
          detail = first is Map ? (first['msg']?.toString() ?? detail) : rawDetail.toString();
        } else {
          detail = rawDetail.toString();
        }
      }
    } catch (_) {
      if (body.isNotEmpty) {
        detail = body;
      }
    }
    return detail;
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool auth = true,
    bool isRetry = false,
  }) async {
    final uri = _buildUri(path, query);
    final headers = _headers(auth: auth);
    final encodedBody = body != null ? jsonEncode(body) : null;

    late http.Response response;
    switch (method) {
      case 'GET':
        response = await _http.get(uri, headers: headers).timeout(ApiConfig.requestTimeout);
      case 'POST':
        response = await _http
            .post(uri, headers: headers, body: encodedBody)
            .timeout(ApiConfig.requestTimeout);
      case 'PUT':
        response = await _http
            .put(uri, headers: headers, body: encodedBody)
            .timeout(ApiConfig.requestTimeout);
      case 'DELETE':
        response =
            await _http.delete(uri, headers: headers).timeout(ApiConfig.requestTimeout);
      default:
        throw UnsupportedError('Unsupported HTTP method $method');
    }

    if (response.statusCode == 401 &&
        auth &&
        !isRetry &&
        path != '/auth/login' &&
        path != '/auth/register' &&
        path != '/auth/refresh') {
      final refreshed = await _tryRefreshToken();
      if (refreshed) {
        return _send(
          method,
          path,
          body: body,
          query: query,
          auth: auth,
          isRetry: true,
        );
      } else {
        onUnauthorized?.call();
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty || response.statusCode == 204) {
        return null;
      }
      return jsonDecode(response.body);
    }

    String detail = 'Request failed (${response.statusCode}).';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        final rawDetail = decoded['detail'];
        if (rawDetail is String) {
          detail = rawDetail;
        } else if (rawDetail is List && rawDetail.isNotEmpty) {
          final first = rawDetail.first;
          detail = first is Map ? (first['msg']?.toString() ?? detail) : rawDetail.toString();
        } else {
          detail = rawDetail.toString();
        }
      }
    } catch (_) {
      if (response.body.isNotEmpty) {
        detail = response.body;
      }
    }

    throw ApiException(statusCode: response.statusCode, message: detail);
  }

  Future<bool> _tryRefreshToken() async {
    final refresh = tokenStorage.refreshToken;
    if (refresh == null || refresh.isEmpty) return false;

    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    _refreshCompleter = Completer<bool>();
    try {
      final uri = _buildUri('/auth/refresh');
      final response = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': refresh}),
          )
          .timeout(ApiConfig.requestTimeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        await tokenStorage.saveSession(
          accessToken: data['access_token'] as String,
          refreshToken: data['refresh_token'] as String,
          userJson: data['user'] as Map<String, dynamic>,
        );
        _refreshCompleter!.complete(true);
        return true;
      }
      await tokenStorage.clear();
      _refreshCompleter!.complete(false);
      return false;
    } catch (_) {
      _refreshCompleter!.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }
}
