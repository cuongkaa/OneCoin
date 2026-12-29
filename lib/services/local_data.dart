import 'dart:convert';

import 'package:onemorecoin/services/sync_service.dart';
import 'package:onemorecoin/utils/database_helper.dart';
import 'package:onemorecoin/utils/id_generator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Người dùng chọn gì với dữ liệu đang có trên máy khi đăng nhập tài khoản khác.
enum LocalDataChoice { merge, discard, cancel }

typedef LocalDataPrompt = Future<LocalDataChoice> Function(
    LocalDataSummary summary);

class LocalDataSummary {
  const LocalDataSummary({
    required this.transactions,
    required this.wallets,
    required this.budgets,
    required this.loans,
    required this.reminders,
    required this.unsynced,
    required this.ownedByOtherAccount,
  });

  final int transactions;

  /// Không tính "Ví chính" 0đ do app tự tạo.
  final int wallets;
  final int budgets;
  final int loans;
  final int reminders;
  final int unsynced;

  /// Dữ liệu là bản sao của một tài khoản cloud khác: không được gộp.
  final bool ownedByOtherAccount;

  bool get hasData =>
      transactions + wallets + budgets + loans + reminders > 0;
}

/// Biết dữ liệu trong SQLite thuộc về ai và gộp dữ liệu khách vào tài khoản.
class LocalData {
  LocalData._();
  static final LocalData instance = LocalData._();

  static const _ownerKey = 'local_data_owner';

  /// Id tài khoản cloud mà SQLite đang là bản sao; null nếu là dữ liệu khách
  /// hoặc tài khoản chỉ có trên máy.
  Future<String?> owner() async {
    final value =
        (await SharedPreferences.getInstance()).getString(_ownerKey) ?? '';
    return value.isEmpty ? null : value;
  }

  Future<void> setOwner(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ownerKey, userId ?? '');
    if (userId == null) await SyncService.instance.forgetCursor();
  }

  /// Bản cài cũ chưa ghi chủ dữ liệu: suy ra một lần từ phiên đang lưu.
  Future<void> migrateOwner() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_ownerKey)) return;
    String? owner;
    final raw = prefs.getString('user');
    if (raw != null && prefs.getBool('isLogin') == true) {
      final user = jsonDecode(raw) as Map;
      final localOnly =
          prefs.getString('unsynced_account_${user['username']}') != null;
      if (!localOnly) owner = user['id']?.toString();
    }
    await setOwner(owner);
  }

  Future<List<Map<String, Object?>>> _live(DatabaseExecutor db, String table) =>
      db.query(table, where: 'isDeleted = 0 OR isDeleted IS NULL');

  Future<int> unsyncedCount() async {
    final db = await DatabaseHelper.instance.database;
    return (await db.query('pending_actions', columns: ['id'])).length;
  }

  Future<LocalDataSummary> summary({String? forUserId}) async {
    final db = await DatabaseHelper.instance.database;
    final current = await owner();
    final wallets = await _live(db, 'wallets');
    return LocalDataSummary(
      transactions: (await _live(db, 'transactions_table')).length,
      wallets: wallets.where((w) => !_isUntouchedDefault(w)).length,
      budgets: (await _live(db, 'budgets')).length,
      loans: (await _live(db, 'loans')).length,
      reminders: (await _live(db, 'reminders')).length,
      unsynced: await unsyncedCount(),
      ownedByOtherAccount: current != null && current != forUserId,
    );
  }

  static bool _isUntouchedDefault(Map<String, Object?> wallet) =>
      wallet['name'] == 'Ví chính' &&
      ((wallet['balance'] as num?) ?? 0) == 0;

  Future<LocalSnapshot> capture() async {
    final db = await DatabaseHelper.instance.database;
    return LocalSnapshot({
      for (final table in LocalSnapshot.tables)
        table: [
          for (final row in await _live(db, table))
            Map<String, Object?>.from(row)
        ],
    });
  }
}

/// Bản chụp dữ liệu khách, giữ trên RAM trong lúc SQLite được thay bằng dữ liệu cloud.
class LocalSnapshot {
  LocalSnapshot(this._rows);

  static const tables = [
    'wallets',
    'groups',
    'transactions_table',
    'budgets',
    'loans',
    'loan_payments',
    'reminders',
  ];

  final Map<String, List<Map<String, Object?>>> _rows;

