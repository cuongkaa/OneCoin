import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/api_service.dart';
import 'package:onemorecoin/services/sync_queue.dart';
import 'package:onemorecoin/services/sync_service.dart';

import 'support/fake_server.dart';
import 'support/test_env.dart';

void main() {
  late FakeServer server;
  late TestEnv env;
  late FakeAccount cloud;
  late StorageStageProxy session;
  late WalletModelProxy wallets;
  late TransactionModelProxy txs;

  setUp(() async {
    server = await FakeServer.start();
    env = await TestEnv.start(serverUrl: server.url);
    cloud = server.addAccount('a', 'secret123')
      ..put('wallets', {'id': 1, 'name': 'VCB', 'balance': 1000});
    session = StorageStageProxy();
    await session.ensureInitialized();
    await session.loginUser(username: 'a', password: 'secret123');
    wallets = WalletModelProxy();
    txs = TransactionModelProxy();
    await settle();
  });
  tearDown(() async {
    await env.stop();
    await server.stop();
  });

  Future<void> push() async {
    ApiService.instance.resetReachabilityCache();
    await SyncQueue.instance.processQueue();
  }

  test('4.1: mục kẹt "syncing" do app bị tắt được gửi lại', () async {
    await txs.add(expense('t1', 5));
    await (await env.db).update('pending_actions', {'status': 'syncing'});
    await push();
    expect(cloud.row('transactions', 't1'), isNotNull);
    expect(await env.count('pending_actions'), 0);
  });

  test('4.2: 130 thao tác gặp giới hạn tốc độ không mất mục nào', () async {
    server.intercept = (_, path) => path == '/transactions' ? 429 : null;
    for (var i = 0; i < 130; i++) {
      await txs.add(expense('t$i', 1));
    }
    for (var i = 0; i < 8; i++) {
      await push();
    }
    expect(await env.count('pending_actions', "status = 'pending'"), 130);
    expect(await SyncQueue.instance.getFailedCount(), 0);
    server.intercept = null;
    await push();
    expect(cloud.data['transactions'], hasLength(130));
  });

  test('4.2: mục bị từ chối không chặn mục sau, thử lại hoặc bỏ được',
      () async {
    server.intercept = (_, path) => path == '/transactions' ? 400 : null;
    await txs.add(expense('bad', 1));
    await wallets.updateBalance(wallets.getById(1), 900);
    await push();
    expect(cloud.row('wallets', 1)?['balance'], 900);
    expect(SyncQueue.instance.status.value, const SyncStatus(failed: 1));

    server.intercept = null;
    await SyncQueue.instance.retryFailed();
    expect(cloud.row('transactions', 'bad'), isNotNull);

    server.intercept = (_, path) => path == '/transactions' ? 400 : null;
    await txs.add(expense('drop', 1));
    await push();
    await SyncQueue.instance.discardFailed();
    expect(await SyncService.instance.pullChanges(), isTrue);
    expect(txs.getAll().map((t) => t.id), ['bad']);
  });

  test('4.2: mất phản hồi rồi xoá thì máy chủ vẫn nhận lệnh xoá', () async {
    server.intercept = (_, path) => path == '/transactions' ? 503 : null;
    await txs.add(expense('t1', 5));
    await push();
    cloud.put('transactions', {'id': 't1', 'amount': 5}); // thực ra đã tới nơi
    server.intercept = null;
    await txs.deleteById('t1');
    await push();
    expect(cloud.row('transactions', 't1')?['isDeleted'], anyOf(true, 1));
  });

  test('4.3: hai máy cùng chi tiêu, số dư không đè nhau', () async {
    cloud.put('wallets', {'id': 1, 'balance': 700}); // máy khác vừa chi 300
    await wallets.updateBalance(wallets.getById(1), 950); // máy này chi 50
    await wallets.updateBalance(wallets.getById(1), 900); // rồi 50 nữa
    expect(await env.count('pending_actions'), 1, reason: 'được gộp');
    await push();
    expect(cloud.row('wallets', 1)?['balance'], 600);
    await SyncService.instance.pullChanges();
    expect(wallets.getById(1).balance, 600);
  });

  test('4.5: thấy thay đổi của máy khác, kể cả xoá', () async {
    cloud
      ..put('transactions', {
        'id': 'other', 'amount': 9, 'type': 'expense', 'date': '2026-12-01',
        'walletId': 1, 'groupId': 1,
      })
      ..put('wallets', {'id': 2, 'name': 'Momo', 'balance': 5});
    expect(await SyncService.instance.pullChanges(), isTrue);
    expect(txs.getAll().single.id, 'other');
    expect(wallets.getAll(), hasLength(2));
    cloud.put('transactions', {'id': 'other', 'isDeleted': true});
    await SyncService.instance.pullChanges();
    expect(txs.getAll(), isEmpty);
  });

  test('4.5: không kéo về khi máy còn thay đổi chưa gửi', () async {
    server.intercept = (method, _) => method == 'POST' ? 503 : null;
    await txs.add(expense('mine', 5));
    expect(await SyncService.instance.pullChanges(), isFalse);
    expect(txs.getAll().single.id, 'mine');
    expect(await env.count('transactions_table'), 1);
  });

  test('4.6: xoá tất cả gồm cả cloud; sai mật khẩu hoặc mất mạng thì giữ nguyên',
      () async {
    await txs.add(expense('t1', 5));
    await push();
    expect(await session.deleteAllData(password: 'sai'), contains('Mật khẩu'));
    server.failures['/sync/data'] = 503;
    expect(await session.deleteAllData(password: 'secret123'), isNotNull);
    server.failures.clear();
    expect(txs.getAll(), hasLength(1));

    expect(await session.deleteAllData(password: 'secret123'), isNull);
    expect(txs.getAll(), isEmpty);
    expect(cloud.row('transactions', 't1')?['isDeleted'], true);
    expect(wallets.getAll().single.name, 'Ví chính');
    await push();
    expect(cloud.row('wallets', 1)?['name'], 'Ví chính');
  });
}
