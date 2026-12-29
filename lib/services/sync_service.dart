import 'package:onemorecoin/services/api_service.dart';
import 'package:onemorecoin/services/session_events.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:onemorecoin/utils/database_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

/// Service đồng bộ dữ liệu giữa SQLite local và PostgreSQL Server qua API
class SyncService {
  static final SyncService instance = SyncService._();
  SyncService._();

  static const _cursorKey = 'sync_cursor';

  /// Lần kéo tới sẽ tải lại toàn bộ thay vì chỉ phần thay đổi.
  Future<void> forgetCursor() async =>
      (await SharedPreferences.getInstance()).remove(_cursorKey);

  bool _pulling = false;

  /// Kéo thay đổi từ máy chủ (do thiết bị khác tạo) rồi nạp lại giao diện.
  /// Bỏ qua nếu trên máy còn thay đổi chưa đẩy lên, để không ghi đè chúng.
  Future<bool> pullChanges() async {
    if (_pulling) return false;
    _pulling = true;
    try {
      final cursor =
          (await SharedPreferences.getInstance()).getString(_cursorKey);
      final result = await ApiService.instance.syncDownload(since: cursor);
      if (result['success'] != true || result['data'] is! Map) return false;
      final data = Map<String, dynamic>.from(result['data'] as Map);

      final db = await DatabaseHelper.instance.database;
      var applied = false;
      await db.transaction((txn) async {
        // Kiểm tra trong transaction: người dùng có thể vừa sửa lúc đang tải
        final queue = await txn
            .query('pending_actions', columns: ['status', 'tableName', 'recordId']);
        if (queue.any((q) => q['status'] != 'failed')) return;
        await _import(txn, data,
            replaceAll: cursor == null && queue.isEmpty,
            keep: {for (final q in queue) '${q['tableName']}/${q['recordId']}'});
        applied = true;
      });
      if (!applied) return false;
      await _saveCursor(data);
      final changed = cursor == null ||
          data.values.any((rows) => rows is List && rows.isNotEmpty);
      if (changed) await SessionEvents.instance.notifyOpened();
      return true;
    } catch (e) {
      debugPrint('[Sync] Không kéo được thay đổi: $e');
      return false;
    } finally {
      _pulling = false;
    }
  }

  Future<void> _saveCursor(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    final syncedAt = data['syncedAt']?.toString();
    if (syncedAt == null) {
      await prefs.remove(_cursorKey);
    } else {
      await prefs.setString(_cursorKey, syncedAt);
    }
  }

  static int _boolToInt(dynamic value, {int defaultValue = 0}) {
    if (value == null) return defaultValue;
    if (value is bool) return value ? 1 : 0;
    if (value is num) return value != 0 ? 1 : 0;
    if (value is String) return (value == 'true' || value == '1') ? 1 : 0;
    return defaultValue;
  }

  /// Upload toàn bộ dữ liệu từ SQLite local lên Server
  Future<Map<String, dynamic>> uploadAllData() async {
    try {
      final db = await DatabaseHelper.instance.database;

      final wallets = await db.query('wallets');
      final groups = await db.query('groups');
      final transactions = await db.query('transactions_table');
      final budgets = await db.query('budgets');
      final loans = await db.query('loans');
      final loanPayments = await db.query('loan_payments');
      final reminders = await db.query('reminders');

      final result = await ApiService.instance.syncUpload({
        'wallets': wallets,
        'groups': groups,
        'transactions': transactions,
        'budgets': budgets,
        'loans': loans,
        'loanPayments': loanPayments,
        'reminders': reminders,
      });

      return result;
    } catch (e) {
      return {'success': false, 'error': 'Lỗi đồng bộ: $e'};
    }
  }

  /// Download toàn bộ dữ liệu từ Server về SQLite local
  /// Bọc toàn bộ trong SQLite Transaction để đảm bảo tính nguyên tử (Atomic):
  /// Nếu có bất kỳ lỗi nào xảy ra, SQLite tự động rollback để không làm mất dữ liệu local.
  ///
  /// [afterImport] chạy trong cùng giao dịch, ngay sau khi nhập xong dữ liệu cloud.
  Future<Map<String, dynamic>> downloadAllData({
    Future<void> Function(Transaction txn)? afterImport,
  }) async {
    try {
      final result = await ApiService.instance.syncDownload();

      if (result['success'] != true || result['data'] is! Map) {
        return result;
      }

      final data = Map<String, dynamic>.from(result['data'] as Map);
      final db = await DatabaseHelper.instance.database;

      await db.transaction((txn) async {
        await _import(txn, data, replaceAll: true);
        await afterImport?.call(txn);
      });

      await _saveCursor(data);
      return {'success': true, 'message': 'Đồng bộ dữ liệu thành công'};
    } catch (e) {
      return {'success': false, 'error': 'Lỗi đồng bộ: $e'};
    }
  }

