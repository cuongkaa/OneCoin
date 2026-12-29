

import '../model/TransactionModel.dart';

class TabTransaction{

  late String name;
  late DateTime from;
  late DateTime to;
  bool isFuture = false;
  bool isAll = false;
  List<TransactionModel>  transactions = [];

  TabTransaction(this.name, this.from, this.to);

  /// Xếp mỗi giao dịch vào tab đầu tiên chứa ngày của nó. So sánh bằng số nguyên:
  /// cộng trừ DateTime theo múi giờ cho từng cặp tốn cả giây khi có vài nghìn mục.
  static void distribute(
      List<TabTransaction> tabs, Iterable<TransactionModel> transactions) {
    final from = [
      for (final t in tabs) t.isAll ? null : t.from.millisecondsSinceEpoch - 1000
    ];
    final to = [
      for (final t in tabs)
        t.isAll || t.isFuture ? null : t.to.millisecondsSinceEpoch
    ];
    for (final tran in transactions) {
      if (tran.parsedDate == null) continue;
      final ms = tran.dateEpochMs;
      for (var i = 0; i < tabs.length; i++) {
        final start = from[i], end = to[i];
        if ((start == null || ms > start) && (end == null || ms < end)) {
          tabs[i].transactions.add(tran);
          break;
        }
      }
    }
  }
}
