import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/ledger.dart';

import 'support/test_env.dart';

void main() {
  late TestEnv env;
  late WalletModelProxy wallets;
  late TransactionModelProxy txs;
  late Ledger ledger;

  setUp(() async {
    env = await TestEnv.start();
    wallets = WalletModelProxy();
    await settle();
    txs = TransactionModelProxy();
    await settle();
    await wallets.add(WalletModel(2, name: 'Bank', balance: 1000));
    ledger = Ledger(txs, wallets);
  });
  tearDown(() => env.stop());

  Future<double> saved(int id) async => ((await (await env.db)
          .query('wallets', where: 'id = $id'))
      .single['balance'] as num)
      .toDouble();

  test('6.1: thêm, đổi ví + số tiền, xoá: số dư luôn khớp sổ', () async {
    await ledger.record(add: [expense('t', 100, walletId: 2)]);
    expect([wallets.getById(2).balance, await saved(2)], [900, 900]);

    await ledger.record(update: [expense('t', 250, walletId: 1)]);
    expect([wallets.getById(1).balance, await saved(1)], [-250, -250]);
    expect(wallets.getById(2).balance, 1000);
    expect(txs.getAll(), hasLength(1));

    final t = txs.getAll().single;
    await Future.wait([
      ledger.record(remove: [t]),
      ledger.record(remove: [t]), // bấm xoá hai lần
    ]);
    expect(wallets.getById(1).balance, 0);
    expect(txs.getAll(), isEmpty);
  });

  test('6.1: lỗi giữa chừng thì cả giao dịch lẫn số dư đều không đổi', () async {
    await ledger.record(add: [expense('t', 100, walletId: 2)]);
    final queued = await env.count('pending_actions');
    await expectLater(
        ledger.record(add: [
          expense('moi', 5, walletId: 2),
          expense('t', 7, walletId: 2), // trùng id
        ]),
        throwsA(anything));
    expect([wallets.getById(2).balance, await saved(2)], [900, 900]);
    expect(await env.count('transactions_table'), 1);
    expect(await env.count('pending_actions'), queued);
    await ledger.record(add: [expense('sau', 1, walletId: 2)]);
    expect(await saved(2), 899, reason: 'lỗi trước không làm kẹt thao tác sau');
  });

  test('6.1: tính trên số dư đang lưu; ví đã mất không trừ nhầm ví khác',
      () async {
    await (await env.db).update('wallets', {'balance': 5000}, where: 'id = 2');
    await ledger.record(add: [expense('a', 100, walletId: 2)]);
    expect(wallets.getById(2).balance, 4900);
    await ledger.record(add: [expense('b', 100, walletId: 77)]);
    expect(wallets.getById(1).balance, 0);
  });

  test('6.1: chuyển tiền; hàng đợi mang đủ thông tin ví và số dư gốc',
      () async {
    await (await env.db).delete('pending_actions');
    await ledger.transfer(2, 1, 300);
    expect([await saved(2), await saved(1)], [700, 300]);
    final row = (await (await env.db)
            .query('pending_actions', where: "recordId = '2'"))
        .single;
    final payload = jsonDecode(row['payload'] as String) as Map;
    expect(payload, containsPair('name', 'Bank'));
    expect(payload, containsPair('balanceBase', 1000.0));
    expect(payload, containsPair('balance', 700.0));
  });
}
