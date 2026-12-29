import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class AppVersionInfo {
  final String versionName;
  final int versionCode;

  const AppVersionInfo({
    required this.versionName,
    required this.versionCode,
  });

  String get displayLabel => 'v$versionName ($versionCode)';
}

enum UpdateCheckStatus {
  updateAvailable,
  upToDate,
  noReleaseFound,
  error,
}

class AppUpdateResult {
  final UpdateCheckStatus status;
  final AppVersionInfo currentVersion;
  final String? latestVersion;
  final String? releaseName;
  final String? releaseNotes;
  final String? apkDownloadUrl;
  final String? apkFileName;
  final int? apkSizeBytes;

  /// SHA-256 (hex) do GitHub tính khi tải file lên.
  final String? apkSha256;
  final String? releasePageUrl;
  final String? errorMessage;

  const AppUpdateResult({
    required this.status,
    required this.currentVersion,
    this.latestVersion,
    this.releaseName,
    this.releaseNotes,
    this.apkDownloadUrl,
    this.apkFileName,
    this.apkSizeBytes,
    this.apkSha256,
    this.releasePageUrl,
    this.errorMessage,
  });

  bool get hasUpdate =>
      status == UpdateCheckStatus.updateAvailable &&
      apkDownloadUrl != null &&
      apkDownloadUrl!.isNotEmpty;
}

class AppUpdateService {
  AppUpdateService._();

  static const String githubOwner = 'cuongkaa';
  static const String githubRepo = 'OneCoin';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';

  static const MethodChannel _channel =
      MethodChannel('com.example.onemorecoin/app_updater');

  static bool _hasAutoCheckedThisSession = false;

