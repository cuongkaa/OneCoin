import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/services/AppUpdateService.dart';

void main() {
  group('AppUpdateService.compareVersions', () {
    test('detects newer patch, minor, and major versions', () {
      expect(AppUpdateService.compareVersions('v1.0.1', '1.0.0'), greaterThan(0));
      expect(AppUpdateService.compareVersions('v1.1.0', '1.0.9'), greaterThan(0));
      expect(AppUpdateService.compareVersions('v2.0.0', '1.9.9'), greaterThan(0));
    });

    test('returns 0 when versions match', () {
      expect(AppUpdateService.compareVersions('v1.0.0', '1.0.0'), 0);
      expect(AppUpdateService.compareVersions('1.2.3', 'v1.2.3'), 0);
    });

    test('detects older remote versions', () {
      expect(AppUpdateService.compareVersions('v1.0.0', '1.0.1'), lessThan(0));
      expect(AppUpdateService.compareVersions('v1.2.0', '1.3.0'), lessThan(0));
    });

    test('compares build numbers when semantic versions match', () {
      expect(
        AppUpdateService.compareVersions('v1.0.0+2', '1.0.0', currentBuildNumber: 1),
        greaterThan(0),
      );
      expect(
        AppUpdateService.compareVersions('v1.0.0+1', '1.0.0', currentBuildNumber: 2),
        lessThan(0),
      );
    });
  });

  group('verifyApk', () {
    late File apk;
    final bytes = List<int>.generate(5000, (i) => i % 251);
    final hash = sha256.convert(bytes).toString();
    setUp(() async {
      final dir = await Directory.systemTemp.createTemp('apk_test');
      apk = await File('${dir.path}/a.apk').writeAsBytes(bytes);
    });
    tearDown(() => apk.parent.delete(recursive: true));

    test('khớp SHA-256 thì giữ file', () async {
      await AppUpdateService.verifyApk(apk,
          expectedSha256: hash, expectedBytes: 5000);
      expect(await apk.exists(), isTrue);
    });

    test('sai mã, thiếu mã hoặc tải dở thì xoá và báo lỗi', () async {
      for (final (sha, size) in [('0' * 64, 5000), (null, 5000), (hash, 9000)]) {
        await apk.writeAsBytes(bytes);
        await expectLater(
            AppUpdateService.verifyApk(apk,
                expectedSha256: sha, expectedBytes: size),
            throwsA(isA<HttpException>()));
        expect(await apk.exists(), isFalse);
      }
    });

    test('đọc digest của GitHub', () {
      expect(AppUpdateService.parseSha256Digest('sha256:${'AB' * 32}'), 'ab' * 32);
      expect(AppUpdateService.parseSha256Digest('md5:123'), isNull);
      expect(AppUpdateService.parseSha256Digest(null), isNull);
    });
  });
}
