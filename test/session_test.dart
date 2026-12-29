import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/api_service.dart';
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
}
