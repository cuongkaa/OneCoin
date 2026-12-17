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
}
