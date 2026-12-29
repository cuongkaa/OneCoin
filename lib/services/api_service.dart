import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:onemorecoin/services/token_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';

/// Service gọi REST API backend (Tương thích Android/iOS/Desktop/Web + Tự động chống lỗi 5xx Cloud DB)
class ApiService {
  static final ApiService instance = ApiService._();
  ApiService._();

  final http.Client _client = http.Client();

  String? _accessToken;
  String? _refreshToken;
  String? _cachedDeviceId;
  bool _tokensLoaded = false;
  final TokenStore _store = TokenStore();
  Future<bool>? _refreshFuture;

  bool? _cachedReachable;
  DateTime? _lastReachabilityCheck;
  Future<bool>? _inflightHealthCheck;

  static const Duration _onlineCacheTtl = Duration(seconds: 30);
  static const Duration _offlineCacheTtl = Duration(seconds: 20);
  static const Duration _requestTimeout = Duration(seconds: 8);

  /// Đồng bộ toàn bộ dữ liệu nặng hơn nhiều và máy chủ có thể đang khởi động nguội.
  static const Duration _bulkSyncTimeout = Duration(seconds: 60);

  static bool _isNetworkException(Object error) {
    if (error is TimeoutException ||
        error is http.ClientException ||
        error is FormatException) {
      return true;
    }
    final msg = error.toString();
    return msg.contains('SocketException') ||
        msg.contains('Failed to fetch') ||
        msg.contains('XMLHttpRequest') ||
        msg.contains('Connection refused') ||
        msg.contains('HandshakeException') ||
        msg.contains('Network is unreachable');
  }

