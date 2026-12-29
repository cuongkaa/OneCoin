import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:onemorecoin/services/api_config.dart';
import 'package:onemorecoin/services/api_service.dart';
import 'package:onemorecoin/services/sync_service.dart';
import 'package:onemorecoin/utils/database_helper.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Một thay đổi trên máy: vừa ghi SQLite vừa xếp hàng đồng bộ.
class LocalWrite {
  LocalWrite.create(this.table, Map<String, dynamic> this.row)
      : action = 'create',
        id = row['id'] as Object,
        delta = 0,
        cascade = null;

  LocalWrite.update(this.table, Map<String, dynamic> this.row)
      : action = 'update',
        id = row['id'] as Object,
        delta = 0,
        cascade = null;

  /// Cộng [delta] vào số dư đang lưu của ví. Ví không còn thì bỏ qua.
  LocalWrite.adjustBalance(int walletId, this.delta)
      : table = 'wallets',
        action = 'update',
        id = walletId,
        row = null,
        cascade = null;

  /// Xoá mềm; [cascade] xoá kèm bản ghi con (máy chủ tự làm điều tương tự).
  LocalWrite.delete(this.table, this.id, {this.cascade})
      : action = 'delete',
        delta = 0,
        row = null;

  final String table;
  final String action;
  final Object id;
  final Map<String, dynamic>? row;
  final double delta;

  /// bảng con -> cột khoá ngoại
  final Map<String, String>? cascade;

  /// Trả về nội dung cần gửi máy chủ, null nếu không có gì thay đổi.
  Future<Map<String, dynamic>?> _apply(Transaction txn) async {
    if (action == 'update' && row == null) {
      final found = await txn.query(table,
          where: 'id = ? AND (isDeleted = 0 OR isDeleted IS NULL)',
          whereArgs: [id]);
      if (found.isEmpty) return null;
      final before = (found.first['balance'] as num?)?.toDouble() ?? 0;
      final changed = {
        'balance': before + delta,
        'updatedAt': DateTime.now().toIso8601String(),
      };
      await txn.update(table, changed, where: 'id = ?', whereArgs: [id]);
      return {...found.first, ...changed, 'balanceBase': before}
        ..remove('isDeleted');
    }
    if (action == 'delete') {
      final deleted = {
        'isDeleted': 1,
        'updatedAt': DateTime.now().toIso8601String(),
      };
      await txn.update(table, deleted, where: 'id = ?', whereArgs: [id]);
      for (final entry in (cascade ?? const <String, String>{}).entries) {
        await txn.update(entry.key, deleted,
            where: '${entry.value} = ?', whereArgs: [id]);
      }
      return {'id': id, 'isDeleted': 1};
    }
    final payload = {
      for (final e in row!.entries) e.key.replaceAll('"', ''): e.value,
    };
    if (action == 'create') {
      await txn.insert(table, row!);
      return payload;
    }
    if (table == 'wallets') {
      // Gửi kèm số dư trước khi sửa để máy chủ cộng phần chênh lệch, nhờ đó hai
      // thiết bị cùng chi tiêu không ghi đè số dư của nhau.
      final before = await txn.query(table,
          columns: ['balance'], where: 'id = ?', whereArgs: [id], limit: 1);
      if (before.isNotEmpty) {
        payload['balanceBase'] = before.first['balance'] ?? 0;
      }
    }
    await txn.update(table, row!, where: 'id = ?', whereArgs: [id]);
    return payload;
  }
}

class SyncStatus {
  const SyncStatus({this.pending = 0, this.failed = 0});
  final int pending;

  /// Mục máy chủ từ chối, cần người dùng thử lại hoặc bỏ.
  final int failed;

  @override
  bool operator ==(Object other) =>
      other is SyncStatus && other.pending == pending && other.failed == failed;

  @override
  int get hashCode => Object.hash(pending, failed);
}

enum _Outcome {
  done,

  /// Mạng, giới hạn tốc độ hoặc máy chủ bận: dừng lại, thử sau, không tính là lỗi.
  retryLater,

