import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/sync_queue.dart';

import 'support/fake_server.dart';
import 'support/test_env.dart';

void main() {
  late FakeServer server;
  late TestEnv env;

  setUp(() async {
    server = await FakeServer.start();
    env = await TestEnv.start(serverUrl: server.url);
  });
  tearDown(() async {
    await env.stop();
    await server.stop();
  });

  test('giao dịch thêm/sửa/xoá được lưu trong SQLite', () async {
    final proxy = TransactionModelProxy();
    await settle();
    final tx = expense('t1', 1000);
    await proxy.add(tx);
    tx.amount = 2000;
    await proxy.update(tx);
    await proxy.fetchAll();
    expect(proxy.getById('t1').amount, 2000);
    await proxy.deleteById('t1');
    await proxy.fetchAll();
    expect(proxy.getAll(), isEmpty);
    expect(await env.count('transactions_table', 'isDeleted = 1'), 1);
  });

  test('đăng nhập tải dữ liệu cloud và giao dịch mới lên được server',
      () async {
    final account = server.addAccount('an', 'secret123')
      ..put('wallets', {'id': 1, 'name': 'VCB', 'balance': 5000000});
    final session = StorageStageProxy();
    await session.ensureInitialized();
    expect(await session.loginUser(username: 'an', password: 'secret123'),
        isNull);
    final wallets = WalletModelProxy();
    final txs = TransactionModelProxy();
    await settle();
    expect(wallets.getById(1).balance, 5000000);
    await txs.add(expense('t2', 7));
    await settle();
    await SyncQueue.instance.processQueue();
    expect(account.row('transactions', 't2')?['amount'], 7);
  });
}
