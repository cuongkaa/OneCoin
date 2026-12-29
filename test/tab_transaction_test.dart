import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/Objects/ShowType.dart';
import 'package:onemorecoin/Objects/TabTransaction.dart';
import 'package:onemorecoin/utils/MyDateUtils.dart';
import 'package:onemorecoin/utils/Utils.dart';

import 'support/test_env.dart';

void main() {
  test('6.4: xếp tab nhanh cho kết quả y như cách so sánh DateTime cũ', () {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day);
    final txs = [
      for (var i = -40; i < 400; i++)
        expense('h$i', 1, date: now.subtract(Duration(hours: i * 37))),
      // ngay sát ranh giới các ngày
      for (var d = 0; d < 21; d++)
        for (final s in [-2, -1, 0, 1])
          expense('b$d$s', 1,
              date: DateTime(midnight.year, midnight.month, midnight.day - d)
                  .add(Duration(seconds: s))),
      expense('hỏng', 1)..date = 'không phải ngày',
    ];
    for (final type in ShowType.values) {
      final old = Utils.getListTabShowTypeTransaction(type, 20);
      for (final t in txs.where((t) => t.parsedDate != null)) {
        for (final tab in old) {
          if (tab.isAll ||
              (tab.isFuture
                  ? MyDateUtils.isAfter(t.parsedDate!, tab.from)
                  : MyDateUtils.isBetween(t.parsedDate!, tab.from, tab.to))) {
            tab.transactions.add(t);
            break;
          }
        }
      }
      final fast = Utils.getListTabShowTypeTransaction(type, 20);
      TabTransaction.distribute(fast, txs);
      expect([for (final t in fast) t.transactions.map((e) => e.id).toList()],
          [for (final t in old) t.transactions.map((e) => e.id).toList()],
          reason: '$type');
    }
  });
}