  /// Máy chủ báo lỗi nội bộ: tính một lần thử.
  serverError,

  /// Máy chủ từ chối dữ liệu: thử lại y nguyên cũng vô ích.
  rejected,
}

/// Hàng đợi đồng bộ offline-first.
///
/// Mỗi thao tác được lưu vào SQLite cùng transaction với dữ liệu rồi đẩy lên máy
/// chủ theo thứ tự. Mỗi mục có requestId nên gửi lại không bị áp dụng hai lần.
class SyncQueue {
  static final SyncQueue instance = SyncQueue._();
  SyncQueue._();

  static const int _maxServerErrors = 5;
  static const int _baseDelayMs = 1000;
  static const int _maxJitterMs = 500;
  static const Duration _firstCooldown = Duration(seconds: 5);
  static const Duration _maxCooldown = Duration(minutes: 5);

  bool _isProcessing = false;
  bool _flushRequested = false;
  Duration _cooldown = _firstCooldown;
  Timer? _timer;
  final _uuid = const Uuid();

  /// Số mục đang chờ / bị lỗi, để giao diện theo dõi.
  final ValueNotifier<SyncStatus> status = ValueNotifier(const SyncStatus());

  /// Tạm ngưng đẩy tự động trong lúc đăng nhập: token đã là của tài khoản mới
  /// nhưng hàng đợi có thể vẫn chứa thao tác của người trước.
  bool paused = false;

