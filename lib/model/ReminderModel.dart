import 'package:flutter/material.dart';
import '../utils/database_helper.dart';
import '../services/session_events.dart';
import '../services/ledger.dart';
import '../services/sync_queue.dart';
import 'TransactionModel.dart';
import 'WalletModel.dart';
import 'GroupModel.dart';

class Reminder {
  final String id;
  final String title;
  final double amount;
  final String type; // 'điện', 'nước', 'mạng', 'nhà', 'khác'
  final String dueDate; // ISO8601 string or similar
  final int remindBeforeDays;
  final String remindTime; // "HH:mm" format
  final int isPaid; // 0 or 1
  final String note;

  Reminder({
    required this.id,
    required this.title,
    required this.amount,
    required this.type,
    required this.dueDate,
    required this.remindBeforeDays,
    required this.remindTime,
    required this.isPaid,
    required this.note,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'amount': amount,
      'type': type,
      'dueDate': dueDate,
      'remindBeforeDays': remindBeforeDays,
      'remindTime': remindTime,
      'isPaid': isPaid,
      'note': note,
    };
  }

  factory Reminder.fromMap(Map<String, dynamic> map) {
    return Reminder(
      id: map['id'],
      title: map['title'],
      amount: map['amount'],
      type: map['type'],
      dueDate: map['dueDate'],
      remindBeforeDays: map['remindBeforeDays'],
      remindTime: map['remindTime'] ?? '08:00',
      isPaid: map['isPaid'],
      note: map['note'],
    );
  }
}

class ReminderProvider extends ChangeNotifier with SessionBound {
  List<Reminder> _reminders = [];

  List<Reminder> get reminders => _reminders;

  ReminderProvider() {
    bindSession();
    _loadReminders();
  }

  @override
  void clearSessionData() {
    _reminders = [];
    notifyListeners();
  }

  @override
  Future<void> loadSessionData() => _loadReminders();

  Future<void> reload() => _loadReminders();

  Future<void> _loadReminders() async {
    try {
      final db = await DatabaseHelper.instance.database;
      final List<Map<String, dynamic>> maps = await db.query('reminders', where: 'isDeleted = 0 OR isDeleted IS NULL');
      _reminders = List.generate(maps.length, (i) {
        return Reminder.fromMap(maps[i]);
      });
      notifyListeners();
    } catch (e) {
      print("Error loading reminders: $e");
    }
  }

  Future<void> addReminder(Reminder reminder) async {
    await SyncQueue.instance
        .commit([LocalWrite.create('reminders', reminder.toMap())]);
    _reminders.add(reminder);
    notifyListeners();
  }

  Future<void> updateReminder(Reminder reminder) async {
    await SyncQueue.instance
        .commit([LocalWrite.update('reminders', reminder.toMap())]);
    final index = _reminders.indexWhere((r) => r.id == reminder.id);
    if (index != -1) {
      _reminders[index] = reminder;
      notifyListeners();
    }
  }

  Future<void> deleteReminder(String id) async {
    await SyncQueue.instance.commit([LocalWrite.delete('reminders', id)]);
    _reminders.removeWhere((r) => r.id == id);
    notifyListeners();
  }


  /// Map reminder type to a matching expense group
  Future<int> _getGroupIdForType(String type, GroupModelProxy groupProxy) async {
    final nameMap = {
      'Điện': 'Tiền điện', // Actually, we should probably use Tien dien if it exists
      'Nước': 'Tiền nước',
      'Internet': 'Tiền internet',
      'Tiền nhà': 'Tiền nhà',
    };
    
    // The user specifically requested 'Thanh toán hóa đơn' for the generic fallback
    final targetName = nameMap[type] ?? 'Thanh toán hóa đơn';
    final groups = groupProxy.getAll();
    
    try {
      return groups.firstWhere((g) => g.name == targetName && g.type == 'expense').id;
    } catch (e) {
      // Create 'Thanh toán hóa đơn' or specific category if not found
      final newGroup = GroupModel(
        groupProxy.getId(),
        groups.length + 1,
        name: targetName,
        type: 'expense',
        icon: Icons.receipt_long.codePoint.toString(),
        color: "#E91E63", // Pinkish/Reddish for bills
      );
      await groupProxy.add(newGroup);
      return newGroup.id;
    }
  }

