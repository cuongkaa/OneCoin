import 'package:flutter/material.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/services/background_sync.dart';
import 'package:onemorecoin/services/local_data.dart';
import 'package:onemorecoin/services/sync_queue.dart';
import 'package:onemorecoin/utils/theme_provider.dart';

/// Hỏi cách xử lý dữ liệu đang có trên máy trước khi vào tài khoản đám mây.
Future<LocalDataChoice> askLocalDataChoice(
    BuildContext context, LocalDataSummary summary) async {
  if (!context.mounted) return LocalDataChoice.cancel;
  final parts = [
    if (summary.transactions > 0) '${summary.transactions} giao dịch',
    if (summary.wallets > 0) '${summary.wallets} ví',
    if (summary.budgets > 0) '${summary.budgets} ngân sách',
    if (summary.loans > 0) '${summary.loans} khoản vay/nợ',
    if (summary.reminders > 0) '${summary.reminders} nhắc nhở',
  ].join(', ');
  final other = summary.ownedByOtherAccount;
  final choice = await showDialog<LocalDataChoice>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Dữ liệu đang có trên máy'),
      content: Text(other
          ? 'Máy đang giữ dữ liệu của một tài khoản khác với '
              '${summary.unsynced} thay đổi chưa đồng bộ. Nếu tiếp tục, các thay '
              'đổi đó sẽ mất.'
          : 'Máy đang có $parts chưa thuộc tài khoản này. Bạn muốn gộp vào tài '
              'khoản hay bỏ đi?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, LocalDataChoice.cancel),
          child: const Text('Huỷ'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, LocalDataChoice.discard),
          style: TextButton.styleFrom(foregroundColor: AppPalette.expense),
          child: const Text('Bỏ dữ liệu này'),
        ),
        if (!other)
          FilledButton(
            onPressed: () => Navigator.pop(ctx, LocalDataChoice.merge),
            child: const Text('Gộp vào tài khoản'),
          ),
      ],
    ),
  );
  return choice ?? LocalDataChoice.cancel;
}

/// Đăng xuất; nếu còn dữ liệu chưa lên cloud thì hỏi lại trước khi xoá.
/// Trả về true khi đã đăng xuất xong.
Future<bool> confirmAndLogout(
    BuildContext context, StorageStageProxy session) async {
  var force = false;
  while (true) {
    if (!context.mounted) return false;
    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );
    LogoutResult result;
    try {
      result = await session.logoutUser(force: force);
    } finally {
      navigator.pop();
    }
    if (result.done) return true;
    if (!context.mounted) return false;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(result.localOnly
            ? 'Dữ liệu chỉ có trên máy này'
            : 'Còn thay đổi chưa đồng bộ'),
        content: Text(result.localOnly
            ? 'Dữ liệu chưa được lưu lên đám mây. Đăng xuất sẽ xoá vĩnh viễn.'
            : 'Còn ${result.unsynced} thay đổi chưa đồng bộ lên máy chủ. '
                'Đăng xuất bây giờ sẽ mất các thay đổi này.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'force'),
            style: TextButton.styleFrom(foregroundColor: AppPalette.expense),
            child: const Text('Vẫn đăng xuất'),
          ),
          if (!result.localOnly)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'retry'),
              child: const Text('Thử lại'),
            ),
        ],
      ),
    );
    if (action == null) return false;
    force = action == 'force';
  }
}

/// Hỏi lại mật khẩu tài khoản trước khi xoá dữ liệu trên đám mây.
Future<String?> askPasswordToWipe(BuildContext context) async {
  final controller = TextEditingController();
  final password = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Xoá cả dữ liệu trên đám mây'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Ví, giao dịch, ngân sách, vay nợ và nhắc nhở sẽ bị xoá '
              'vĩnh viễn trên mọi thiết bị. Nhập mật khẩu tài khoản để xác nhận.'),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Mật khẩu'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Huỷ'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, controller.text),
          style: TextButton.styleFrom(foregroundColor: AppPalette.expense),
          child: const Text('Xoá vĩnh viễn'),
        ),
      ],
    ),
  );
  return (password == null || password.isEmpty) ? null : password;
}

/// Đồng bộ ngay; nếu có mục bị máy chủ từ chối thì cho thử lại hoặc bỏ.
Future<void> syncFromProfile(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = SyncQueue.instance.status.value.failed;
  if (failed > 0) {
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thay đổi không đồng bộ được'),
        content: Text('Máy chủ từ chối $failed thay đổi. Bạn có thể thử lại, '
            'hoặc bỏ các thay đổi này và dùng dữ liệu trên máy chủ.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            style: TextButton.styleFrom(foregroundColor: AppPalette.expense),
            child: const Text('Bỏ thay đổi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'retry'),
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
    if (action == null) return;
    if (action == 'discard') await SyncQueue.instance.discardFailed();
  }
  messenger.showSnackBar(const SnackBar(
      content: Text('Đang đồng bộ...'), duration: Duration(seconds: 1)));
  final error = await BackgroundSync.instance.syncNow();
  messenger.showSnackBar(SnackBar(content: Text(error ?? 'Đã đồng bộ xong')));
}