  /// Ghi các thay đổi vào SQLite và hàng đợi trong MỘT transaction: hoặc có cả
  /// hai, hoặc không có gì, kể cả khi app bị tắt giữa chừng.
  Future<void> commit(List<LocalWrite> writes) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      for (final write in writes) {
        final payload = await write._apply(txn);
        if (payload == null) continue;
        await _enqueue(txn, write.table, write.action, '${write.id}', payload);
      }
    });
    _schedule(const Duration(milliseconds: 400));
    unawaited(refreshStatus());
  }

  /// Gộp với mục CHƯA TỪNG gửi của cùng bản ghi. Mục đã gửi thử có thể đã tới
  /// máy chủ (chỉ mất phản hồi) nên phải giữ nguyên cùng requestId của nó.
  Future<void> _enqueue(Transaction txn, String table, String action,
      String recordId, Map<String, dynamic> payload) async {
    final now = DateTime.now().toIso8601String();
    final untouched = await txn.query(
      'pending_actions',
      where:
          'tableName = ? AND recordId = ? AND status = ? AND lastAttempt IS NULL',
      whereArgs: [table, recordId, 'pending'],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (untouched.isNotEmpty && action != 'create') {
      final previous = untouched.first;
      final wasCreate = previous['actionType'] == 'create';
      if (action == 'delete' && wasCreate) {
        // Máy chủ chưa từng biết bản ghi này
        await txn.delete('pending_actions',
            where: 'id = ?', whereArgs: [previous['id']]);
        return;
      }
      if (wasCreate) {
        payload.remove('balanceBase');
      } else if (action == 'update' && payload.containsKey('balanceBase')) {
        final old = jsonDecode(previous['payload'] as String) as Map;
        if (old.containsKey('balanceBase')) {
          payload['balanceBase'] = old['balanceBase'];
        }
      }
      if (previous['actionType'] != 'delete') {
        await txn.update(
          'pending_actions',
          {
            'actionType': wasCreate ? 'create' : action,
            'payload': jsonEncode(payload),
            'requestId': _uuid.v4(),
            'createdAt': now,
          },
          where: 'id = ?',
          whereArgs: [previous['id']],
        );
        return;
      }
    }

    await txn.insert('pending_actions', {
      'tableName': table,
      'actionType': action,
      'recordId': recordId,
      'payload': jsonEncode(payload),
      'requestId': _uuid.v4(),
      'status': 'pending',
      'retryCount': 0,
      'createdAt': now,
      'lastAttempt': null,
    });
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, processQueue);
  }

  /// Đẩy lần lượt (FIFO) cho tới khi hết hoặc gặp sự cố mạng.
  Future<void> processQueue() async {
    if (_isProcessing || paused) return;
    // Chưa đăng nhập tài khoản đám mây → không gửi gì
    if (!await ApiService.instance.hasToken()) return;
    if (_isProcessing || paused) return;

    _isProcessing = true;
    try {
      final db = await DatabaseHelper.instance.database;
      // App từng bị tắt giữa lúc gửi: trả mục kẹt về hàng đợi
      await db.update('pending_actions', {'status': 'pending'},
          where: 'status = ?', whereArgs: ['syncing']);

      var checkedOnline = false;
      while (!_flushRequested && !paused) {
        final items = await db.query(
          'pending_actions',
          where: 'status = ?',
          whereArgs: ['pending'],
          orderBy: 'id ASC',
          limit: 1,
        );
        if (items.isEmpty) break;
        if (!checkedOnline) {
          if (!await ApiService.instance.isServerReachable()) {
            _retryLater();
            break;
          }
          checkedOnline = true;
        }

        final item = items.first;
        final id = item['id'] as int;
        await _mark(db, id, 'syncing', attempted: true);
        final outcome = await _send(item);
        if (outcome == _Outcome.done) {
          await db.delete('pending_actions', where: 'id = ?', whereArgs: [id]);
          _cooldown = _firstCooldown;
        } else if (outcome == _Outcome.retryLater) {
          await _mark(db, id, 'pending');
          _retryLater();
          break;
        } else if (outcome == _Outcome.rejected) {
          await _mark(db, id, 'failed');
        } else {
          final errors = (item['retryCount'] as int? ?? 0) + 1;
          final giveUp = errors >= _maxServerErrors;
          await _mark(db, id, giveUp ? 'failed' : 'pending', errors: errors);
          if (!giveUp) await _waitBeforeRetry(errors);
        }
      }
    } catch (e) {
      debugPrint('[SyncQueue] Lỗi xử lý hàng đợi: $e');
    } finally {
      _isProcessing = false;
    }
    await refreshStatus();
  }

  Future<void> _mark(Database db, int id, String status,
      {bool attempted = false, int? errors}) {
    return db.update(
      'pending_actions',
      {
        'status': status,
        if (attempted) 'lastAttempt': DateTime.now().toIso8601String(),
        if (errors != null) 'retryCount': errors,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  void _retryLater() {
    _schedule(_cooldown);
    _cooldown *= 2;
    if (_cooldown > _maxCooldown) _cooldown = _maxCooldown;
  }

  Future<void> _waitBeforeRetry(int attempt) async {
    final delay = _baseDelayMs * pow(2, attempt - 1).toInt() +
        Random().nextInt(_maxJitterMs);
    for (var waited = 0; waited < delay && !_flushRequested; waited += 100) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Gửi ngay mọi thao tác còn tồn (kể cả mục từng thất bại), mỗi mục một lần
  /// và không chờ giãn cách. Trả về số mục vẫn chưa lên được máy chủ.
  Future<int> flushNow() async {
    _timer?.cancel();
    _flushRequested = true;
    try {
      for (var i = 0; i < 100 && _isProcessing; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      final db = await DatabaseHelper.instance.database;
      final items = await db.query('pending_actions', orderBy: 'id ASC');
      if (items.isEmpty) return 0;
      if (_isProcessing || !await ApiService.instance.hasToken()) {
        return items.length;
      }
      _isProcessing = true;
      try {
        ApiService.instance.resetReachabilityCache();
        if (await ApiService.instance.isServerReachable()) {
          for (final item in items) {
            final id = item['id'] as int;
            await _mark(db, id, item['status'] as String, attempted: true);
            final outcome = await _send(item);
            if (outcome == _Outcome.done) {
              await db.delete('pending_actions',
                  where: 'id = ?', whereArgs: [id]);
            } else if (outcome == _Outcome.retryLater) {
              break; // Các mục sau chắc chắn cũng không gửi được.
            }
          }
        }
      } finally {
        _isProcessing = false;
      }
      return (await db.query('pending_actions', columns: ['id'])).length;
    } finally {
      _flushRequested = false;
      await refreshStatus();
    }
  }

  Future<_Outcome> _send(Map<String, Object?> item) async {
    final action = item['actionType'] as String;
    final url = _endpointOf(item['tableName'] as String);
    if (url == null) return _Outcome.rejected;
    final recordUrl = '$url/${Uri.encodeComponent(item['recordId'] as String)}';

    final createdAt = DateTime.tryParse(item['createdAt']?.toString() ?? '');
    final body = <String, dynamic>{
      ...jsonDecode(item['payload'] as String) as Map<String, dynamic>,
      'requestId': item['requestId'],
      // "Tuổi" của thay đổi, để máy chủ biết bản nào được sửa sau cùng
      if (createdAt != null)
        'editAgeMs': max(
            0, DateTime.now().difference(createdAt).inMilliseconds),
    };

    var result = action == 'create'
        ? await ApiService.instance.post(url, body)
        : await ApiService.instance.put(recordUrl, body);
    if (action == 'update' && result['statusCode'] == 404) {
      // Máy chủ chưa có bản ghi (lần tạo trước bị bỏ): tạo lại từ dữ liệu đầy đủ
      body.remove('balanceBase');
      result = await ApiService.instance.post(url, body);
    }

    final code = result['statusCode'] as int? ?? 0;
    final data = result['data'];
    if (code >= 200 && code < 300 || code == 409) {
      if (data is Map && data['stale'] == true) {
        // Máy khác đã sửa sau mình: lần kéo tới phải lấy lại bản trên máy chủ
        await SyncService.instance.forgetCursor();
      }
      return _Outcome.done;
    }
    if (code == 404 && action == 'delete') return _Outcome.done;
    if (result['networkError'] == true ||
        const {0, 401, 408, 429, 502, 503, 504}.contains(code) ||
        (data is Map && data['code'] == 'ACCOUNT_LOCKED')) {
      return _Outcome.retryLater;
    }
    if (code >= 500) return _Outcome.serverError;
    debugPrint('[SyncQueue] Máy chủ từ chối ${item['tableName']} '
        '(HTTP $code): ${data is Map ? data['error'] : ''}');
    return _Outcome.rejected;
  }

  String? _endpointOf(String tableName) => switch (tableName) {
        'wallets' => ApiConfig.wallets,
        'groups' => ApiConfig.groups,
        'transactions_table' => ApiConfig.transactions,
        'budgets' => ApiConfig.budgets,
        'loans' => ApiConfig.loans,
        'loan_payments' => ApiConfig.loanPayments,
        'reminders' => ApiConfig.reminders,
        _ => null,
      };

  Future<void> refreshStatus() async {
    try {
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query('pending_actions', columns: ['status']);
      final failed = rows.where((r) => r['status'] == 'failed').length;
      status.value = SyncStatus(pending: rows.length - failed, failed: failed);
    } catch (e) {
      debugPrint('[SyncQueue] Không đọc được trạng thái: $e');
    }
  }

  Future<int> getPendingCount() async {
    await refreshStatus();
    return status.value.pending;
  }

  Future<int> getFailedCount() async {
    await refreshStatus();
    return status.value.failed;
  }

  /// Thử lại các mục máy chủ từng từ chối.
  Future<void> retryFailed() async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'pending_actions',
      {'status': 'pending', 'retryCount': 0},
      where: 'status = ?',
      whereArgs: ['failed'],
    );
    await processQueue();
  }

  /// Bỏ các mục lỗi; lần kéo tới sẽ lấy lại bản trên máy chủ cho các mục đó.
  Future<void> discardFailed() async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('pending_actions',
        where: 'status = ?', whereArgs: ['failed']);
    await SyncService.instance.forgetCursor();
    await refreshStatus();
  }
}
