import 'package:flutter/material.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/utils/app_localizations.dart';
import 'package:onemorecoin/widgets/PinDialog.dart';
import 'package:provider/provider.dart';

/// Che ứng dụng bằng màn hình PIN khi quay lại sau một lúc ở nền.
/// Màn hình đang mở bên dưới được giữ nguyên.
///
/// Phải bọc NGOÀI [MaterialApp] để nhận nút Back trước Navigator; phần che được
/// gắn qua `MaterialApp.builder` để có theme và ngôn ngữ.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.builder,
    this.now = DateTime.now,
  });

  final Widget Function(BuildContext context, TransitionBuilder lock) builder;
  final DateTime Function() now;

  /// Rời app ngắn hơn mức này (chọn ảnh, xem thông báo) thì không hỏi lại.
  static const Duration grace = Duration(seconds: 30);

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final ValueNotifier<bool> _locked = ValueNotifier(false);
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _locked.dispose();
    super.dispose();
  }

  /// Đang khoá thì nuốt nút Back, không để đóng màn hình bên dưới.
  @override
  Future<bool> didPopRoute() async => _locked.value;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _leftAt ??= widget.now();
    } else if (state == AppLifecycleState.resumed) {
      final leftAt = _leftAt;
      _leftAt = null;
      if (leftAt != null &&
          widget.now().difference(leftAt) >= AppLockGate.grace) {
        _lockIfNeeded();
      }
    }
  }

  Future<void> _lockIfNeeded() async {
    final storage = context.read<StorageStageProxy>();
    if (_locked.value || storage.awaitingPin || !storage.isLogin) return;
    if (!await storage.hasPin() || !mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _locked.value = true;
  }

  Widget _lock(BuildContext context, Widget? child) {
    return ValueListenableBuilder<bool>(
      valueListenable: _locked,
      child: child,
      builder: (context, locked, child) {
        final storage = context.read<StorageStageProxy>();
        final key = storage.activePinKey;
        return Stack(
          children: [
            ExcludeFocus(
              excluding: locked,
              child: ExcludeSemantics(excluding: locked, child: child!),
            ),
            if (locked)
              Positioned.fill(
                child: PinDialog(
                  title:
                      S.of(context).get('enter_pin') ?? 'Nhập mã PIN mở khóa',
                  canCancel: false,
                  onVerify: (pin) => storage.verifyPin(key, pin),
                  getLockSeconds: () => storage.getPinLockRemainingSeconds(key),
                  onVerified: () => _locked.value = false,
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _lock);
}
