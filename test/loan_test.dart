import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/LoanModel.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/ledger.dart';
import 'package:onemorecoin/utils/currency_provider.dart';
import 'package:onemorecoin/utils/money_input.dart';

import 'support/test_env.dart';

void main() {
  group('6.2: vay nợ khớp ví', () {
    late TestEnv env;
    late WalletModelProxy wallets;
    late TransactionModelProxy txs;
    late LoanProvider loans;
    late Ledger ledger;

    setUp(() async {
      env = await TestEnv.start();
      wallets = WalletModelProxy();
      await settle();
      txs = TransactionModelProxy();
      loans = LoanProvider();
      await settle();
      await wallets.add(WalletModel(2, name: 'Bank', balance: 1000));
      ledger = Ledger(txs, wallets);
    });
    tearDown(() => env.stop());

    LoanModel loan(double amount, {int wallet = 2}) => LoanModel('L',
        personName: 'An',
        amount: amount,
        type: 'lend',
        date: '2026-12-01 00:00:00.000',
        walletId: wallet);
    TransactionModel tx(String id, double amount, String type, String date) =>
        TransactionModel(id,
            amount: amount, type: type, date: date, walletId: 2, groupId: 1);
    Future<void> open({String? id}) => loans.open(
        loan(400),
        tx(id ?? LoanProvider.loanTransactionId('L'), 400, 'expense',
            '2026-12-01 00:00:00.000'),
        ledger);
    LoanPayment payment(String id, double amount) => LoanPayment(
        id: id,
        loanId: 'L',
        amount: amount,
        date: '2026-12-05 00:00:00.000',
        walletId: 2);
    Future<LoanPayment> pay(String id, double amount, {String? txId}) async {
      final p = payment(id, amount);
      await loans.pay(
          p,
          tx(txId ?? LoanProvider.paymentTransactionId(id), amount, 'income',
              p.date),
          ledger);
      return p;
    }

    double balance(int id) => wallets.getById(id).balance!;

    test('sửa số tiền và ví: giao dịch gốc và số dư đổi theo', () async {
      await open();
      expect(balance(2), 600);
      await loans.edit(loan(300, wallet: 1), ledger);
      expect([balance(2), balance(1)], [1000, -300]);
      expect(txs.getAll().single.amount, 300);
      expect(loans.getById('L')!.walletId, 1);
    });

    test('trả hai lần rồi xoá một lần trả: trạng thái và số dư đúng', () async {
      await open();
      await pay('p1', 100);
      final p2 = await pay('p2', 300);
      expect(balance(2), 1000);
      expect(loans.getById('L')!.status, 'paid');

      await loans.undoPayment(p2, ledger);
      expect(balance(2), 700);
      expect(loans.getById('L')!.status, 'partial');
      expect(loans.getById('L')!.paidAmount, 100);
      expect(txs.getAll(), hasLength(2));
    });

    test('xoá khoản vay: hoàn số dư hoặc giữ nguyên giao dịch', () async {
      await open();
      await pay('p1', 100);
      await loans.remove('L', ledger, withTransactions: true);
      expect(balance(2), 1000);
      expect(txs.getAll(), isEmpty);
      expect(await env.count('loan_payments', 'isDeleted = 0'), 0);
    });

    test('xoá khoản vay nhưng giữ giao dịch', () async {
      await open();
      await loans.remove('L', ledger, withTransactions: false);
      expect(balance(2), 600);
      expect(txs.getAll(), hasLength(1));
      expect(loans.loans, isEmpty);
    });

    test('khoản vay tạo bằng bản cũ (id ngẫu nhiên) vẫn hoàn đủ', () async {
      await open(id: 'uuid-1');
      await pay('p1', 100, txId: 'uuid-2');
      await pay('p2', 100, txId: 'uuid-3'); // cùng ngày, cùng số tiền
      expect(balance(2), 800);
      await loans.remove('L', ledger, withTransactions: true);
      expect(balance(2), 1000);
      expect(txs.getAll(), isEmpty);
    });
  });

  group('6.2: ô nhập tiền', () {
    tearDown(() => CurrencyProvider.currentCurrency = 'VND');

    test('VND', () {
      expect(amountToInput(1500000), '1,500,000');
      expect(amountFromInput('1,500,000'), 1500000);
    });

    test('USD: nhập là USD, lưu là VND; không sửa thì không lệch', () {
      CurrencyProvider.currentCurrency = 'USD';
      expect(amountFromInput('10.50'), 10.5 * 26294);
      final shown = amountToInput(100000);
      expect(shown, '3.80');
      expect(amountFromInput(shown, original: 100000), 100000);
      expect(amountFromInput('4.80', original: 100000), closeTo(126211.2, .01));
      expect(amountFromInput('100,000', currency: 'VND'), 100000);
    });
  });
}
