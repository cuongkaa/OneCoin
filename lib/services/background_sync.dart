import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:onemorecoin/services/api_service.dart';
import 'package:onemorecoin/services/local_data.dart';
import 'package:onemorecoin/services/sync_queue.dart';
import 'package:onemorecoin/services/sync_service.dart';

/// Background Sync Manager
///
/// Handles:
/// - Sync khi app vào foreground (AppLifecycleState.resumed)
/// - Flush queue khi app vào background (AppLifecycleState.paused)
/// - Periodic sync every 5 minutes
/// - Manual sync trigger
class BackgroundSync with WidgetsBindingObserver {
  static final BackgroundSync instance = BackgroundSync._();
  BackgroundSync._();

  Timer? _periodicTimer;
  bool _initialized = false;
  DateTime? _lastSyncTime;

  /// Khởi tạo background sync
  void init() {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);

    // Periodic sync mỗi 5 phút
    _periodicTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => _syncOnce(),
    );

    // Sync ngay lần đầu
    _syncOnce();
  }

  /// Dọn dẹp
  void dispose() {
    _periodicTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _initialized = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        // App quay lại foreground → pull updates + process queue
        _syncOnce();
        break;
      case AppLifecycleState.paused:
        // App vào background → flush pending queue
        _syncOnce(pull: false);
        break;
      default:
        break;
    }
  }

  /// Đẩy thay đổi trên máy lên rồi kéo thay đổi của thiết bị khác về.
  Future<void> _syncOnce({bool pull = true}) async {
    try {
      if (SyncQueue.instance.paused || !await ApiService.instance.hasToken()) {
        return;
      }
      await SyncQueue.instance.processQueue();
      // Chưa rõ dữ liệu trên máy của ai thì không kéo về đè lên
      if (!pull || await LocalData.instance.owner() == null) return;
      if (!await ApiService.instance.isServerReachable()) return;
      if (await SyncService.instance.pullChanges()) {
        _lastSyncTime = DateTime.now();
      }
    } catch (e) {
      debugPrint('[BackgroundSync] Lỗi đồng bộ: $e');
    }
  }

  /// Đồng bộ khi người dùng bấm nút. Trả về null nếu xong, ngược lại là lý do.
  Future<String?> syncNow() async {
    if (!await ApiService.instance.hasToken() ||
        await LocalData.instance.owner() == null) {
      return 'Hãy đăng nhập tài khoản đám mây để đồng bộ.';
    }
    ApiService.instance.resetReachabilityCache();
    if (!await ApiService.instance.isServerReachable()) {
      return 'Không kết nối được máy chủ.';
    }
    await SyncQueue.instance.retryFailed();
    final status = SyncQueue.instance.status.value;
    if (status.pending > 0) {
      return 'Còn ${status.pending} thay đổi chưa gửi được, app sẽ tự thử lại.';
    }
    if (!await SyncService.instance.pullChanges()) {
      return 'Chưa tải được dữ liệu mới, vui lòng thử lại.';
    }
    _lastSyncTime = DateTime.now();
    return status.failed > 0
        ? 'Máy chủ từ chối ${status.failed} thay đổi.'
        : null;
  }

  /// Lấy thời gian sync cuối cùng
  DateTime? get lastSyncTime => _lastSyncTime;

  /// Kiểm tra có đang online không
  Future<bool> get isOnline => ApiService.instance.isServerReachable();
}