  static Map<String, dynamic> _safeDecodeBody(String rawBody) {
    if (rawBody.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return {'data': decoded};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _ensureTokensLoaded() async {
    await ApiConfig.ensureLoaded();
    if (_tokensLoaded) return;
    final prefs = await SharedPreferences.getInstance();
    final tokens = await _store.read();
    if (_tokensLoaded) return; // vừa đăng nhập/đăng xuất trong lúc đọc
    _accessToken = tokens.access;
    _refreshToken = tokens.refresh;
    _cachedDeviceId = prefs.getString('device_id');
    _tokensLoaded = true;
  }

  void resetReachabilityCache() {
    _cachedReachable = null;
    _lastReachabilityCheck = null;
  }

  Future<String?> getToken() async {
    await _ensureTokensLoaded();
    return _accessToken;
  }

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _tokensLoaded = true;
    await _store.write(access: accessToken, refresh: refreshToken);
  }

  Future<void> clearToken() async {
    _accessToken = null;
    _refreshToken = null;
    _tokensLoaded = true;
    await _store.clear();
  }

  /// Thu hồi phiên trên máy chủ; lỗi mạng thì bỏ qua (token tự hết hạn).
  Future<void> revokeSession() async {
    await _ensureTokensLoaded();
    final refreshToken = _refreshToken;
    if (refreshToken == null) return;
    await post(ApiConfig.logout, {'refreshToken': refreshToken});
  }

  Future<bool> hasToken() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  Future<Map<String, String>> _headers() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      if (!kIsWeb) 'Connection': 'keep-alive',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  void _markReachable(bool value) {
    _cachedReachable = value;
    _lastReachabilityCheck = DateTime.now();
  }

  Future<bool> _tryRefreshToken() {
    if (_refreshFuture != null) return _refreshFuture!;
    _refreshFuture = _doRefreshToken().whenComplete(() {
      _refreshFuture = null;
    });
    return _refreshFuture!;
  }

  Future<bool> _doRefreshToken() async {
    try {
      await _ensureTokensLoaded();
      if (ApiConfig.isOfflineOnlyMode) return false;
      final refreshToken = _refreshToken;
      if (refreshToken == null || refreshToken.isEmpty) {
        return false;
      }

      final response = await _client
          .post(
            Uri.parse(ApiConfig.refreshToken),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'refreshToken': refreshToken,
              'deviceId': await _getDeviceId(),
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = _safeDecodeBody(response.body);
        await saveTokens(
          accessToken: data['token']?.toString() ?? '',
          refreshToken: data['refreshToken']?.toString() ?? '',
        );
        _markReachable(true);
        return true;
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        await clearToken();
        return false;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<String> _getDeviceId() async {
    await _ensureTokensLoaded();
    if (_cachedDeviceId != null) return _cachedDeviceId!;
    final prefs = await SharedPreferences.getInstance();
    _cachedDeviceId = DateTime.now().millisecondsSinceEpoch.toString();
    await prefs.setString('device_id', _cachedDeviceId!);
    return _cachedDeviceId!;
  }

  Future<bool> isServerReachable({
    Duration timeout = const Duration(milliseconds: 2200),
    bool forceRefresh = false,
  }) async {
    await ApiConfig.ensureLoaded();
    if (ApiConfig.isOfflineOnlyMode) {
      _markReachable(false);
      return false;
    }

    if (!forceRefresh &&
        _cachedReachable != null &&
        _lastReachabilityCheck != null) {
      final age = DateTime.now().difference(_lastReachabilityCheck!);
      final ttl = _cachedReachable! ? _onlineCacheTtl : _offlineCacheTtl;
      if (age < ttl) {
        return _cachedReachable!;
      }
    }

    if (_inflightHealthCheck != null) return _inflightHealthCheck!;

    _inflightHealthCheck = () async {
      try {
        final response =
            await _client.get(Uri.parse(ApiConfig.health)).timeout(timeout);
        final ok = response.statusCode == 200;
        _markReachable(ok);
        return ok;
      } catch (_) {
        _markReachable(false);
        return false;
      } finally {
        _inflightHealthCheck = null;
      }
    }();

    return _inflightHealthCheck!;
  }

  Future<Map<String, dynamic>> register({
    required String username,
    required String email,
    required String password,
    String? displayName,
  }) async {
    await ApiConfig.ensureLoaded();
    if (ApiConfig.isOfflineOnlyMode) {
      return {
        'success': false,
        'networkError': true,
        'offlineMode': true,
        'error': 'Đang ở chế độ Offline cục bộ',
      };
    }

    try {
      final response = await _client
          .post(
            Uri.parse(ApiConfig.register),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': username,
              'email': email,
              'password': password,
              'displayName': displayName ?? username,
              'deviceId': await _getDeviceId(),
            }),
          )
          .timeout(const Duration(seconds: 8));

      final data = _safeDecodeBody(response.body);

      if (response.statusCode == 201 || response.statusCode == 200) {
        _markReachable(true);
        await saveTokens(
          accessToken: data['token']?.toString() ?? '',
          refreshToken: data['refreshToken']?.toString() ?? '',
        );
        return {'success': true, 'user': data['user'], 'token': data['token']};
      }

      // Khi Server Cloud gặp sự cố DB / 5xx (500, 502, 503, 504), đánh dấu serverUnavailable để tự fallback SQLite!
      if (response.statusCode >= 500) {
        _markReachable(false);
        return {
          'success': false,
          'serverUnavailable': true,
          'statusCode': response.statusCode,
          'error': data['error'] ?? 'Máy chủ đám mây đang bảo trì',
        };
      }

      _markReachable(true);
      return {
        'success': false,
        'statusCode': response.statusCode,
        'error': data['error'] ?? 'Đăng ký thất bại',
      };
    } catch (e) {
      if (_isNetworkException(e)) {
        _markReachable(false);
        return {
          'success': false,
          'networkError': true,
          'error': 'Không thể kết nối đến máy chủ (${ApiConfig.baseUrl})',
        };
      }
      return {
        'success': false,
        'serverUnavailable': true,
        'error': 'Lỗi phản hồi máy chủ: $e',
      };
    }
  }

  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
  }) async {
    await ApiConfig.ensureLoaded();
    if (ApiConfig.isOfflineOnlyMode) {
      return {
        'success': false,
        'networkError': true,
        'offlineMode': true,
        'error': 'Đang ở chế độ Offline cục bộ',
      };
    }

    try {
      final response = await _client
          .post(
            Uri.parse(ApiConfig.login),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': username,
              'password': password,
              'deviceId': await _getDeviceId(),
            }),
          )
          .timeout(const Duration(seconds: 8));