  /// Chèn lại vào SQLite với id ví/nhóm/ngân sách mới để không đè dữ liệu cloud,
  /// và xếp hàng đồng bộ. Chạy trong cùng giao dịch với bước nhập cloud.
  Future<void> mergeInto(Transaction txn) async {
    final walletIds = await _mergeWallets(txn);
    final groupIds = await _mergeGroups(txn);

    int? remap(Map<int, int> ids, Object? old, {required bool nullable}) =>
        ids[old] ?? (nullable ? null : 0);

    for (final row in _rows['transactions_table']!) {
      await _insert(txn, 'transactions_table', {
        ...row,
        'walletId': remap(walletIds, row['walletId'], nullable: false),
        'groupId': remap(groupIds, row['groupId'], nullable: false),
      });
    }
    final budgetIds = [
      for (final b in await txn.query('budgets', columns: ['id'])) b['id'] as int
    ];
    for (final row in _rows['budgets']!) {
      final id = newClientId(budgetIds);
      budgetIds.add(id);
      await _insert(txn, 'budgets', {
        ...row,
        'id': id,
        'walletId': remap(walletIds, row['walletId'], nullable: false),
        'groupId': remap(groupIds, row['groupId'], nullable: false),
      });
    }
    for (final table in ['loans', 'loan_payments']) {
      for (final row in _rows[table]!) {
        await _insert(txn, table, {
          ...row,
          'walletId': remap(walletIds, row['walletId'], nullable: true),
        });
      }
    }
    for (final row in _rows['reminders']!) {
      await _insert(txn, 'reminders', row);
    }
  }

  Future<Map<int, int>> _mergeWallets(Transaction txn) async {
    final cloud = await txn.query('wallets');
    final ids = [for (final w in cloud) w['id'] as int];
    final names = {for (final w in cloud) w['name']};
    final used = {
      for (final table in [
        'transactions_table',
        'budgets',
        'loans',
        'loan_payments'
      ])
        for (final row in _rows[table]!) row['walletId']
    };
    final result = <int, int>{};
    for (final row in _rows['wallets']!) {
      final oldId = row['id'] as int;
      if (LocalData._isUntouchedDefault(row) && !used.contains(oldId)) continue;
      final id = newClientId(ids);
      ids.add(id);
      result[oldId] = id;
      await _insert(txn, 'wallets', {
        ...row,
        'id': id,
        if (names.contains(row['name'])) 'name': '${row['name']} (máy này)',
      });
    }
    return result;
  }

  /// Nhóm trùng tên và loại thì dùng luôn nhóm trên cloud.
  Future<Map<int, int>> _mergeGroups(Transaction txn) async {
    String key(Map<String, Object?> g) => '${g['type']}|${g['name']}';
    final cloud = await txn.query('groups');
    final ids = [for (final g in cloud) g['id'] as int];
    final byKey = {for (final g in cloud) key(g): g['id'] as int};
    final result = <int, int>{};
    final created = <Map<String, Object?>>[];
    for (final row in _rows['groups']!) {
      final oldId = row['id'] as int;
      final match = byKey[key(row)];
      if (match != null) {
        result[oldId] = match;
        continue;
      }
      final id = newClientId(ids);
      ids.add(id);
      result[oldId] = id;
      byKey[key(row)] = id;
      created.add({...row, 'id': id});
    }
    for (final row in created) {
      final parent = row['parentId'];
      await _insert(txn, 'groups', {
        ...row,
        'parentId': (parent == null || parent == 0) ? parent : result[parent],
      });
    }
    return result;
  }

  Future<void> _insert(
      Transaction txn, String table, Map<String, Object?> row) async {
    // "index" là từ khoá SQL nên phải đặt trong ngoặc kép khi ghi.
    final values = {
      for (final e in row.entries)
        (e.key == 'index' ? '"index"' : e.key): e.value,
    };
    await txn.insert(table, values,
        conflictAlgorithm: ConflictAlgorithm.replace);
    await txn.insert('pending_actions', {
      'tableName': table,
      'actionType': 'create',
      'recordId': row['id'].toString(),
      'payload': jsonEncode(row),
      'requestId': const Uuid().v4(),
      'status': 'pending',
      'retryCount': 0,
      'createdAt': DateTime.now().toIso8601String(),
      'lastAttempt': null,
    });
  }
}
