import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/database_helper.dart';
import '../services/api_service.dart';
import '../services/api_config.dart';
import '../services/sync_service.dart';
import '../services/sync_queue.dart';
import '../services/session_events.dart';
import '../services/local_data.dart';
import '../utils/notification_helper.dart';

/// Kết quả đăng xuất: [done] = false nghĩa là còn dữ liệu sẽ mất nếu xoá máy.
class LogoutResult {
  const LogoutResult.done()
      : done = true,
        unsynced = 0,
        localOnly = false;
  const LogoutResult.blocked({this.unsynced = 0, this.localOnly = false})
      : done = false;

  final bool done;
  final int unsynced;

  /// Dữ liệu chỉ có trên máy này, chưa gắn với tài khoản đám mây nào.
  final bool localOnly;
}

class StorageStageProxy extends ChangeNotifier {
  static const int _kdfIterations = 10000;
  static const int _maxPinAttempts = 5;

  /// [loginUser] trả về mã này khi người dùng tự bấm Huỷ.
  static const String loginCancelled = 'LOGIN_CANCELLED';
  static const int _pinLockoutSeconds = 60;

  bool _isLogin = false;

  /// Màn hình PIN lúc mở app đang hiện, không cần khoá thêm lớp nữa.
  bool awaitingPin = false;
  Map<String, dynamic>? _currentUser;
  bool _isOnline = false;
  final Completer<void> _initCompleter = Completer<void>();

  StorageStageProxy() {
    _init();
  }

  /// Đảm bảo dữ liệu phiên đăng nhập đã đọc xong từ SharedPreferences trước khi điều hướng
  Future<void> ensureInitialized() => _initCompleter.future;

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isLogin = prefs.getBool('isLogin') ?? false;
      final userStr = prefs.getString('user');
      if (userStr != null) {
        _currentUser = jsonDecode(userStr);
      }
      await LocalData.instance.migrateOwner();
      if (!_initCompleter.isCompleted) {
        _initCompleter.complete();
      }
      notifyListeners();

