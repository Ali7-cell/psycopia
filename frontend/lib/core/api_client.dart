import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Centralized API client with environment-configured baseUrl, timeouts,
/// token injection, and single-flight auto-refresh.
class ApiClient {
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const Duration _timeout = Duration(seconds: 45);

  /// Override at build time via `--dart-define=API_BASE_URL=...` for local dev.
  /// Defaults to the live FastAPI Cloud production backend.
  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl;
    return 'https://psycopia.fastapicloud.dev';
  }

  static const _accessTokenKey = 'psycopia_access_token';
  static const _refreshTokenKey = 'psycopia_refresh_token';
  static Future<bool>? _refreshInFlight;

  // ── Token persistence ─────────────────────────────────────

  static Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accessTokenKey, accessToken);
    await prefs.setString(_refreshTokenKey, refreshToken);
  }

  static Future<String?> getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_accessTokenKey);
  }

  static Future<String?> getRefreshToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_refreshTokenKey);
  }

  static Future<void> clearTokens() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accessTokenKey);
    await prefs.remove(_refreshTokenKey);
  }

  static Future<bool> hasTokens() async {
    final token = await getAccessToken();
    return token != null && token.isNotEmpty;
  }

  // ── Decode JWT role from access token ─────────────────────

  static String? getRoleFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = json.decode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload['role'] as String?;
    } catch (_) {
      return null;
    }
  }

  static String? getUserIdFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = json.decode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload['sub'] as String?;
    } catch (_) {
      return null;
    }
  }

  // ── User-friendly error formatting ────────────────────────

  static String formatError(Object error) {
    final host = Uri.tryParse(baseUrl)?.host ?? baseUrl;
    if (error is ApiException) return error.message;
    if (error is TimeoutException) {
      return 'Connection to $host timed out. Check internet (4G/Wi-Fi) and try again.';
    }
    if (error is SocketException || error is http.ClientException) {
      return 'Unable to reach $host. Check internet (4G/Wi-Fi) and try again.';
    }
    return 'Something went wrong. Please try again.';
  }

  // ── HTTP helpers with auth injection ──────────────────────

  static Future<Map<String, String>> _authHeaders() async {
    final token = await getAccessToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Attempt to refresh the access token using the stored refresh token.
  /// Single-flight guarded so concurrent 401s do not race rotation.
  static Future<bool> _tryRefresh() {
    if (_refreshInFlight != null) return _refreshInFlight!;
    _refreshInFlight = _performRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
    return _refreshInFlight!;
  }

  static Future<bool> _performRefresh() async {
    final refreshToken = await getRefreshToken();
    if (refreshToken == null) return false;

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/v1/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'refresh_token': refreshToken}),
          )
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        await saveTokens(
          accessToken: data['access_token'],
          refreshToken: data['refresh_token'],
        );
        return true;
      }
    } catch (_) {
      // Refresh failed
    }
    return false;
  }

  /// Perform a GET request with auto token refresh on 401.
  static Future<http.Response> get(String path,
      {Map<String, String>? queryParams}) async {
    var uri = Uri.parse('$baseUrl$path');
    if (queryParams != null) {
      uri = uri.replace(queryParameters: queryParams);
    }

    var headers = await _authHeaders();
    var response = await http.get(uri, headers: headers).timeout(_timeout);

    if (response.statusCode == 401 && !path.startsWith('/api/v1/auth/')) {
      final refreshed = await _tryRefresh();
      if (refreshed) {
        headers = await _authHeaders();
        response = await http.get(uri, headers: headers).timeout(_timeout);
      }
    }
    return response;
  }

  /// Perform a POST request with auto token refresh on 401.
  static Future<http.Response> post(String path,
      {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$baseUrl$path');
    var headers = await _authHeaders();
    var response = await http
        .post(
          uri,
          headers: headers,
          body: body != null ? json.encode(body) : null,
        )
        .timeout(_timeout);

    if (response.statusCode == 401 && !path.startsWith('/api/v1/auth/')) {
      final refreshed = await _tryRefresh();
      if (refreshed) {
        headers = await _authHeaders();
        response = await http
            .post(
              uri,
              headers: headers,
              body: body != null ? json.encode(body) : null,
            )
            .timeout(_timeout);
      }
    }
    return response;
  }

  /// Perform a PUT request with auto token refresh on 401.
  static Future<http.Response> put(String path,
      {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$baseUrl$path');
    var headers = await _authHeaders();
    var response = await http
        .put(
          uri,
          headers: headers,
          body: body != null ? json.encode(body) : null,
        )
        .timeout(_timeout);

    if (response.statusCode == 401 && !path.startsWith('/api/v1/auth/')) {
      final refreshed = await _tryRefresh();
      if (refreshed) {
        headers = await _authHeaders();
        response = await http
            .put(
              uri,
              headers: headers,
              body: body != null ? json.encode(body) : null,
            )
            .timeout(_timeout);
      }
    }
    return response;
  }

  /// Download raw bytes (for PDF, CSV).
  static Future<http.Response> getBytes(String path) async {
    final uri = Uri.parse('$baseUrl$path');
    var headers = await _authHeaders();
    headers.remove('Content-Type');
    var response = await http.get(uri, headers: headers).timeout(_timeout);

    if (response.statusCode == 401 && !path.startsWith('/api/v1/auth/')) {
      final refreshed = await _tryRefresh();
      if (refreshed) {
        headers = await _authHeaders();
        headers.remove('Content-Type');
        response = await http.get(uri, headers: headers).timeout(_timeout);
      }
    }
    return response;
  }
}

/// Typed API exception for consistent error handling in the UI.
class ApiException implements Exception {
  final int statusCode;
  final String message;

  ApiException(this.statusCode, this.message);

  @override
  String toString() => 'ApiException($statusCode): $message';

  /// Parse an error message from a backend JSON response.
  static ApiException fromResponse(http.Response response) {
    try {
      final body = json.decode(response.body);
      final detail = body['detail'] ?? body['message'] ?? 'Unknown error';
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] != null) {
          final msg = first['msg'].toString().replaceFirst(RegExp(r'^Value error,\s*'), '');
          return ApiException(response.statusCode, msg);
        }
      }
      return ApiException(response.statusCode, detail.toString());
    } catch (_) {
      return ApiException(response.statusCode, response.body);
    }
  }
}