  final Set<String> _togglingIds = {};

  /// Các giao dịch app tự tạo khi thanh toán nhắc hẹn này (mỗi lần trả một id).
  static bool _isPaymentOf(String transactionId, String reminderId) =>
      transactionId == 'reminder_$reminderId' ||
      transactionId.startsWith('reminder_${reminderId}_');

  /// Đánh dấu đã trả (tạo giao dịch, trừ ví [walletId] hoặc ví đầu tiên) hay bỏ
  /// trả (xoá giao dịch, hoàn đúng số tiền vào đúng ví đã trừ).
  /// Trả về số tiền đã trừ/hoàn, hoặc null nếu không làm gì.
  Future<double?> togglePaidStatus(
    String id,
    bool isPaid, {
    required TransactionModelProxy transactionProxy,
    required WalletModelProxy walletProxy,
    required GroupModelProxy groupProxy,
    int? walletId,
  }) async {
    if (!_togglingIds.add(id)) return null; // Đang xử lý lần bấm trước
    try {
      return await _togglePaid(
          id, isPaid, transactionProxy, walletProxy, groupProxy, walletId);
    } finally {
      _togglingIds.remove(id);
    }
  }

  Future<double?> _togglePaid(
    String id,
    bool isPaid,
    TransactionModelProxy transactionProxy,
    WalletModelProxy walletProxy,
    GroupModelProxy groupProxy,
    int? walletId,
  ) async {
    final index = _reminders.indexWhere((r) => r.id == id);
    if (index == -1) return null;

    final reminder = _reminders[index];
    if ((reminder.isPaid == 1) == isPaid) return null;
    final wallets = walletProxy.getAll();
    final ledger = Ledger(transactionProxy, walletProxy);
    double moved = 0;

    final updatedReminder = Reminder(
      id: reminder.id,
      title: reminder.title,
      amount: reminder.amount,
      type: reminder.type,
      dueDate: reminder.dueDate,
      remindBeforeDays: reminder.remindBeforeDays,
      remindTime: reminder.remindTime,
      isPaid: isPaid ? 1 : 0,
      note: reminder.note,
    );
    final also = [LocalWrite.update('reminders', updatedReminder.toMap())];

    if (isPaid) {
      if (wallets.isEmpty) return null;
      final wallet = wallets.firstWhere((w) => w.id == walletId,
          orElse: () => wallets.first);
      final groupId = await _getGroupIdForType(reminder.type, groupProxy);
      await ledger.record(also: also, add: [TransactionModel(
        // Id mới cho mỗi lần trả: giao dịch cũ chỉ bị xoá mềm nên id cũ vẫn còn.
        'reminder_${reminder.id}_${DateTime.now().microsecondsSinceEpoch}',
        title: reminder.title,
        amount: reminder.amount,
        unit: wallet.currency ?? 'VND',
        type: 'expense',
        date: DateTime.now().toString(),
        note: 'Thanh toán hoá đơn: ${reminder.title}',
        addToReport: true,
        walletId: wallet.id,
        groupId: groupId,
      )]);
      moved = reminder.amount;
    } else {
      final payments = transactionProxy
          .getAll()
          .where((t) => _isPaymentOf(t.id, reminder.id))
          .toList();
      await ledger.record(also: also, remove: payments);
      moved = payments.fold(0, (sum, p) => sum + (p.amount ?? 0));
    }

    final at = _reminders.indexWhere((r) => r.id == id);
    if (at != -1) _reminders[at] = updatedReminder;
    notifyListeners();
    return moved;
  }
}
