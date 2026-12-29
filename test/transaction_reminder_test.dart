import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/ledger.dart';
import 'package:onemorecoin/utils/notification_helper.dart';

import 'support/test_env.dart';

void main() {
  test('6.3: đặt nhắc thì hẹn giờ; bỏ nhắc hoặc xoá giao dịch thì huỷ',
      () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    final calls = <String>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (call) async {
      calls.add(call.method);
      return call.method == 'initialize' ? true : null;
    });
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    await NotificationHelper.instance.init();

    final env = await TestEnv.start();
    addTearDown(env.stop);
    final wallets = WalletModelProxy();
    await settle();
    final txs = TransactionModelProxy();
    await settle();
    final ledger = Ledger(txs, wallets);
    calls.clear();
    TransactionModel remind(int days) => expense('t', 1)
      ..notifyDate = DateTime.now().add(Duration(days: days)).toString();

    await ledger.record(add: [remind(1)]);
    expect(calls, ['zonedSchedule']);
    calls.clear();
    await ledger.record(update: [remind(2)]);
    expect(calls, ['cancel', 'zonedSchedule']);
    calls.clear();
    await ledger.record(update: [expense('t', 1)]);
    expect(calls, ['cancel']);
    calls.clear();
    await ledger.record(update: [remind(-1)]);
    expect(calls, isEmpty, reason: 'giờ đã qua');
    await ledger.record(remove: [expense('t', 1)]);
    expect(calls, ['cancel']);
  });
}