      final data = _safeDecodeBody(response.body);

      if (response.statusCode == 200) {
        _markReachable(true);
        await saveTokens(
          accessToken: data['token']?.toString() ?? '',
          refreshToken: data['refreshToken']?.toString() ?? '',
        );
        return {'success': true, 'user': data['user'], 'token': data['token']};
      }

      if (response.statusCode >= 500) {
        _markReachable(false);
        return {
          'success': false,
          'serverUnavailable': true,
          'statusCode': response.statusCode,
          'error': data['error'] ?? 'Máy chủ đám mây đang bảo trì',
        };
      }

      _markReachable(true);
      return {
        'success': false,
        'statusCode': response.statusCode,
        'error': data['error'] ?? 'Đăng nhập thất bại',
      };
    } catch (e) {
      if (_isNetworkException(e)) {
        _markReachable(false);
        return {
          'success': false,
          'networkError': true,
          'error': 'Không thể kết nối đến máy chủ (${ApiConfig.baseUrl})',
        };
      }
      return {
        'success': false,
        'serverUnavailable': true,
        'error': 'Lỗi phản hồi máy chủ: $e',
      };
    }
  }

  Future<Map<String, dynamic>> getProfile() =>
      _authenticatedGet(ApiConfig.profile);

  Future<Map<String, dynamic>> updateProfile({
    String? displayName,
    String? username,
  }) {
    return _authenticatedPut(ApiConfig.profile, {
      if (displayName != null) 'displayName': displayName,
      if (username != null) 'username': username,
    });
  }

  Future<Map<String, dynamic>> changePassword({
    required String oldPassword,
    required String newPassword,
  }) {
    return _authenticatedPut(ApiConfig.changePassword, {
      'oldPassword': oldPassword,
      'newPassword': newPassword,
    });
  }

  Future<Map<String, dynamic>> _authenticatedGet(String url) async {
    var result = await get(url);
    if (result['statusCode'] == 401 && await _tryRefreshToken()) {
      result = await get(url);
    }
    return result;
  }

  Future<Map<String, dynamic>> _authenticatedPut(
      String url, Map<String, dynamic> body) async {
    var result = await put(url, body);
    if (result['statusCode'] == 401 && await _tryRefreshToken()) {
      result = await put(url, body);
    }
    return result;
  }

  Future<Map<String, dynamic>> get(String url,
      {Duration timeout = _requestTimeout}) async {
    await ApiConfig.ensureLoaded();
    if (ApiConfig.isOfflineOnlyMode) {
      return {'success': false, 'networkError': true, 'error': 'Offline mode'};
    }
    try {
      var response = await _client
          .get(Uri.parse(url), headers: await _headers())
          .timeout(timeout);
      if (response.statusCode == 401 && await _tryRefreshToken()) {
        response = await _client
            .get(Uri.parse(url), headers: await _headers())
            .timeout(timeout);
      }
      _markReachable(response.statusCode < 500);
      return {
        'success': response.statusCode == 200,
        'data': _safeDecodeBody(response.body),
        'statusCode': response.statusCode,
      };
    } catch (e) {
      if (_isNetworkException(e)) {
        _markReachable(false);
        return {
          'success': false,
          'networkError': true,
          'error': 'Mất kết nối máy chủ',
        };
      }
      return {'success': false, 'error': 'Lỗi: $e'};
    }
  }

  Future<Map<String, dynamic>> post(String url, Map<String, dynamic> body,
      {Duration timeout = _requestTimeout}) async {
    await ApiConfig.ensureLoaded();
    if (ApiConfig.isOfflineOnlyMode) {
      return {'success': false, 'networkError': true, 'error': 'Offline mode'};
    }
    try {
      final encoded = jsonEncode(body);
      var response = await _client
          .post(Uri.parse(url), headers: await _headers(), body: encoded)
          .timeout(timeout);

      if (response.statusCode == 401 && await _tryRefreshToken()) {
        response = await _client
            .post(Uri.parse(url), headers: await _headers(), body: encoded)
            .timeout(timeout);
      }
      _markReachable(response.statusCode < 500);
      return {
        'success': response.statusCode == 200 || response.statusCode == 201,
        'data': _safeDecodeBody(response.body),
        'statusCode': response.statusCode,
      };
    } catch (e) {
      if (_isNetworkException(e)) {
        _markReachable(false);
        return {
          'success': false,
          'networkError': true,
          'error': 'Mất kết nối máy chủ',
        };
      }
      return {'success': false, 'error': 'Lỗi: $e'};
    }
  }

  Future<Map<String, dynamic>> put(
      String url, Map<String, dynamic> body) async {
    await ApiConfig.ensureLoaded();
    if (ApiConfig.isOfflineOnlyMode) {
      return {'success': false, 'networkError': true, 'error': 'Offline mode'};
    }
    try {
      final encoded = jsonEncode(body);
      var response = await _client
          .put(Uri.parse(url), headers: await _headers(), body: encoded)
          .timeout(_requestTimeout);

      if (response.statusCode == 401 && await _tryRefreshToken()) {
        response = await _client
            .put(Uri.parse(url), headers: await _headers(), body: encoded)
            .timeout(_requestTimeout);
      }
      _markReachable(response.statusCode < 500);
      return {
        'success': response.statusCode == 200,
        'data': _safeDecodeBody(response.body),
        'statusCode': response.statusCode,
      };
    } catch (e) {
      if (_isNetworkException(e)) {
        _markReachable(false);
        return {
          'success': false,
          'networkError': true,
          'error': 'Mất kết nối máy chủ',
        };
      }
      return {'success': false, 'error': 'Lỗi: $e'};
    }
  }

  Future<Map<String, dynamic>> delete(String url,
      {Map<String, dynamic>? body, Duration timeout = _requestTimeout}) async {
    await ApiConfig.ensureLoaded();
    if (ApiConfig.isOfflineOnlyMode) {
      return {'success': false, 'networkError': true, 'error': 'Offline mode'};
    }
    try {
      var response = await _client
          .delete(Uri.parse(url), headers: await _headers(),
              body: body == null ? null : jsonEncode(body))
          .timeout(timeout);

      if (response.statusCode == 401 && await _tryRefreshToken()) {
        response = await _client
            .delete(Uri.parse(url), headers: await _headers(),
              body: body == null ? null : jsonEncode(body))
            .timeout(timeout);
      }
      _markReachable(response.statusCode < 500);
      return {
        'success': response.statusCode == 200,
        'data': _safeDecodeBody(response.body),
        'statusCode': response.statusCode,
      };
    } catch (e) {
      if (_isNetworkException(e)) {
        _markReachable(false);
        return {
          'success': false,
          'networkError': true,
          'error': 'Mất kết nối máy chủ',
        };
      }
      return {'success': false, 'error': 'Lỗi: $e'};
    }
  }

  Future<Map<String, dynamic>> syncUpload(Map<String, dynamic> allData) =>
      post(ApiConfig.syncUpload, allData, timeout: _bulkSyncTimeout);

  /// [since]: chỉ lấy thay đổi kể từ mốc `syncedAt` của lần tải trước.
  Future<Map<String, dynamic>> syncDownload({String? since}) => get(
      since == null
          ? ApiConfig.syncDownload
          : '${ApiConfig.syncDownload}?since=${Uri.encodeQueryComponent(since)}',
      timeout: _bulkSyncTimeout);

  Future<Map<String, dynamic>> wipeCloudData(String password) =>
      delete(ApiConfig.syncData, body: {'password': password}, timeout: _bulkSyncTimeout);
}
