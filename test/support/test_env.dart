import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/services/api_service.dart';
import 'package:onemorecoin/services/api_config.dart';
import 'package:onemorecoin/services/session_events.dart';
import 'package:onemorecoin/utils/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Môi trường kiểm thử dùng đúng schema SQLite của ứng dụng (không mock DB).
class TestEnv {
  TestEnv._(this._dir);
  final Directory _dir;

  /// [serverUrl] null = không có mạng (cổng 1 luôn từ chối kết nối).
  static Future<TestEnv> start({String? serverUrl}) async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('onecoin_test_');
    await databaseFactory.setDatabasesPath(dir.path);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    SessionEvents.instance.reset();
    await ApiConfig.setServerConfig(
      customUrl: serverUrl ?? 'http://127.0.0.1:1',
      offlineOnly: false,
    );
    await ApiService.instance.clearToken();
    ApiService.instance.resetReachabilityCache();
    return TestEnv._(dir);
  }

  Future<Database> get db => DatabaseHelper.instance.database;

  Future<int> count(String table, [String? where]) async {
    final rows = await (await db).query(table, where: where);
    return rows.length;
  }

  Future<void> stop() async {
    await settle();
    await DatabaseHelper.instance.close();
    try {
      await _dir.delete(recursive: true);
    } catch (_) {}
  }
}

/// Chờ các tác vụ nền (init Provider, enqueue không await) hoàn tất.
Future<void> settle([int ms = 250]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

TransactionModel expense(String id, double amount,
        {int walletId = 1, int groupId = 1, DateTime? date}) =>
    TransactionModel(
      id,
      title: 'test',
      amount: amount,
      type: 'expense',
      date: (date ?? DateTime.now()).toString(),
      walletId: walletId,
      groupId: groupId,
    );
