import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/BudgetModel.dart';
import 'package:onemorecoin/model/GroupModel.dart';
import 'package:onemorecoin/model/ReminderModel.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';

import 'support/test_env.dart';

void main() {
  late TestEnv env;
  late WalletModelProxy wallets;
  late GroupModelProxy groups;
  late TransactionModelProxy txs;

  setUp(() async {
    env = await TestEnv.start();
    wallets = WalletModelProxy();
    groups = GroupModelProxy();
    await settle();
    txs = TransactionModelProxy();
    await settle();
  });
  tearDown(() => env.stop());

  test('2.1: xoá ví/nhóm/ngân sách rồi tạo mới không trùng id', () async {
    final w = WalletModel(wallets.getId(), name: 'Tạm', balance: 1);
    await wallets.add(w);
    await wallets.delete(w);
    await wallets.add(WalletModel(wallets.getId(), name: 'Mới', balance: 2));
    expect(wallets.getAll().map((e) => e.name), ['Ví chính', 'Mới']);

    final g = GroupModel(groups.getId(), 1, name: 'Tạm', type: 'expense');
    await groups.add(g);
    await groups.delete(g);
    await groups
        .add(GroupModel(groups.getId(), 1, name: 'Mới', type: 'expense'));
    expect(groups.getAll().where((e) => e.name == 'Mới'), hasLength(1));

    final budgets = BudgetModelProxy();
    await settle();
    BudgetModel budget(double v) => BudgetModel(budgets.getId(),
        budget: v, walletId: 0, groupId: 0, unit: 'VND', type: 'expense');
    await budgets.add(budget(1));
    await budgets.deleteById(budgets.getAll().single.id);
    await budgets.add(budget(2));
    expect(budgets.getAll().single.budget, 2);
  });

  group('2.2: nhắc hẹn', () {
    late ReminderProvider reminders;
    setUp(() async {
      reminders = ReminderProvider();
      await settle();
      await reminders.addReminder(Reminder(
          id: 'r1', title: 'Điện', amount: 100, type: 'Điện',
          dueDate: '2026-12-30', remindBeforeDays: 1, isPaid: 0, note: '', remindTime: '08:00'));
    });

    Future<void> toggle(bool paid, {int? walletId}) =>
        reminders.togglePaidStatus('r1', paid,
            transactionProxy: txs,
            walletProxy: wallets,
            groupProxy: groups,
            walletId: walletId);

    test('trả → bỏ trả → trả lại', () async {
      await toggle(true);
      expect(wallets.getById(1).balance, -100);
      await toggle(false);
      expect(wallets.getById(1).balance, 0);
      expect(txs.getAll(), isEmpty);
      await toggle(true);
      expect(wallets.getById(1).balance, -100);
      expect(txs.getAll(), hasLength(1));
    });

    test('hoàn đúng ví đã trả và đúng số tiền', () async {
      final bank = WalletModel(wallets.getId(), name: 'Bank', balance: 500);
      await wallets.add(bank);
      await toggle(true, walletId: bank.id);
      expect(bank.balance, 400);
      expect(wallets.getById(1).balance, 0);
      final r = reminders.reminders.single;
      await reminders.updateReminder(Reminder(
          id: r.id, title: r.title, amount: 250, type: r.type,
          dueDate: r.dueDate, remindBeforeDays: 1, isPaid: 1, note: '', remindTime: '08:00'));
      await toggle(false);
      expect(wallets.getById(bank.id).balance, 500);
      expect(wallets.getById(1).balance, 0);
    });

    test('bấm hai lần liên tiếp chỉ trừ tiền một lần', () async {
      await Future.wait([toggle(true), toggle(true)]);
      expect(wallets.getById(1).balance, -100);
      expect(txs.getAll(), hasLength(1));
    });
  });
}
