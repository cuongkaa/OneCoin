import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lưu token đăng nhập trong Keystore (Android) / Keychain (iOS).
/// Bản cũ lưu dạng chữ thường trong SharedPreferences: chuyển sang rồi xoá.
class TokenStore {
  static const _access = 'jwt_token';
  static const _refresh = 'refresh_token';
  static const _secure = FlutterSecureStorage();

  Future<({String? access, String? refresh})> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacyAccess = prefs.getString(_access);
      final legacyRefresh = prefs.getString(_refresh);
      if (legacyAccess != null || legacyRefresh != null) {
        // Chỉ xoá bản cũ khi đã ghi được bản mới, nếu không sẽ mất phiên
        if (await write(access: legacyAccess, refresh: legacyRefresh)) {
          await _removeLegacy(prefs);
        }
        return (access: legacyAccess, refresh: legacyRefresh);
      }
      return (
        access: await _secure.read(key: _access),
        refresh: await _secure.read(key: _refresh),
      );
    } catch (e) {
      // Khoá mã hoá hỏng (vd khôi phục sao lưu sang máy khác): phải đăng nhập lại
      debugPrint('[TokenStore] Không đọc được token: $e');
      return (access: null, refresh: null);
    }
  }

  /// Trả về false nếu thiết bị không ghi được: phiên vẫn dùng được tới khi đóng app.
  Future<bool> write({String? access, String? refresh}) async {
    try {
      await _secure.write(key: _access, value: access);
      await _secure.write(key: _refresh, value: refresh);
      return true;
    } catch (e) {
      debugPrint('[TokenStore] Không ghi được token: $e');
      return false;
    }
  }

  Future<void> clear() async {
    await _removeLegacy(await SharedPreferences.getInstance());
    await write();
  }

  Future<void> _removeLegacy(SharedPreferences prefs) async {
    await prefs.remove(_access);
    await prefs.remove(_refresh);
  }
}
