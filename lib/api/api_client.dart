import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../utils/json_parse.dart';

class ApiClient {
  static String get baseUrl => AppConfig.baseUrl;

  String? _accessToken;
  String? _refreshToken;

  static final http.Client _sharedHttp = http.Client();

  /// Shared by every instance: the server rotates refresh tokens, so two
  /// refreshes running at once would invalidate each other.
  static Future<bool>? _refreshInFlight;

  final http.Client _http;

  ApiClient({http.Client? httpClient}) : _http = httpClient ?? _sharedHttp {
    loadTokens();
  }

  Future<void> loadTokens() async {
    final prefs = await SharedPreferences.getInstance();
    _accessToken = prefs.getString('access_token');
    _refreshToken = prefs.getString('refresh_token');
  }

  Future<void> setTokens(String access, String refresh) async {
    _accessToken = access;
    _refreshToken = refresh;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', access);
    await prefs.setString('refresh_token', refresh);
  }

  Future<void> clearTokens() async {
    _accessToken = null;
    _refreshToken = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
  }

  String? get accessToken => _accessToken;

  Future<Map<String, String>> _getHeaders({bool skipAuth = false}) async {
    if (_accessToken == null) await loadTokens();
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_accessToken != null && !skipAuth) {
      headers['Authorization'] = 'Bearer $_accessToken';
    }
    return headers;
  }

  Future<dynamic> get(String endpoint, {bool skipAuth = false}) =>
      _send('GET', endpoint, skipAuth,
          (url, headers) => _http.get(url, headers: headers));

  Future<dynamic> postMultipart(String endpoint, String filePath,
          {String? fieldName, bool skipAuth = false}) =>
      _send('POST MULTIPART', endpoint, skipAuth, (url, headers) async {
        // A multipart request can only be sent once, so build it each time.
        final request = http.MultipartRequest('POST', url);
        // Let MultipartRequest set the boundary.
        headers.remove('Content-Type');
        request.headers.addAll(headers);
        request.files.add(await http.MultipartFile.fromPath(
          fieldName ?? 'file',
          filePath,
        ));
        return http.Response.fromStream(await _http.send(request));
      }, logBody: 'File: $filePath');

  /// Sends form fields with any number of files, all under [fileField].
  Future<dynamic> sendForm(
    String method,
    String endpoint, {
    required Map<String, String> fields,
    String fileField = 'file',
    List<String> filePaths = const [],
  }) =>
      _send('$method FORM', endpoint, false, (url, headers) async {
        final request = http.MultipartRequest(method, url);
        headers.remove('Content-Type');
        request.headers.addAll(headers);
        request.fields.addAll(fields);
        for (final path in filePaths) {
          request.files
              .add(await http.MultipartFile.fromPath(fileField, path));
        }
        return http.Response.fromStream(await _http.send(request));
      }, logBody: 'Fields: ${fields.keys.join(', ')}; ${filePaths.length} files');

  Future<dynamic> post(String endpoint,
      {dynamic body, bool skipAuth = false}) {
    final encoded = body != null ? jsonEncode(body) : null;
    return _send('POST', endpoint, skipAuth,
        (url, headers) => _http.post(url, headers: headers, body: encoded),
        logBody: encoded);
  }

  Future<dynamic> patch(String endpoint,
      {dynamic body, bool skipAuth = false}) {
    final encoded = body != null ? jsonEncode(body) : null;
    return _send('PATCH', endpoint, skipAuth,
        (url, headers) => _http.patch(url, headers: headers, body: encoded),
        logBody: encoded);
  }

  Future<dynamic> delete(String endpoint, {bool skipAuth = false}) => _send(
      'DELETE',
      endpoint,
      skipAuth,
      (url, headers) => _http.delete(url, headers: headers));

  /// Sends a request, refreshing the session and retrying once on a 401.
  Future<dynamic> _send(
    String method,
    String endpoint,
    bool skipAuth,
    Future<http.Response> Function(Uri url, Map<String, String> headers)
        request, {
    String? logBody,
  }) async {
    final url = '$baseUrl$endpoint';
    _logRequest(method, url, body: logBody);

    try {
      final headers = await _getHeaders(skipAuth: skipAuth);
      final usedToken = _accessToken;
      var response = await request(Uri.parse(url), headers);

      if (!skipAuth &&
          response.statusCode == 401 &&
          await _refreshSession(usedToken)) {
        response = await request(
            Uri.parse(url), await _getHeaders(skipAuth: skipAuth));
      }

      _logResponse(method, url, response);
      return _handleResponse(response);
    } catch (e) {
      _logError(method, url, e);
      rethrow;
    }
  }

  /// Returns true when there's a newer access token to retry with.
  Future<bool> _refreshSession(String? staleToken) async {
    final refreshed = await (_refreshInFlight ??=
        _refreshAccessToken(staleToken)
            .whenComplete(() => _refreshInFlight = null));
    // Another instance may have done the refresh.
    await loadTokens();
    return refreshed;
  }

  Future<bool> _refreshAccessToken(String? staleToken) async {
    try {
      await loadTokens();
      // Already refreshed by an earlier request.
      if (_accessToken != null && _accessToken != staleToken) return true;
      if (_refreshToken == null) return false;

      final response = await _http.post(
        Uri.parse('$baseUrl/api/auth/token/refresh/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh': _refreshToken}),
      );
      if (response.statusCode != 200) return false;

      final data = asMap(unwrapData(jsonDecode(response.body)));
      final access = data['access']?.toString();
      if (access == null) return false;
      await setTokens(access, data['refresh']?.toString() ?? _refreshToken!);
      return true;
    } catch (e) {
      debugPrint('Token Refresh Error: $e');
      return false;
    }
  }

  dynamic _handleResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return null;
      return jsonDecode(response.body);
    } else {
      // Try to parse error message
      String errorMessage = 'API Error: ${response.statusCode}';
      try {
        final body = jsonDecode(response.body);
        if (body is Map) {
          if (body['message'] != null) {
            errorMessage = body['message'];
          } else if (body['detail'] != null) {
            errorMessage = body['detail'];
          } else if (body['error'] != null) {
            errorMessage = body['error'];
          }
        }
      } catch (_) {
        // Fallback to raw body if JSON decode fails
        if (response.body.isNotEmpty) {
          errorMessage = 'API Error: ${response.statusCode} ${response.body}';
        }
      }
      throw Exception(errorMessage);
    }
  }

  void _logRequest(String method, String url, {String? body}) {
    debugPrint('----------------------------------------------------------------');
    debugPrint('🌐 API REQUEST: $method $url');
    if (body != null) debugPrint('📦 Body: $body');
    debugPrint('----------------------------------------------------------------');
  }

  void _logResponse(String method, String url, http.Response response) {
    debugPrint('----------------------------------------------------------------');
    debugPrint('✅ API RESPONSE: $method $url');
    debugPrint('📊 Status: ${response.statusCode}');
    debugPrint(
        '📄 Data: ${response.body.length > 500 ? "${response.body.substring(0, 500)}..." : response.body}');
    debugPrint('----------------------------------------------------------------');
  }

  void _logError(String method, String url, Object error) {
    debugPrint('----------------------------------------------------------------');
    debugPrint('❌ API ERROR: $method $url');
    debugPrint('⚠️ Details: $error');
    debugPrint('----------------------------------------------------------------');
  }
}
