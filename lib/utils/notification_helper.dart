import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationHelper {
  static final NotificationHelper instance = NotificationHelper._init();
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  NotificationHelper._init();

  /// Đảm bảo ID thông báo luôn nằm trong miền số nguyên 32-bit dương hợp lệ của Android/iOS
  static int safeId(int rawId) => rawId & 0x7FFFFFFF;

  Future<void> init() async {
    if (kIsWeb) return;
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
      macOS: initializationSettingsDarwin,
    );

    await flutterLocalNotificationsPlugin.initialize(
      settings: initializationSettings,
    );

    final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation != null) {
      await androidImplementation.requestNotificationsPermission();
      await androidImplementation.requestExactAlarmsPermission();
    }
  }

  Future<void> scheduleReminderNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    await _guard(() => flutterLocalNotificationsPlugin.zonedSchedule(
      id: safeId(id),
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(scheduledDate, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'payment_reminders_channel_v2',
          'Nhắc nhở thanh toán',
          channelDescription: 'Thông báo nhắc nhở đóng tiền điện, nước, internet',
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    ));
  }

  Future<void> cancelAll() async {
    await _guard(flutterLocalNotificationsPlugin.cancelAll);
  }

  Future<void> cancelNotification(int id) =>
      _guard(() => flutterLocalNotificationsPlugin.cancel(id: safeId(id)));

  /// Thông báo chỉ là phần phụ: thiếu quyền hay plugin lỗi không được chặn việc
  /// lưu dữ liệu.
  Future<void> _guard(Future<void> Function() action) async {
    if (kIsWeb) return;
    try {
      await action();
    } catch (e) {
      debugPrint('Thông báo không thực hiện được: $e');
    }
  }

  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    await _guard(() => flutterLocalNotificationsPlugin.show(
      id: safeId(id),
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'instant_transactions_channel',
          'Thông báo giao dịch',
          channelDescription: 'Thông báo khi có biến động số dư',
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(),
      ),
    ));
  }
}
