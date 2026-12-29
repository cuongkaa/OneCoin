import 'package:flutter/foundation.dart';

/// Báo cho mọi nguồn dữ liệu trên RAM biết phiên người dùng vừa đổi.
///
/// Provider sống suốt vòng đời ứng dụng, nên nếu không xoá khi đăng xuất thì
/// tài khoản đăng nhập sau sẽ thấy (và đồng bộ đè) dữ liệu của người trước.
class SessionEvents {
  SessionEvents._();
  static final SessionEvents instance = SessionEvents._();

  final List<SessionBound> _members = [];

  /// Phiên kết thúc: xoá sạch dữ liệu trên RAM.
  void notifyClosed() {
    for (final member in List.of(_members)) {
      member.clearSessionData();
    }
  }

  /// SQLite đã chứa dữ liệu của người dùng mới: nạp lại từng nguồn theo thứ tự.
  Future<void> notifyOpened() async {
    for (final member in List.of(_members)) {
      try {
        await member.loadSessionData();
      } catch (e) {
        debugPrint('[Session] Không nạp được ${member.runtimeType}: $e');
      }
    }
  }

  @visibleForTesting
  void reset() => _members.clear();
}

mixin SessionBound on ChangeNotifier {
  /// Gọi một lần trong constructor.
  void bindSession() => SessionEvents.instance._members.add(this);

  void clearSessionData();
  Future<void> loadSessionData();

  @override
  void dispose() {
    SessionEvents.instance._members.remove(this);
    super.dispose();
  }
}