      // Kiểm tra kết nối server bất đồng bộ không chặn màn hình khởi động
      _isOnline = await ApiService.instance.isServerReachable();
      notifyListeners();
    } catch (e) {
      if (!_initCompleter.isCompleted) {
        _initCompleter.complete();
      }
    }
  }

  bool get isLogin => _isLogin;
  bool get isOnline => _isOnline;

  set isLogin(bool value) {
    _isLogin = value;
    SharedPreferences.getInstance().then((prefs) {
      prefs.setBool('isLogin', value);
    });
    notifyListeners();
  }

  Future<void> saveInfoUser(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  Future<String?> getInfoUserAsync(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  /// Legacy SHA-256 (chỉ dùng để tương thích ngược và tự nâng cấp tài khoản cũ)
  static String _legacyHash(String input) {
    return sha256.convert(utf8.encode(input)).toString();
  }

  /// Băm mật khẩu / mã PIN an toàn với Salt ngẫu nhiên 16-byte + 10.000 vòng lặp SHA-256
  static String _hashSecretWithSalt(String secret, {String? saltHex}) {
    final String actualSalt;
    if (saltHex != null && saltHex.isNotEmpty) {
      actualSalt = saltHex;
    } else {
      final rng = Random.secure();
      final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
      actualSalt = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    }

    List<int> digestBytes = utf8.encode('$actualSalt:$secret');
    for (int i = 0; i < _kdfIterations; i++) {
      digestBytes = sha256.convert(digestBytes).bytes;
    }
    final hashHex = digestBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'v2\$$actualSalt\$$hashHex';
  }

  /// So sánh hằng thời gian (Constant-time comparison) hỗ trợ cả chuẩn v2$ và legacy
  static bool _verifyHashedSecret(String input, String storedHash) {
    if (storedHash.startsWith('v2\$')) {
      final parts = storedHash.split('\$');
      if (parts.length != 3) return false;
      final candidate = _hashSecretWithSalt(input, saltHex: parts[1]);
      return _constantTimeEquals(candidate, storedHash);
    }
    return _constantTimeEquals(_legacyHash(input), storedHash);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Chạy thuật toán băm trên Isolate phụ (Mobile/Desktop) và fallback an toàn trên Chrome Web (kIsWeb)
  static Future<String> _hashSecretAsync(String secret) async {
    if (kIsWeb) {
      await Future<void>.delayed(Duration.zero);
      return _hashSecretWithSalt(secret);
    }
    try {
      return await Isolate.run(() => _hashSecretWithSalt(secret));
    } on UnsupportedError {
      return _hashSecretWithSalt(secret);
    }
  }

  static Future<bool> _verifySecretAsync(String input, String storedHash) async {
    if (kIsWeb) {
      await Future<void>.delayed(Duration.zero);
      return _verifyHashedSecret(input, storedHash);
    }
    try {
      return await Isolate.run(() => _verifyHashedSecret(input, storedHash));
    } on UnsupportedError {
      return _verifyHashedSecret(input, storedHash);
    }
  }

  /// Đăng ký: Gọi thẳng API, tự động chuyển mượt sang lưu cục bộ SQLite nếu mất mạng HOẶC máy chủ Cloud bị lỗi 5xx
  Future<String?> registerUser({
    required String username,
    required String email,
    required String password,
    required String displayName,
  }) async {
    final result = await ApiService.instance.register(
      username: username,
      email: email,
      password: password,
      displayName: displayName,
    );

    final bool cloudDown =
        result['networkError'] == true || result['serverUnavailable'] == true;

    if (!cloudDown) {
      _isOnline = true;
      if (result['success'] == true) {
        // Chưa ghi phiên ở đây: loginUser ngay sau đó mới quyết định có vào app không.
        final user = result['user'];
        await _cacheCredentials(user, await _hashSecretAsync(password));

        // Phải xong trước khi đăng nhập tải dữ liệu, nếu không sẽ tải về nhóm rỗng.
        await ApiService.instance.post(ApiConfig.groupsInit, {});
        return null;
      } else {
        return result['error']?.toString();
      }
    }

    _isOnline = false;
    // Fallback: Đăng ký local tức thì trên SQLite (khi mất mạng hoặc Server Render/DB bảo trì 5xx)
    final db = await DatabaseHelper.instance.database;

    final usernameCheck = await db.query('users', where: 'username = ?', whereArgs: [username]);
    if (usernameCheck.isNotEmpty) {
      return "Tên đăng nhập đã tồn tại trên thiết bị";
    }

    final emailCheck = await db.query('users', where: 'email = ?', whereArgs: [email]);
    if (emailCheck.isNotEmpty) {
      return "Email đã được sử dụng trên thiết bị";
    }

    final randomDigits = 10000 + DateTime.now().millisecondsSinceEpoch % 90000;
    final id = '17710$randomDigits';
    final hashed = await _hashSecretAsync(password);
    await db.insert('users', {
      'id': id,
      'username': username,
      'email': email,
      'password': hashed,
    });

    await saveInfoUser("displayName_$username", displayName);
    await saveInfoUser("unsynced_account_$username", "1");

    return null;
  }

  /// Lưu mật khẩu (đã băm) của tài khoản cloud để đăng nhập được khi mất mạng,
  /// thay cho mọi bản lưu cũ cùng tên hoặc email.
  Future<void> _cacheCredentials(Map user, String hashedPassword) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      await txn.delete('users',
          where: 'id = ? OR username = ? OR email = ?',
          whereArgs: [user['id'].toString(), user['username'], user['email']]);
      await txn.insert('users', {
        'id': user['id'].toString(),
        'username': user['username'],
        'email': user['email'],
        'password': hashedPassword,
      });
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('unsynced_account_${user['username']}');
  }

  /// Tạo nhanh tài khoản cục bộ & đăng nhập ngay khi máy chủ Cloud đang bảo trì 5xx
  Future<String?> provisionLocalAccountAndLogin({
    required String username,
    required String password,
  }) async {
    final cleanUser = username.trim();
    final db = await DatabaseHelper.instance.database;
    final existing = await db.query(
      'users',
      where: 'username = ? OR email = ?',
      whereArgs: [cleanUser, cleanUser],
    );

    if (existing.isEmpty) {
      final randomDigits = 10000 + DateTime.now().millisecondsSinceEpoch % 90000;
      final id = '17710$randomDigits';
      final email = cleanUser.contains('@') ? cleanUser : '$cleanUser@local.mochi.ai';
      final hashed = await _hashSecretAsync(password);
      await db.insert('users', {
        'id': id,
        'username': cleanUser,
        'email': email,
        'password': hashed,
      });
      await saveInfoUser("displayName_$cleanUser", cleanUser);
      await saveInfoUser("unsynced_account_$cleanUser", "1");
      await _saveUserLocally(
        id: id,
        username: cleanUser,
        email: email,
        displayName: cleanUser,
      );
    } else {
      final row = existing.first;
      if (!await _verifySecretAsync(
          password, row['password']?.toString() ?? '')) {
        return 'Sai mật khẩu của tài khoản đã có trên máy này.';
      }
      if (await _deviceHeldByOther(
          row['id'].toString(), row['username'].toString())) {
        return _heldByOtherMessage;
      }
      await _saveUserLocally(
        id: row['id'].toString(),
        username: row['username'].toString(),
        email: row['email'].toString(),
        displayName: row['username'].toString(),
      );
    }

    await _openSession();
    return null;
  }

  /// Vào app không cần tài khoản (chỉ lưu trên máy).
  Future<void> enterAsGuest() => _openSession();

  /// Nạp lại mọi Provider theo dữ liệu của người vừa đăng nhập, rồi mới mở app.
  Future<void> _openSession() async {
    await SessionEvents.instance.notifyOpened();
    isLogin = true;
  }

  /// Huỷ một lần đăng nhập dở dang, không đụng tới dữ liệu trên máy.
  Future<void> _abandonLogin() => ApiService.instance.clearToken();

  /// SQLite đang là bản sao của một tài khoản cloud khác với người đăng nhập.
  Future<bool> _deviceHeldByOther(String id, String username) async {
    final owner = await LocalData.instance.owner();
    if (owner == null || owner == id || _currentUser?['username'] == username) {
      return false;
    }
    return (await LocalData.instance.summary(forUserId: id)).hasData;
  }

  static const String _heldByOtherMessage =
      'Máy đang giữ dữ liệu của tài khoản khác. Hãy đăng xuất tài khoản đó trước.';

  /// Đưa dữ liệu cloud của [userId] vào SQLite, xử lý dữ liệu đang có trên máy.
  /// Trả về null nếu xong, ngược lại là lý do không thể vào app.
  Future<String?> _adoptCloudData(
      String userId, LocalDataPrompt? onLocalData) async {
    const downloadFailed =
        'Đăng nhập đúng nhưng chưa tải được dữ liệu từ máy chủ. '
        'Vui lòng kiểm tra mạng rồi thử lại.';

    // Cùng tài khoản đăng nhập lại (phiên hết hạn): máy đã có đủ dữ liệu, chỉ
    // tải mới khi mọi thay đổi trên máy đã lên cloud để không mất gì.
    if (await LocalData.instance.owner() == userId) {
      if (await SyncQueue.instance.flushNow() == 0) {
        await SyncService.instance.downloadAllData();
      }
      return null;
    }

    final summary = await LocalData.instance.summary(forUserId: userId);
    var choice = LocalDataChoice.discard;
    final nothingToLose = !summary.hasData ||
        (summary.ownedByOtherAccount && summary.unsynced == 0);
    if (!nothingToLose) {
      choice = onLocalData != null
          ? await onLocalData(summary)
          : summary.ownedByOtherAccount
              ? LocalDataChoice.cancel
              : LocalDataChoice.merge;
    }
    if (choice == LocalDataChoice.cancel) return loginCancelled;

    final snapshot =
        choice == LocalDataChoice.merge && !summary.ownedByOtherAccount
            ? await LocalData.instance.capture()
            : null;
    // Phải có đủ dữ liệu cloud mới được vào app: nếu vào với DB rỗng, app sẽ
    // tạo "Ví chính" 0đ rồi đồng bộ đè lên ví thật của người dùng.
    final download = await SyncService.instance.downloadAllData(
      afterImport: (txn) async {
        await txn.delete('pending_actions');
        if (snapshot != null) {
          await snapshot.mergeInto(txn);
        } else {
          await txn.delete('app_notifications');
        }
      },
    );
    if (download['success'] != true) return downloadFailed;
    await LocalData.instance.setOwner(userId);
    return null;
  }

  /// Đăng nhập: Gọi thẳng API, tự động fallback SQLite ngay cả khi mất mạng LẪN khi Server Cloud lỗi 5xx
  ///
  /// [onLocalData] hỏi người dùng khi máy đang có dữ liệu chưa thuộc tài khoản
  /// này; bỏ trống thì mặc định gộp để không mất dữ liệu.
  Future<String?> loginUser({
    required String username,
    required String password,
    LocalDataPrompt? onLocalData,
  }) async {
    SyncQueue.instance.paused = true;
    try {
      return await _loginUser(username, password, onLocalData);
    } finally {
      SyncQueue.instance.paused = false;
      unawaited(SyncQueue.instance.processQueue());
    }
  }

  Future<String?> _loginUser(
      String username, String password, LocalDataPrompt? onLocalData) async {
    final db = await DatabaseHelper.instance.database;
    final result = await ApiService.instance.login(
      username: username,
      password: password,
    );

    final bool cloudDown =
        result['networkError'] == true || result['serverUnavailable'] == true;

    if (!cloudDown) {
      _isOnline = true;
      if (result['success'] == true) {
        final user = result['user'];
        final blocked =
            await _adoptCloudData(user['id'].toString(), onLocalData);
        if (blocked != null) {
          await _abandonLogin();
          return blocked;
        }

        await _saveUserLocally(
          id: user['id'].toString(),
          username: user['username'].toString(),
          email: user['email'].toString(),
          displayName: (user['displayName'] ?? user['username']).toString(),
        );

        final hashed = await _hashSecretAsync(password);
        await _cacheCredentials(user, hashed);
        await _openSession();
        return null;
      }

      // Chỉ tài khoản tạo lúc Offline (máy chủ chưa biết) mới được vào dù máy chủ
      // từ chối. Tài khoản cloud bị từ chối là do sai/đổi mật khẩu hoặc bị khoá.
      final localMatches = await db.query(
        'users',
        where: 'username = ? OR email = ?',
        whereArgs: [username, username],
      );
      final offlineOnly = localMatches.isNotEmpty &&
          await getInfoUserAsync(
                  "unsynced_account_${localMatches.first['username']}") !=
              null;
      if (!offlineOnly && result['statusCode'] == 403) {
        // Đã bị khoá: xoá mật khẩu lưu tạm để không vào được cả khi mất mạng
        for (final row in localMatches) {
          await db.delete('users', where: 'id = ?', whereArgs: [row['id']]);
        }
      }
      if (offlineOnly) {
        final localUser = localMatches.first;
        final storedPass = localUser['password']?.toString() ?? '';
        if (await _verifySecretAsync(password, storedPass)) {
          final localUsername = localUser['username'].toString();
          if (await _deviceHeldByOther(
              localUser['id'].toString(), localUsername)) {
            return _heldByOtherMessage;
          }
          final localEmail = localUser['email'].toString();
          final displayName = await getInfoUserAsync("displayName_$localUsername") ?? localUsername;

          final regRes = await ApiService.instance.register(
            username: localUsername,
            email: localEmail,
            password: password,
            displayName: displayName,
          );
          if (regRes['success'] == true) {
            final serverUser = regRes['user'];
            await _saveUserLocally(
              id: serverUser['id'].toString(),
              username: serverUser['username'].toString(),
              email: serverUser['email'].toString(),
              displayName: (serverUser['displayName'] ?? displayName).toString(),
            );
            // Tài khoản cloud vừa tạo còn trống nên đưa toàn bộ dữ liệu máy lên.
            await LocalData.instance.setOwner(serverUser['id'].toString());
            final upload = await SyncService.instance.uploadAllData();
            if (upload['success'] == true) {
              await db.delete('pending_actions');
            }
            await _cacheCredentials(
                serverUser, await _hashSecretAsync(password));
          } else {
            // Dù server không cho đồng bộ ngay vẫn cho đăng nhập cục bộ mượt mà!
            await _saveUserLocally(
              id: localUser['id'].toString(),
              username: localUsername,
              email: localEmail,
              displayName: displayName,
            );
          }
          await _openSession();
          return null;
        }
      }

      return result['error']?.toString();
    }

    _isOnline = false;
    // Fallback: Đăng nhập local tức thì (khi mất mạng hoặc Server Cloud gặp lỗi DB 5xx)
    final candidates = await db.query(
      'users',
      where: 'username = ? OR email = ?',
      whereArgs: [username, username],
    );

    Map<String, Object?>? matchedUser;
    for (final row in candidates) {
      final storedHash = row['password']?.toString() ?? '';
      if (await _verifySecretAsync(password, storedHash)) {
        matchedUser = row;
        if (!storedHash.startsWith('v2\$')) {
          final upgraded = await _hashSecretAsync(password);
          await db.update(
            'users',
            {'password': upgraded},
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }
        break;
      }
    }

    if (matchedUser == null) {
      if (result['serverUnavailable'] == true) {
        return 'CLOUD_DB_DOWN';
      }
      return "Sai tên đăng nhập hoặc mật khẩu (hoặc chưa đăng ký trên thiết bị này khi Offline)";
    }

    if (await _deviceHeldByOther(
        matchedUser['id'].toString(), matchedUser['username'].toString())) {
      return _heldByOtherMessage;
    }

    final displayName =
        await getInfoUserAsync("displayName_${matchedUser['username']}") ?? matchedUser['username'];

    await _saveUserLocally(
      id: matchedUser['id'].toString(),
      username: matchedUser['username'].toString(),
      email: matchedUser['email'].toString(),
      displayName: displayName.toString(),
    );

    await _openSession();
    return null;
  }

  Future<void> _saveUserLocally({
    required String id,
    required String username,
    required String email,
    required String displayName,
  }) async {
    final userJson = jsonEncode({
      'id': id,
      'name': displayName,
      'email': email,
      'username': username,
    });

    await saveInfoUser('user', userJson);
    await saveInfoUser("displayName_$username", displayName);
    _currentUser = jsonDecode(userJson);
  }

  Future<String?> changePassword({
    required String username,
    required String oldPassword,
    required String newPassword,
  }) async {
    _isOnline = await ApiService.instance.isServerReachable();

    if (_isOnline) {
      final result = await ApiService.instance.changePassword(
        oldPassword: oldPassword,
        newPassword: newPassword,
      );

      if (result['success'] == true) {
        final db = await DatabaseHelper.instance.database;
        await db.update(
          'users',
          {'password': _hashSecretWithSalt(newPassword)},
          where: 'username = ?',
          whereArgs: [username],
        );
        return null;
      } else {
        return result['error'];
      }
    }

    // Fallback: Offline
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query('users', where: 'username = ?', whereArgs: [username]);
    if (rows.isEmpty || !_verifyHashedSecret(oldPassword, rows.first['password']?.toString() ?? '')) {
      return "Mật khẩu cũ không chính xác";
    }

    await db.update(
      'users',
      {'password': _hashSecretWithSalt(newPassword)},
      where: 'username = ?',
      whereArgs: [username],
    );

    return null;
  }

  Future<String?> updateProfile({
    required String oldUsername,
    required String newUsername,
    required String newName,
  }) async {
    _isOnline = await ApiService.instance.isServerReachable();

    if (_isOnline) {
      final result = await ApiService.instance.updateProfile(
        displayName: newName,
        username: newUsername,
      );

      if (result['success'] != true) {
        return result['error'];
      }
    }

    final db = await DatabaseHelper.instance.database;

    if (oldUsername != newUsername) {
      final usernameCheck = await db.query('users', where: 'username = ?', whereArgs: [newUsername]);
      if (usernameCheck.isNotEmpty && !_isOnline) {
        return "Tên đăng nhập đã tồn tại";
      }

      await db.update('users', {'username': newUsername}, where: 'username = ?', whereArgs: [oldUsername]);

      final prefs = await SharedPreferences.getInstance();

      final phone = prefs.getString("phone_$oldUsername");
      if (phone != null) {
        await prefs.setString("phone_$newUsername", phone);
        await prefs.remove("phone_$oldUsername");
      }

      final pin = prefs.getString("pin_$oldUsername");
      if (pin != null) {
        await prefs.setString("pin_$newUsername", pin);
        await prefs.remove("pin_$oldUsername");
      }

      await prefs.remove("displayName_$oldUsername");

      if (prefs.getString("unsynced_account_$oldUsername") != null) {
        await prefs.setString("unsynced_account_$newUsername", "1");
        await prefs.remove("unsynced_account_$oldUsername");
      }
    }

    await saveInfoUser("displayName_$newUsername", newName);

    if (_currentUser != null) {
      _currentUser!['name'] = newName;
      _currentUser!['username'] = newUsername;
      await saveInfoUser('user', jsonEncode(_currentUser));
      notifyListeners();
    }

    return null;
  }

  Future<void> savePhone(String username, String phone) async {
    await saveInfoUser("phone_$username", phone);
  }

  Future<String?> getPhone(String username) async {
    return await getInfoUserAsync("phone_$username");
  }

  // ========================
  // PIN SECURITY (Salted KDF + Brute-Force Lockout)
  // ========================
  String get activePinKey {
    final uname = _currentUser?['username']?.toString();
    return (uname != null && uname.isNotEmpty) ? uname : '__guest__';
  }

  Future<int> getPinLockRemainingSeconds(String username) async {
    final key = username.isEmpty ? activePinKey : username;
    final prefs = await SharedPreferences.getInstance();
    final lockUntilMs = prefs.getInt('pin_lock_until_$key') ?? 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (lockUntilMs > nowMs) {
      return ((lockUntilMs - nowMs) / 1000).ceil();
    }
    return 0;
  }

  Future<void> savePin(String username, String pinCode) async {
    final key = username.isEmpty ? activePinKey : username;
    final hashedPin = await _hashSecretAsync(pinCode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString("pin_$key", hashedPin);
    await prefs.remove("pin_failed_attempts_$key");
    await prefs.remove("pin_lock_until_$key");
  }

  Future<void> removePin(String username) async {
    final key = username.isEmpty ? activePinKey : username;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove("pin_$key");
    await prefs.remove("pin_failed_attempts_$key");
    await prefs.remove("pin_lock_until_$key");
  }

  Future<bool> verifyPin(String username, String pinCode) async {
    final key = username.isEmpty ? activePinKey : username;
    final remainingLock = await getPinLockRemainingSeconds(key);
    if (remainingLock > 0) {
      return false;
    }

    final prefs = await SharedPreferences.getInstance();
    final savedPinHash = prefs.getString("pin_$key");
    if (savedPinHash == null) {
      return true;
    }

    final ok = await _verifySecretAsync(pinCode, savedPinHash);
    if (ok) {
      await prefs.remove("pin_failed_attempts_$key");
      await prefs.remove("pin_lock_until_$key");
      if (!savedPinHash.startsWith('v2\$')) {
        await prefs.setString("pin_$key", await _hashSecretAsync(pinCode));
      }
      return true;
    } else {
      final attempts = (prefs.getInt("pin_failed_attempts_$key") ?? 0) + 1;
      if (attempts >= _maxPinAttempts) {
        final lockUntil = DateTime.now().millisecondsSinceEpoch + (_pinLockoutSeconds * 1000);
        await prefs.setInt("pin_lock_until_$key", lockUntil);
        await prefs.setInt("pin_failed_attempts_$key", 0);
      } else {
        await prefs.setInt("pin_failed_attempts_$key", attempts);
      }
      return false;
    }
  }

  Future<bool> hasPin([String? username]) async {
    final key = (username == null || username.isEmpty) ? activePinKey : username;
    final savedPinHash = await getInfoUserAsync("pin_$key");
    return savedPinHash != null && savedPinHash.isNotEmpty;
  }

  Map<String, dynamic>? getCurrentUser() {
    return _currentUser;
  }

  /// Đăng xuất và xoá dữ liệu trên máy.
  ///
  /// Nếu còn dữ liệu chưa có trên cloud thì KHÔNG xoá gì và trả về
  /// [LogoutResult.blocked]; chỉ [force] (người dùng đã xác nhận) mới bỏ qua.
  Future<LogoutResult> logoutUser({bool force = false}) async {
    if (!force) {
      if (await LocalData.instance.owner() != null) {
        final unsynced = await SyncQueue.instance.flushNow();
        if (unsynced > 0) return LogoutResult.blocked(unsynced: unsynced);
      } else if ((await LocalData.instance.summary()).hasData) {
        return const LogoutResult.blocked(localOnly: true);
      }
    }

    if (await ApiService.instance.hasToken() &&
        await ApiService.instance.isServerReachable()) {
      await ApiService.instance.revokeSession();
    }

    isLogin = false;
    _currentUser = null;
    await ApiService.instance.clearToken();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user');

    await DatabaseHelper.instance.clearUserData();
    await LocalData.instance.setOwner(null);
    SessionEvents.instance.notifyClosed();
    // Lịch nhắc của người trước không được hiện cho người đăng nhập sau.
    await NotificationHelper.instance.cancelAll();
    notifyListeners();
    return const LogoutResult.done();
  }

  /// Dữ liệu trên máy có bản trên đám mây không (quyết định cách "Xoá tất cả").
  Future<bool> hasCloudData() async => await LocalData.instance.owner() != null;

  /// Xoá toàn bộ dữ liệu trên máy và trên đám mây, vẫn giữ tài khoản.
  /// Trả về null nếu xong, ngược lại là lý do và KHÔNG có gì bị xoá.
  Future<String?> deleteAllData({String? password}) async {
    if (await hasCloudData()) {
      if (!await ApiService.instance.hasToken()) {
        return 'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại rồi thử lại.';
      }
      SyncQueue.instance.paused = true;
      try {
        final result = await ApiService.instance.wipeCloudData(password ?? '');
        if (result['success'] != true) {
          final data = result['data'];
          if (result['statusCode'] == 404) {
            return 'Máy chủ chưa hỗ trợ xoá dữ liệu. Vui lòng thử lại sau.';
          }
          return (data is Map ? data['error']?.toString() : null) ??
              result['error']?.toString() ??
              'Không xoá được dữ liệu trên máy chủ.';
        }
        await DatabaseHelper.instance.clearUserData();
        await SyncService.instance.downloadAllData();
      } finally {
        SyncQueue.instance.paused = false;
      }
    } else {
      await DatabaseHelper.instance.clearUserData();
    }
    await NotificationHelper.instance.cancelAll();
    await SyncQueue.instance.refreshStatus();
    SessionEvents.instance.notifyClosed();
    await SessionEvents.instance.notifyOpened();
    return null;
  }

  Future<void> checkOnlineStatus() async {
    _isOnline = await ApiService.instance.isServerReachable();
    notifyListeners();
  }
}