  static Future<AppVersionInfo> getCurrentVersion() async {
    if (kIsWeb || !Platform.isAndroid) {
      return const AppVersionInfo(versionName: '1.0.0', versionCode: 1);
    }
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getAppVersion',
      );
      final name = (result?['versionName'] as String?)?.trim();
      final codeRaw = result?['versionCode'];
      final code = codeRaw is int
          ? codeRaw
          : int.tryParse(codeRaw?.toString() ?? '') ?? 1;
      return AppVersionInfo(
        versionName: (name == null || name.isEmpty) ? '1.0.0' : name,
        versionCode: code,
      );
    } catch (_) {
      return const AppVersionInfo(versionName: '1.0.0', versionCode: 1);
    }
  }

  /// Compares semantic versions like `v1.0.2` vs `1.0.1` or `1.0.1+3` vs `1.0.1+2`.
  /// Returns > 0 if [latest] is newer than [current].
  static int compareVersions(String latest, String current,
      {int? currentBuildNumber}) {
    String clean(String v) => v.trim().replaceFirst(RegExp(r'^[vV]'), '');

    final latestClean = clean(latest);
    final currentClean = clean(current);

    final latestSplit = latestClean.split('+');
    final currentSplit = currentClean.split('+');

    final latestParts = latestSplit[0]
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final currentParts = currentSplit[0]
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();

    final maxLen = latestParts.length > currentParts.length
        ? latestParts.length
        : currentParts.length;

    for (var i = 0; i < maxLen; i++) {
      final l = i < latestParts.length ? latestParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (l != c) return l.compareTo(c);
    }

    final latestBuild =
        latestSplit.length > 1 ? int.tryParse(latestSplit[1]) : null;
    final currentBuild = currentSplit.length > 1
        ? int.tryParse(currentSplit[1])
        : currentBuildNumber;

    if (latestBuild != null && currentBuild != null) {
      return latestBuild.compareTo(currentBuild);
    }

    return 0;
  }

  static Future<AppUpdateResult> checkForUpdate() async {
    final current = await getCurrentVersion();

    try {
      final response = await http.get(
        Uri.parse(latestReleaseApiUrl),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'OneMoreCoin-App',
        },
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 404) {
        return AppUpdateResult(
          status: UpdateCheckStatus.noReleaseFound,
          currentVersion: current,
          errorMessage: 'Chưa có bản phát hành nào trên GitHub Releases.',
        );
      }

      if (response.statusCode != 200) {
        return AppUpdateResult(
          status: UpdateCheckStatus.error,
          currentVersion: current,
          errorMessage:
              'Không thể kiểm tra cập nhật (HTTP ${response.statusCode}).',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final tagName = (data['tag_name'] as String?)?.trim() ?? '';
      final releaseName = (data['name'] as String?)?.trim();
      final body = (data['body'] as String?)?.trim();
      final htmlUrl = (data['html_url'] as String?)?.trim();
      final assets = (data['assets'] as List<dynamic>?) ?? const [];

      Map<String, dynamic>? apkAsset;
      for (final raw in assets) {
        if (raw is! Map<String, dynamic>) continue;
        final name = (raw['name'] as String?)?.toLowerCase() ?? '';
        if (name.endsWith('.apk')) {
          apkAsset = raw;
          if (name.contains('release') || name.contains('universal')) {
            break;
          }
        }
      }

      if (tagName.isEmpty) {
        return AppUpdateResult(
          status: UpdateCheckStatus.noReleaseFound,
          currentVersion: current,
          errorMessage: 'Bản phát hành chưa có mã phiên bản hợp lệ.',
        );
      }

      final cmp = compareVersions(
        tagName,
        current.versionName,
        currentBuildNumber: current.versionCode,
      );

      final apkUrl = apkAsset?['browser_download_url'] as String?;
      final apkName = apkAsset?['name'] as String?;
      final apkSize = apkAsset?['size'] is int ? apkAsset!['size'] as int : null;

      if (cmp > 0 && apkUrl != null && apkUrl.isNotEmpty) {
        return AppUpdateResult(
          status: UpdateCheckStatus.updateAvailable,
          currentVersion: current,
          latestVersion: tagName.replaceFirst(RegExp(r'^[vV]'), ''),
          releaseName: releaseName,
          releaseNotes: body,
          apkDownloadUrl: apkUrl,
          apkFileName: apkName ?? 'OneMoreCoin-$tagName.apk',
          apkSizeBytes: apkSize,
          apkSha256: parseSha256Digest(apkAsset?['digest']),
          releasePageUrl: htmlUrl,
        );
      }

      return AppUpdateResult(
        status: UpdateCheckStatus.upToDate,
        currentVersion: current,
        latestVersion: tagName.replaceFirst(RegExp(r'^[vV]'), ''),
        releasePageUrl: htmlUrl,
      );
    } on TimeoutException {
      return AppUpdateResult(
        status: UpdateCheckStatus.error,
        currentVersion: current,
        errorMessage: 'Kết nối máy chủ cập nhật bị quá thời gian.',
      );
    } catch (e) {
      return AppUpdateResult(
        status: UpdateCheckStatus.error,
        currentVersion: current,
        errorMessage: 'Lỗi kiểm tra cập nhật: $e',
      );
    }
  }

  /// GitHub trả về dạng `sha256:<64 ký tự hex>`.
  static String? parseSha256Digest(Object? digest) =>
      RegExp(r'^sha256:([0-9a-f]{64})$')
          .firstMatch(digest?.toString().toLowerCase() ?? '')
          ?.group(1);

  /// Ném lỗi và xoá file nếu APK thiếu, hỏng hoặc không khớp SHA-256.
  static Future<void> verifyApk(
    File file, {
    required String? expectedSha256,
    int expectedBytes = 0,
  }) async {
    String? problem;
    final length = await file.length();
    if (length < 1024 || (expectedBytes > 0 && length < expectedBytes)) {
      problem =
          'File APK tải chưa đầy đủ do kết nối bị gián đoạn. Vui lòng thử lại.';
    } else if (expectedSha256 == null) {
      problem = 'Bản phát hành không có mã kiểm SHA-256 nên không thể cài tự động.';
    } else if ((await sha256.bind(file.openRead()).first).toString() !=
        expectedSha256.toLowerCase()) {
      problem = 'File APK không khớp mã kiểm SHA-256. Vui lòng tải lại.';
    }
    if (problem == null) return;
    try {
      await file.delete();
    } catch (_) {}
    throw HttpException(problem);
  }

  static Future<String> downloadApk({
    required String downloadUrl,
    required String fileName,
    int? expectedBytes,
    required String? expectedSha256,
    void Function(int received, int total)? onProgress,
  }) async {
    Directory? baseDir;
    if (!kIsWeb && Platform.isAndroid) {
      final extDirs = await getExternalCacheDirectories();
      if (extDirs != null && extDirs.isNotEmpty) {
        baseDir = extDirs.first;
      }
    }
    baseDir ??= await getTemporaryDirectory();

    final updatesDir = Directory('${baseDir.path}/updates');
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    // Clean up old APK files before downloading the new one
    await for (final entity in updatesDir.list()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }

    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final filePath = '${updatesDir.path}/$safeName';
    final file = File(filePath);

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(downloadUrl));
      request.headers['User-Agent'] = 'OneMoreCoin-App';

      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw HttpException('Tải APK thất bại (HTTP ${response.statusCode})');
      }

      final total = (response.contentLength != null && response.contentLength! > 0)
          ? response.contentLength!
          : (expectedBytes ?? 0);
      var received = 0;

      final sink = file.openWrite();
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      await verifyApk(file,
          expectedSha256: expectedSha256, expectedBytes: total);
      return filePath;
    } finally {
      client.close();
    }
  }

  /// Triggers the Android system APK installer.
  /// Returns `'ok'` if the installer launched, or `'needs_permission'` if the
  /// user was redirected to Android settings to allow unknown app installs.
  static Future<String> installApk(String filePath) async {
    if (kIsWeb || !Platform.isAndroid) {
      throw UnsupportedError('Cài đặt APK trực tiếp chỉ hỗ trợ trên Android.');
    }
    final res = await _channel.invokeMethod<String>(
      'installApk',
      {'filePath': filePath},
    );
    return res ?? 'ok';
  }

  static bool shouldAutoCheckOnStartup() {
    if (_hasAutoCheckedThisSession || kIsWeb || !Platform.isAndroid) {
      return false;
    }
    _hasAutoCheckedThisSession = true;
    return true;
  }

  static String formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
