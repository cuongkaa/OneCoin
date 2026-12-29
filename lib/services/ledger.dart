import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/sync_queue.dart';
import 'package:onemorecoin/utils/Utils.dart';
import 'package:onemorecoin/utils/notification_helper.dart';

/// Nơi duy nhất ghi giao dịch kèm số dư ví.
///
/// Giao dịch, số dư và các bản ghi liên quan nằm trong một transaction SQLite:
/// app bị tắt giữa chừng cũng không để số dư lệch với sổ giao dịch.
class Ledger {
  const Ledger(this.transactions, this.wallets);

  final TransactionModelProxy transactions;
  final WalletModelProxy wallets;

  /// Phần giao dịch này làm thay đổi số dư ví của nó.
  static double effectOf(TransactionModel t) =>
      t.type == 'expense' ? -(t.amount ?? 0) : (t.amount ?? 0);

  /// Thêm, sửa ([update] khớp theo id) và xoá giao dịch; số dư các ví tự khớp.
  /// [also] là các bản ghi khác phải lưu cùng lúc (khoản vay, nhắc hẹn...).
  Future<void> record({
    List<TransactionModel> add = const [],
    List<TransactionModel> update = const [],
    List<TransactionModel> remove = const [],
    List<LocalWrite> also = const [],
  }) =>
      _serial(() => _record(add, update, remove, also));

  Future<void> _record(
    List<TransactionModel> add,
    List<TransactionModel> update,
    List<TransactionModel> remove,
    List<LocalWrite> also,
  ) async {
    final deltas = <int, double>{};
    void apply(TransactionModel t, int sign) => deltas.update(
        t.walletId, (v) => v + sign * effectOf(t),
        ifAbsent: () => sign * effectOf(t));

    // Hoàn lại theo bản đang lưu, không theo đối tượng màn hình đưa vào
    final stored = {
      for (final t in transactions.getAll())
        if (update.any((u) => u.id == t.id) || remove.any((r) => r.id == t.id))
          t.id: t,
    };
    final removed = remove.where((t) => stored.containsKey(t.id)).toList();
    for (final t in stored.values) {
      apply(t, -1);
    }
    for (final t in [...add, ...update]) {
      apply(t, 1);
    }

    await SyncQueue.instance.commit([
      for (final t in add) LocalWrite.create('transactions_table', t.toMap()),
      for (final t in update) LocalWrite.update('transactions_table', t.toMap()),
      for (final t in removed) LocalWrite.delete('transactions_table', t.id),
      ..._balances(deltas),
      ...also,
    ]);
    await wallets.reloadBalances(deltas.keys);
    await transactions.applyCommitted(
      saved: [...add, ...update],
      removedIds: {for (final t in removed) t.id},
    );
    await _syncReminders(stored.values, [...add, ...update]);
  }

  /// Đặt lại hoặc huỷ thông báo nhắc của các giao dịch vừa ghi.
  static Future<void> _syncReminders(
      Iterable<TransactionModel> before, List<TransactionModel> after) async {
    for (final t in before.where((t) => t.notifyDate != null)) {
      await NotificationHelper.instance.cancelNotification(t.id.hashCode);
    }
    for (final t in after) {
      final at = DateTime.tryParse(t.notifyDate ?? '');
      if (at == null || !at.isAfter(DateTime.now())) continue;
      await NotificationHelper.instance.scheduleReminderNotification(
        id: t.id.hashCode,
        title: 'Nhắc giao dịch: ${t.title ?? ''}',
        body: [
          Utils.currencyFormat(t.amount ?? 0),
          if ((t.note ?? '').isNotEmpty) t.note!,
        ].join(' · '),
        scheduledDate: at,
      );
    }
  }

  /// Chuyển tiền giữa hai ví.
  Future<void> transfer(int fromId, int toId, double amount) =>
      _serial(() async {
        final deltas = {fromId: -amount, toId: amount};
        await SyncQueue.instance.commit(_balances(deltas));
        await wallets.reloadBalances(deltas.keys);
      });

  /// Từng thao tác một: bấm xoá hai lần không được hoàn tiền hai lần.
  static Future<void> _tail = Future.value();
  static Future<void> _serial(Future<void> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.catchError((_) {});
    return result;
  }

  static List<LocalWrite> _balances(Map<int, double> deltas) => [
        for (final e in deltas.entries)
          if (e.value != 0) LocalWrite.adjustBalance(e.key, e.value),
      ];
}
