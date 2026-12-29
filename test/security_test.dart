import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/services/api_config.dart';
import 'package:onemorecoin/services/api_service.dart';
import 'package:onemorecoin/services/token_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';
import 'support/test_env.dart';

void main() {
  group('5.1: đăng nhập cục bộ', () {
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

    Future<String?> login(String password) =>
        session.loginUser(username: 'a', password: password);
    Future<void> goOffline() => ApiConfig.setServerConfig(
        customUrl: 'http://127.0.0.1:1', offlineOnly: false);

    test('máy chủ bảo trì: tạo nhanh tài khoản vẫn phải đúng mật khẩu cũ',
        () async {
      server.addAccount('a', 'secret123');
      expect(await login('secret123'), isNull);
      await session.logoutUser(force: true);

      expect(
          await session.provisionLocalAccountAndLogin(
              username: 'a', password: 'doan-mo'),
          isNotNull);
      expect(session.isLogin, isFalse);
      expect(
          await session.provisionLocalAccountAndLogin(
              username: 'a', password: 'secret123'),
          isNull);
      expect(session.isLogin, isTrue);
    });

    test('đổi mật khẩu ở máy khác: mật khẩu cũ bị từ chối', () async {
      server.addAccount('a', 'secret123');
      expect(await login('secret123'), isNull);
      await session.logoutUser(force: true);
      server.addAccount('a', 'moi-hoan-toan');
      expect(await login('secret123'), isNotNull);
      expect(session.isLogin, isFalse);
    });

    test('tài khoản bị khoá không vào được, kể cả sau khi tắt mạng', () async {
      final a = server.addAccount('a', 'secret123');
      expect(await login('secret123'), isNull);
      await session.logoutUser(force: true);
      a.locked = true;
      expect(await login('secret123'), contains('khóa'));
      await goOffline();
      ApiService.instance.resetReachabilityCache();
      expect(await login('secret123'), isNotNull);
      expect(session.isLogin, isFalse);
    });

    test('tài khoản cloud vẫn đăng nhập được khi mất mạng', () async {
      server.addAccount('a', 'secret123');
      expect(await login('secret123'), isNull);
      await session.logoutUser(force: true);
      await goOffline();
      ApiService.instance.resetReachabilityCache();
      expect(await login('sai-mat-khau'), isNotNull);
      expect(await login('secret123'), isNull);
    });

    test('tài khoản tạo lúc mất mạng được đưa lên cloud khi có mạng', () async {
      await goOffline();
      ApiService.instance.resetReachabilityCache();
      expect(
          await session.provisionLocalAccountAndLogin(
              username: 'a', password: 'secret123'),
          isNull);
      await ApiConfig.setServerConfig(
          customUrl: server.url, offlineOnly: false);
      ApiService.instance.resetReachabilityCache();
      expect(await login('secret123'), isNull);
      expect(server.accounts, contains('a'));
      expect(await env.count('users'), 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('unsynced_account_a'), isNull);
    });
  });

  test('5.3: token cũ được chuyển khỏi SharedPreferences', () async {
    SharedPreferences.setMockInitialValues(
        {'jwt_token': 'acc', 'refresh_token': 'ref'});
    FlutterSecureStorage.setMockInitialValues({});
    expect(await TokenStore().read(), (access: 'acc', refresh: 'ref'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    expect(await TokenStore().read(), (access: 'acc', refresh: 'ref'));
    await TokenStore().clear();
    expect(await TokenStore().read(), (access: null, refresh: null));
  });
}
