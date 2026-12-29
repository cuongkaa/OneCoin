import 'package:shared_preferences/shared_preferences.dart';

/// API Configuration
/// Hỗ trợ cả cấu hình lúc build (--dart-define=API_BASE_URL=...) LẪN cấu hình động ngay trên điện thoại
/// (chuyển đổi giữa Cloud Render, IP LAN nội bộ 192.168.x.x:3000 hoặc Chế độ Offline cục bộ).
class ApiConfig {
  static const String compileTimeBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://onecoin-backend.onrender.com',
  );

  static String? _customBaseUrl;
  static bool _offlineOnlyMode = false;
  static bool _loaded = false;

  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString('custom_api_base_url');
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      _customBaseUrl = _cleanUrl(savedUrl);
    }
    _offlineOnlyMode = prefs.getBool('force_offline_mode') ?? false;
    _loaded = true;
  }

  static String _cleanUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static bool get isOfflineOnlyMode => _offlineOnlyMode;

  static String get baseUrl {
    if (_customBaseUrl != null && _customBaseUrl!.isNotEmpty) {
      return _customBaseUrl!;
    }
    return compileTimeBaseUrl;
  }

  static Future<void> setServerConfig({
    String? customUrl,
    required bool offlineOnly,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    _offlineOnlyMode = offlineOnly;
    await prefs.setBool('force_offline_mode', offlineOnly);

    if (customUrl == null || customUrl.trim().isEmpty) {
      _customBaseUrl = null;
      await prefs.remove('custom_api_base_url');
    } else {
      _customBaseUrl = _cleanUrl(customUrl);
      await prefs.setString('custom_api_base_url', _customBaseUrl!);
    }
    _loaded = true;
  }

  // Auth endpoints
  static String get login => '$baseUrl/auth/login';
  static String get register => '$baseUrl/auth/register';
  static String get profile => '$baseUrl/auth/profile';
  static String get changePassword => '$baseUrl/auth/change-password';
  static String get refreshToken => '$baseUrl/auth/refresh';
  static String get logout => '$baseUrl/auth/logout';

  // Data endpoints
  static String get wallets => '$baseUrl/wallets';
  static String get groups => '$baseUrl/groups';
  static String get groupsInit => '$baseUrl/groups/init';
  static String get transactions => '$baseUrl/transactions';
  static String get transactionsSync => '$baseUrl/transactions/sync';
  static String get budgets => '$baseUrl/budgets';
  static String get loans => '$baseUrl/loans';
  static String get loanPayments => '$baseUrl/loans/payments';
  static String get reminders => '$baseUrl/reminders';

  // Sync & AI endpoints
  static String get syncUpload => '$baseUrl/sync/upload';
  static String get syncDownload => '$baseUrl/sync/download';
  static String get syncData => '$baseUrl/sync/data';
  static String get aiParseTransaction => '$baseUrl/ai/parse-transaction';
  static String get aiScanReceipt => '$baseUrl/ai/scan-receipt';

  // Health check
  static String get health => '$baseUrl/health';
}
