import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/GroupModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/GeminiService.dart';
import 'package:onemorecoin/utils/Utils.dart';
import 'package:onemorecoin/utils/money_parser.dart';

import 'support/test_env.dart';

void main() {
  test('đọc số tiền ở ô nhập', () {
    const cases = <String, double?>{
      '50.000': 50000, '50,000': 50000, '1.500.000': 1500000,
      '1,500,000': 1500000, '1.500.000,50': 1500000.5, '1,234.50': 1234.5,
      '12.5': 12.5, '12,5': 12.5, '0.500': 0.5, '35650': 35650,
      '35000.00': 35000, '-50.000': -50000, '50.000 đ': 50000,
      '1,234.': 1234, '': null, 'abc': null, '.': null,
    };
    cases.forEach((k, v) => expect(parseMoney(k), v, reason: '"$k"'));
    expect(Utils.unCurrencyFormat('1.500.000'), 1500000);
  });

  String type(MoneyInputFormatter f, String keys, [String start = '']) {
    var value = TextEditingValue(text: start);
    for (final key in keys.split('')) {
      value = f.formatEditUpdate(
          value, TextEditingValue(text: value.text + key));
    }
    return value.text;
  }

  test('gõ từng phím', () {
    final vnd = MoneyInputFormatter(emptyText: '0');
    expect(type(vnd, '50.000', '0'), '50,000');
    expect(type(vnd, '1.500.000', '0'), '1,500,000');
    expect(type(vnd, '1234567', '0'), '1,234,567');
    final usd = MoneyInputFormatter(decimals: () => true);
    expect(type(usd, '1234.056'), '1,234.05');
    expect(type(usd, '0.5'), '0.5');
  });

  test('dán và xoá', () {
    final f = MoneyInputFormatter();
    TextEditingValue v(String s) => TextEditingValue(text: s);
    expect(f.formatEditUpdate(v(''), v('1.500.000 đ')).text, '1,500,000');
    expect(f.formatEditUpdate(v('1,234'), v('1,23')).text, '123');
    expect(f.formatEditUpdate(v('1'), v('')).text, '');
  });

  group('chat', () {
    late TestEnv env;
    late WalletModelProxy wallets;
    late GroupModelProxy groups;
    setUpAll(() async {
      env = await TestEnv.start();
      wallets = WalletModelProxy();
      groups = GroupModelProxy();
      await settle();
    });
    tearDownAll(() => env.stop());

    const cases = <String, double>{
      'cafe 35k': 35000, 'ăn sáng 30000': 30000, 'lương 15 triệu': 15000000,
      'mua áo 1,5tr': 1500000, 'mua áo 1.5tr': 1500000,
      'trà đá 5 nghìn': 5000, 'ăn phở 50.000đ': 50000, 'ăn phở 50.000': 50000,
      'mua laptop 15.000.000đ': 15000000,
      'đóng học phí 1.500.000 đồng': 1500000, 'mua xe 1tr5': 1500000,
      'mua xe 1tr250': 1250000, 'thuê nhà 2 triệu rưỡi': 2500000,
      'mua quà 1tr200k': 1200000, 'mua quà 1 triệu 2': 1200000,
      'mua 1tr 2 cái áo': 1000000, 'taxi 45,000': 45000, '2 ly cafe 70k': 70000,
      'mua 3 trái dừa 60k': 60000, 'mua nhà 1,2 tỷ': 1200000000,
      'ăn phở 50': 50000, 'ngày 29/12/2026 ăn 40k': 40000,
    };
    cases.forEach((text, amount) => test('"$text"', () async {
          final r = await GeminiService.parseTransactionText(
              text, groups.getAll(), wallets.getAll(), 'vi', 'VND');
          expect(r?.amount, amount);
          expect(r!.note, isNot(contains('000')));
        }));

    test('ghi chú không còn dính số tiền', () async {
      Future<String?> note(String s) async =>
          (await GeminiService.parseTransactionText(
                  s, groups.getAll(), wallets.getAll(), 'vi', 'VND'))
              ?.note;
      expect(await note('mua laptop 15.000.000đ'), 'Mua laptop');
      expect(await note('mua xe 1tr5'), 'Mua xe');
    });

    test('nhiều khoản và tạo ví', () async {
      final batch = await GeminiService.parseMultipleTransactions(
          'ăn phở 50.000đ, đổ xăng 1,5tr',
          groups.getAll(), wallets.getAll(), 'vi', 'VND');
      expect(batch.items.map((e) => e.amount), [50000, 1500000]);
      final w = await GeminiService.parseTransactionText(
          'tạo ví tiết kiệm số dư 1.500.000đ',
          groups.getAll(), wallets.getAll(), 'vi', 'VND');
      expect(w?.walletBalance, 1500000);
      expect(w?.walletName, 'tiết kiệm');
    });
  });
}
