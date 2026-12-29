import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/BudgetModel.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/ledger.dart';
import 'package:onemorecoin/utils/database_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/test_env.dart';

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.start());
  tearDown(() => env.stop());

  group('6.3: ngân sách lặp lại', () {
    late BudgetModelProxy budgets;
    setUp(() async {
      budgets = BudgetModelProxy();
      await settle();
    });

    Future<void> add(String type, String from, String to) => budgets.add(
        BudgetModel(7,
            budget: 500,
            walletId: 0,
            groupId: 3,
            isRepeat: true,
            budgetType: type,
            fromDate: from,
            toDate: to));

    test('hết kỳ thì mở kỳ hiện tại đúng một lần, bản cũ thành lịch sử',
        () async {
      await add('month', '2026-09-01 00:00:00.000', '2026-09-30 23:59:59.000');
      await budgets.rollOver(DateTime(2026, 9, 30, 22));
      await budgets.fetchAll();
      expect(budgets.getAll(), hasLength(1), reason: 'còn trong kỳ');

      await budgets.rollOver(DateTime(2026, 12, 29));
      await budgets.rollOver(DateTime(2026, 12, 29));
      await budgets.fetchAll();
      final [current, old] = budgets.getAll();
      expect(current.fromDate, startsWith('2026-12-01'));
      expect(current.toDate, startsWith('2026-12-31'));
      expect([current.budget, current.groupId, current.isRepeat],
          [500, 3, true]);
      expect([old.id, old.isRepeat], [7, false]);
    });

    test('hai máy cùng mở kỳ mới ra cùng id', () async {
      await add('week', '2026-12-14 00:00:00.000', '2026-12-20 23:59:59.000');
      await budgets.rollOver(DateTime(2026, 12, 29));
      await budgets.fetchAll();
      final id = budgets.getAll().first.id;
      final db = await env.db;
      await db.delete('budgets', where: 'id = ?', whereArgs: [id]);
      await db.update('budgets', {'isRepeat': 1});
      await budgets.rollOver(DateTime(2026, 12, 28));
      await budgets.fetchAll();
      expect(budgets.getAll().first.id, id);
      expect(id, lessThan(1 << 31));
    });

    test('đã xoá ngân sách của kỳ mới thì không tự tạo lại', () async {
      await add('month', '2026-09-01 00:00:00.000', '2026-09-30 23:59:59.000');
      await budgets.rollOver(DateTime(2026, 12, 29));
      await budgets.fetchAll();
      await budgets.deleteById(budgets.getAll().first.id);
      await budgets.rollOver(DateTime(2026, 12, 29));
      await budgets.fetchAll();
      expect(budgets.getAll().single.id, 7);
    });
  });

  test('6.3: "không tính vào báo cáo" được lưu và đọc lại đúng', () async {
    final wallets = WalletModelProxy();
    await settle();
    final txs = TransactionModelProxy();
    await settle();
    await Ledger(txs, wallets)
        .record(add: [expense('t', 100)..excludeFromReport = true]);
    await txs.fetchAll();
    expect(txs.getAll().single.excludeFromReport, isTrue);
    expect(wallets.getById(1).balance, -100, reason: 'số dư ví vẫn đổi');
  });

  test('6.3: nâng cấp CSDL từ bản 12 giữ dữ liệu và không loại giao dịch cũ',
      () async {
    final path = '${await databaseFactory.getDatabasesPath()}/'
        '${(await env.db).path.split(RegExp(r'[\\/]')).last}';
    await (await env.db).insert(
        'transactions_table', expense('cu', 5).toMap()..['addToReport'] = 0);
    await (await env.db)
        .execute('ALTER TABLE transactions_table DROP COLUMN excludeFromReport');
    await (await env.db).execute('PRAGMA user_version = 12');
    await DatabaseHelper.instance.close();
    expect(File(path).existsSync(), isTrue);

    final row = (await (await env.db).query('transactions_table')).single;
    expect(row['id'], 'cu');
    expect(TransactionModel.fromMap(row).excludeFromReport, isFalse);
  });
}
