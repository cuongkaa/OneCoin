import 'package:flutter/material.dart';
import 'package:onemorecoin/services/AppUpdateService.dart';
import 'package:onemorecoin/utils/theme_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class AppUpdateDialog extends StatefulWidget {
  final AppUpdateResult updateResult;

  const AppUpdateDialog({
    super.key,
    required this.updateResult,
  });

  /// Silent check once on app startup; shows dialog only when a newer APK exists.
  static Future<void> checkSilentlyOnStartup(BuildContext context) async {
    if (!AppUpdateService.shouldAutoCheckOnStartup()) return;
    final result = await AppUpdateService.checkForUpdate();
    if (!context.mounted) return;
    if (result.hasUpdate) {
      await showDialog(
        context: context,
        barrierDismissible: true,
        builder: (_) => AppUpdateDialog(updateResult: result),
      );
    }
  }

  /// Manual check triggered from Settings ("Kiểm tra cập nhật").
  static Future<void> checkManually(BuildContext context) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(22)),
          ),
          content: Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: AppPalette.primary,
                ),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Đang kiểm tra phiên bản mới...',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final result = await AppUpdateService.checkForUpdate();
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();

    if (result.hasUpdate) {
      await showDialog(
        context: context,
        barrierDismissible: true,
        builder: (_) => AppUpdateDialog(updateResult: result),
      );
      return;
    }

    final String message;
    final Color bgColor;
    switch (result.status) {
      case UpdateCheckStatus.upToDate:
        message =
            'Bạn đang dùng phiên bản mới nhất (v${result.currentVersion.versionName}).';
        bgColor = AppPalette.income;
        break;
      case UpdateCheckStatus.noReleaseFound:
        message =
            result.errorMessage ?? 'Chưa có bản phát hành nào trên GitHub.';
        bgColor = AppPalette.fabSlate;
        break;
      case UpdateCheckStatus.error:
      case UpdateCheckStatus.updateAvailable:
        message = result.errorMessage ?? 'Không thể kiểm tra cập nhật lúc này.';
        bgColor = AppPalette.expense;
        break;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: bgColor,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _isDownloading = false;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedApkPath;
  String? _statusMessage;
  bool _isError = false;

  Future<void> _startDownloadAndInstall() async {
    final url = widget.updateResult.apkDownloadUrl;
    if (url == null || url.isEmpty) return;

    setState(() {
      _isDownloading = true;
      _receivedBytes = 0;
      _totalBytes = widget.updateResult.apkSizeBytes ?? 0;
      _statusMessage = 'Đang tải bản cập nhật...';
      _isError = false;
    });

    try {
      final path = await AppUpdateService.downloadApk(
        downloadUrl: url,
        fileName: widget.updateResult.apkFileName ?? 'OneMoreCoin-update.apk',
        expectedBytes: widget.updateResult.apkSizeBytes,
        expectedSha256: widget.updateResult.apkSha256,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            if (total > 0) _totalBytes = total;
          });
        },
      );

      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _downloadedApkPath = path;
      });

      await _triggerInstall(path);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _isError = true;
        _statusMessage = 'Tải thất bại: $e';
      });
    }
  }

  Future<void> _triggerInstall(String apkPath) async {
    try {
      final result = await AppUpdateService.installApk(apkPath);
      if (!mounted) return;
      if (result == 'needs_permission') {
        setState(() {
          _isError = false;
          _statusMessage =
              'Hãy bật "Cho phép từ nguồn này" trong Cài đặt Android, rồi quay lại bấm "Cài đặt ngay".';
        });
      } else {
        setState(() {
          _isError = false;
          _statusMessage = 'Đã mở trình cài đặt bản cập nhật.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _statusMessage = 'Không thể mở trình cài đặt: $e';
      });
    }
  }

  Future<void> _openReleasePage() async {
    final pageUrl = widget.updateResult.releasePageUrl;
    if (pageUrl == null || pageUrl.isEmpty) return;
    final uri = Uri.tryParse(pageUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.updateResult;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final progress = (_totalBytes > 0)
        ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0)
        : null;
    final sizeLabel = AppUpdateService.formatBytes(info.apkSizeBytes);

    return PopScope(
      canPop: !_isDownloading,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
        contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
        title: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppPalette.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.system_update_rounded,
                color: AppPalette.primaryDark,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Có bản cập nhật mới!',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'v${info.currentVersion.versionName} → v${info.latestVersion ?? ''}'
                    '${sizeLabel.isNotEmpty ? ' • $sizeLabel' : ''}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppPalette.primaryDark,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (info.releaseNotes != null && info.releaseNotes!.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 160),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? AppPalette.darkBg : const Color(0xFFF4F9F9),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color:
                        isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
                  ),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    info.releaseNotes!,
                    style: const TextStyle(fontSize: 13, height: 1.4),
                  ),
                ),
              ),
            if (_isDownloading) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: AppPalette.primarySoft,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(AppPalette.primary),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _totalBytes > 0
                        ? '${AppUpdateService.formatBytes(_receivedBytes)} / ${AppUpdateService.formatBytes(_totalBytes)}'
                        : AppUpdateService.formatBytes(_receivedBytes),
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  if (progress != null)
                    Text(
                      '${(progress * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppPalette.primaryDark,
                      ),
                    ),
                ],
              ),
            ],
            if (_statusMessage != null && !_isDownloading) ...[
              const SizedBox(height: 12),
              Text(
                _statusMessage!,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _isError ? AppPalette.expense : AppPalette.primaryDark,
                ),
              ),
            ],
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        actions: [
          if (!_isDownloading)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Để sau'),
            ),
          if (!_isDownloading && _isError && info.releasePageUrl != null)
            TextButton(
              onPressed: _openReleasePage,
              child: const Text('Mở trình duyệt'),
            ),
          if (!_isDownloading && _downloadedApkPath != null)
            ElevatedButton.icon(
              onPressed: () => _triggerInstall(_downloadedApkPath!),
              icon: const Icon(Icons.install_mobile_rounded, size: 18),
              label: const Text('Cài đặt ngay'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.primary,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
            )
          else if (!_isDownloading)
            ElevatedButton.icon(
              onPressed: _startDownloadAndInstall,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(_isError ? 'Thử lại' : 'Cập nhật ngay'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.primary,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
            ),
        ],
      ),
    );
  }
}
