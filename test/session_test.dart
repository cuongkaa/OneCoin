import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/GroupModel.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/api_service.dart';
import 'package:onemorecoin/services/local_data.dart';
import 'package:onemorecoin/services/sync_queue.dart';

import 'support/fake_server.dart';
import 'support/test_env.dart';

void main() {
  late FakeServer server;
  late TestEnv env;
  late StorageStageProxy session;

  setUp(() async {
    server = await FakeServer.start();
    env = await TestEnv.start(serverUrl: server.url);
    session = StorageStageProxy();
    await session.ensureInitialized();
  });
  tearDown(() async {
    await env.stop();
    await server.stop();
  });

  Future<void> flush() async {
    await settle();
    ApiService.instance.resetReachabilityCache();
    await SyncQueue.instance.processQueue();
  }

  test('P0-1: đổi tài khoản không lộ và không ghi đè dữ liệu người trước',
      () async {
    server.addAccount('a', 'secret123')
      ..put('wallets', {'id': 1, 'name': 'VCB của A', 'balance': 9000000})
      ..put('transactions', {
        'id': 'a1', 'amount': 5, 'type': 'expense', 'date': '2026-12-01',
        'walletId': 1, 'groupId': 1,
      });
    final b = server.addAccount('b', 'secret123')
      ..put('wallets', {'id': 1, 'name': 'Momo của B', 'balance': 300000});

    await session.loginUser(username: 'a', password: 'secret123');
    final wallets = WalletModelProxy();
    final txs = TransactionModelProxy();
    await settle();
    txs.walletModel = wallets.getById(1);
    expect(txs.getAll(), hasLength(1));

    await session.logoutUser();
    expect(wallets.getAll(), isEmpty, reason: 'RAM còn ví của A');
    expect(txs.getAll(), isEmpty, reason: 'RAM còn giao dịch của A');

    expect(await session.loginUser(username: 'b', password: 'secret123'), isNull);
    expect(wallets.getById(1).name, 'Momo của B');
    expect(txs.walletModel.id, 0, reason: 'bộ lọc ví phải về mặc định');

    await txs.add(expense('b1', 50000));
    await wallets.updateBalance(
        wallets.getById(1), wallets.getById(1).balance! - 50000);
    await flush();
    expect(b.row('wallets', 1)?['name'], 'Momo của B');
    expect(b.row('wallets', 1)?['balance'], 250000);
  });

  test('P0-2: tải cloud lỗi thì không vào app và không đè ví thật', () async {
    final a = server.addAccount('a', 'secret123')
      ..put('wallets', {'id': 1, 'name': 'Techcombank', 'balance': 5000000});
    server.failures['/sync/download'] = 500;

    final error = await session.loginUser(username: 'a', password: 'secret123');
    expect(error, isNotNull);
    expect(session.isLogin, isFalse);
    expect(session.getCurrentUser(), isNull);
    expect(await ApiService.instance.hasToken(), isFalse);

    server.failures.clear();
    expect(await session.loginUser(username: 'a', password: 'secret123'), isNull);
    final wallets = WalletModelProxy();
    await flush();
    expect(wallets.getById(1).balance, 5000000);
    expect(a.row('wallets', 1)?['balance'], 5000000);
  });

  group('P0-2: dữ liệu khách khi đăng nhập', () {
    late FakeAccount a;
    late WalletModelProxy wallets;
    late TransactionModelProxy txs;

    setUp(() async {
      a = server.addAccount('a', 'secret123')
        ..put('wallets', {'id': 1, 'name': 'Ví chính', 'balance': 5000000})
        ..put('groups',
            {'id': 40, 'name': 'Ăn uống', 'type': 'expense', 'index': 1});
      wallets = WalletModelProxy();
      GroupModelProxy();
      await settle();
      txs = TransactionModelProxy();
      await settle();
      await session.enterAsGuest();
      await txs.add(expense('g1', 20000));
      await wallets.updateBalance(wallets.getById(1), -20000);
      await settle();
    });

    Future<String?> login(LocalDataChoice choice) => session.loginUser(
          username: 'a',
          password: 'secret123',
          onLocalData: (summary) async {
            expect(summary.transactions, 1);
            return choice;
          },
        );

    test('gộp: giữ ví cloud, thêm ví khách và giao dịch', () async {
      expect(await login(LocalDataChoice.merge), isNull);
      await flush();
      expect(a.row('wallets', 1)?['balance'], 5000000);
      final guest = a.data['wallets']!.values
          .singleWhere((w) => w['name'] == 'Ví chính (máy này)');
      expect(guest['balance'], -20000);
      expect(a.row('transactions', 'g1')?['walletId'], guest['id']);
      expect(a.row('transactions', 'g1')?['groupId'], 40,
          reason: 'nhóm trùng tên phải dùng nhóm cloud');
      expect(wallets.getAll(), hasLength(2));
      expect(txs.getAll(), hasLength(1));
      expect(await env.count('pending_actions'), 0);
    });

    test('bỏ: chỉ còn dữ liệu cloud', () async {
      expect(await login(LocalDataChoice.discard), isNull);
      await flush();
      expect(txs.getAll(), isEmpty);
      expect(a.data['transactions'], isEmpty);
      expect(a.row('wallets', 1)?['balance'], 5000000);
    });

    test('huỷ: dữ liệu khách nguyên vẹn, cloud không bị đụng', () async {
      expect(await login(LocalDataChoice.cancel),
          StorageStageProxy.loginCancelled);
      await flush();
      expect(await ApiService.instance.hasToken(), isFalse);
      expect(await env.count('transactions_table'), 1);
      expect(a.data['transactions'], isEmpty);
      expect(a.row('wallets', 1)?['balance'], 5000000);
    });

    test('gộp nhưng tải lỗi: dữ liệu khách nguyên vẹn', () async {
      server.failures['/sync/download'] = 500;
      expect(await login(LocalDataChoice.merge), isNotNull);
      expect(await env.count('transactions_table'), 1);
      expect(await env.count('pending_actions'), greaterThan(0));
    });
  });

  test('phiên hết hạn, đăng nhập lại cùng tài khoản: không nhân đôi, không mất',
      () async {
    final a = server.addAccount('a', 'secret123')
      ..put('wallets', {'id': 1, 'name': 'VCB', 'balance': 100});
    await session.loginUser(username: 'a', password: 'secret123');
    final txs = TransactionModelProxy();
    await settle();
    await ApiService.instance.clearToken();
    await txs.add(expense('offline', 10));
    await settle();

    expect(
        await session.loginUser(
          username: 'a',
          password: 'secret123',
          onLocalData: (_) => fail('không được hỏi với cùng tài khoản'),
        ),
        isNull);
    expect(a.row('transactions', 'offline'), isNotNull);
    expect(a.data['wallets'], hasLength(1));
    expect(txs.getAll(), hasLength(1));
  });

  group('P0-3: đăng xuất', () {
    late FakeAccount a;
    late TransactionModelProxy txs;
    setUp(() async {
      a = server.addAccount('a', 'secret123')
        ..put('wallets', {'id': 1, 'name': 'VCB', 'balance': 100});
      await session.loginUser(username: 'a', password: 'secret123');
      txs = TransactionModelProxy();
      await settle();
    });

    test('chưa đồng bộ được thì không xoá; ép mới xoá', () async {
      server.failures['/transactions'] = 503;
      await txs.add(expense('t1', 10));
      await settle();
      final result = await session.logoutUser();
      expect(result.done, isFalse);
      expect(result.unsynced, 1);
      expect(session.isLogin, isTrue);
      expect(await env.count('transactions_table'), 1);
      expect(await ApiService.instance.hasToken(), isTrue);

      expect((await session.logoutUser(force: true)).done, isTrue);
      expect(await env.count('transactions_table'), 0);
      expect(session.isLogin, isFalse);
    });

    test('đẩy nốt thay đổi rồi mới xoá, không gửi đè toàn bộ dữ liệu', () async {
      await txs.add(expense('t1', 10));
      await settle();
      a.row('wallets', 1)!['balance'] = 999; // thiết bị khác vừa sửa
      expect((await session.logoutUser()).done, isTrue);
      expect(a.row('transactions', 't1'), isNotNull);
      expect(a.row('wallets', 1)?['balance'], 999);
      expect(server.requests, isNot(contains('POST /sync/upload')));
    });
  });

  test('P0-3: dữ liệu chỉ có trên máy thì phải xác nhận trước khi xoá',
      () async {
    await session.enterAsGuest();
    final txs = TransactionModelProxy();
    await txs.add(expense('g', 10));
    await settle();
    final result = await session.logoutUser();
    expect(result.done, isFalse);
    expect(result.localOnly, isTrue);
    expect(await env.count('transactions_table'), 1);
  });
}