  /// Ghi dữ liệu máy chủ vào SQLite. [keep]: các bản ghi "bảng/id" không được đè.
  Future<void> _import(Transaction txn, Map<String, dynamic> data,
      {required bool replaceAll, Set<String> keep = const {}}) async {
    if (replaceAll) {
      await txn.delete('loan_payments');
      await txn.delete('loans');
      await txn.delete('transactions_table');
      await txn.delete('budgets');
      await txn.delete('reminders');
      await txn.delete('groups');
      await txn.delete('wallets');
    }

    // 1. Nhập wallets (GIỮ NGUYÊN id để khớp khóa ngoại walletId)
    if (data['wallets'] is List) {
      for (final item in data['wallets']) {
        if (keep.contains('wallets/${item['id']}')) continue;
        await txn.insert(
          'wallets',
          {
            if (item['id'] != null) 'id': item['id'],
            'name': item['name'],
            'icon': item['icon'],
            'currency': item['currency'] ?? 'VND',
            'balance': (item['balance'] as num?)?.toDouble() ?? 0.0,
            'isReport': _boolToInt(item['isReport'], defaultValue: 1),
            'index': item['index'] ?? 0,
            'isDeleted': _boolToInt(item['isDeleted']),
            'updatedAt': item['updatedAt']?.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }

    // 2. Nhập groups (GIỮ NGUYÊN id để khớp khóa ngoại groupId)
    if (data['groups'] is List) {
      for (final item in data['groups']) {
        if (keep.contains('groups/${item['id']}')) continue;
        await txn.insert(
          'groups',
          {
            if (item['id'] != null) 'id': item['id'],
            'name': item['name'],
            'type': item['type'],
            'icon': item['icon'],
            'color': item['color'],
            'parentId': item['parentId'],
            'index': item['index'] ?? 1,
            'isDeleted': _boolToInt(item['isDeleted']),
            'updatedAt': item['updatedAt']?.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }

    // 3. Nhập transactions (bảo toàn categorySource & isDeleted)
    if (data['transactions'] is List) {
      for (final item in data['transactions']) {
        if (keep.contains('transactions_table/${item['id']}')) continue;
        await txn.insert(
          'transactions_table',
          {
            'id': item['id'].toString(),
            'title': item['title'],
            'amount': (item['amount'] as num?)?.toDouble() ?? 0.0,
            'unit': item['unit'] ?? 'VND',
            'type': item['type'],
            'date': item['date'],
            'note': item['note'],
            'addToReport': _boolToInt(item['addToReport'], defaultValue: 1),
            'notifyDate': item['notifyDate'],
            'walletId': item['walletId'],
            'groupId': item['groupId'],
            'categorySource': item['categorySource'],
            'excludeFromReport': _boolToInt(item['excludeFromReport']),
            'isDeleted': _boolToInt(item['isDeleted']),
            'updatedAt': item['updatedAt']?.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }

    // 4. Nhập budgets (GIỮ NGUYÊN id & isDeleted)
    if (data['budgets'] is List) {
      for (final item in data['budgets']) {
        if (keep.contains('budgets/${item['id']}')) continue;
        await txn.insert(
          'budgets',
          {
            if (item['id'] != null) 'id': item['id'],
            'title': item['title'],
            'budget': (item['budget'] as num?)?.toDouble() ?? 0.0,
            'unit': item['unit'] ?? 'VND',
            'type': item['type'],
            'fromDate': item['fromDate'],
            'toDate': item['toDate'],
            'note': item['note'],
            'isRepeat': _boolToInt(item['isRepeat']),
            'walletId': item['walletId'],
            'groupId': item['groupId'],
            'budgetType': item['budgetType'] ?? 'month',
            'isDeleted': _boolToInt(item['isDeleted']),
            'updatedAt': item['updatedAt']?.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }

    // 5. Nhập loans
    if (data['loans'] is List) {
      for (final item in data['loans']) {
        if (keep.contains('loans/${item['id']}')) continue;
        await txn.insert(
          'loans',
          {
            'id': item['id'].toString(),
            'personName': item['personName'],
            'amount': (item['amount'] as num?)?.toDouble() ?? 0.0,
            'paidAmount': (item['paidAmount'] as num?)?.toDouble() ?? 0.0,
            'type': item['type'],
            'date': item['date'],
            'dueDate': item['dueDate'],
            'note': item['note'],
            'status': item['status'] ?? 'unpaid',
            'currency': item['currency'] ?? 'VND',
            'walletId': item['walletId'],
            'phoneNumber': item['phoneNumber'],
            'remindBeforeDays': item['remindBeforeDays'],
            'remindTime': item['remindTime'],
            'isDeleted': _boolToInt(item['isDeleted']),
            'updatedAt': item['updatedAt']?.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }

    // 6. Nhập loan_payments
    if (data['loanPayments'] is List) {
      for (final item in data['loanPayments']) {
        if (keep.contains('loan_payments/${item['id']}')) continue;
        await txn.insert(
          'loan_payments',
          {
            'id': item['id'].toString(),
            'loanId': item['loanId'].toString(),
            'amount': (item['amount'] as num?)?.toDouble() ?? 0.0,
            'date': item['date'],
            'note': item['note'],
            'walletId': item['walletId'],
            'isDeleted': _boolToInt(item['isDeleted']),
            'updatedAt': item['updatedAt']?.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }

    // 7. Nhập reminders
    if (data['reminders'] is List) {
      for (final item in data['reminders']) {
        if (keep.contains('reminders/${item['id']}')) continue;
        await txn.insert(
          'reminders',
          {
            'id': item['id'].toString(),
            'title': item['title'],
            'amount': (item['amount'] as num?)?.toDouble() ?? 0.0,
            'type': item['type'],
            'dueDate': item['dueDate'],
            'remindBeforeDays': item['remindBeforeDays'] ?? 0,
            'remindTime': item['remindTime'] ?? '08:00',
            'isPaid': _boolToInt(item['isPaid']),
            'note': item['note'],
            'isDeleted': _boolToInt(item['isDeleted']),
            'updatedAt': item['updatedAt']?.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }
  }
}
