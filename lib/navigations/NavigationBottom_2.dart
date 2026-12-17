import 'dart:async';
import 'package:flutter/material.dart';
import 'package:onemorecoin/model/AppNotificationModel.dart';
import 'package:onemorecoin/pages/ChatBot/ChatScreen.dart';
import 'package:onemorecoin/pages/HomeScreen.dart';
import 'package:onemorecoin/pages/MoneyToolsHubScreen.dart';
import 'package:onemorecoin/pages/Transaction.dart';
import 'package:onemorecoin/pages/Transaction/addtransaction/ReceiptScanScreen.dart';
import 'package:onemorecoin/utils/app_localizations.dart';
import 'package:onemorecoin/utils/theme_provider.dart';
import 'package:onemorecoin/widgets/ShowTransaction.dart';
import 'package:provider/provider.dart';
import 'TabNavigator.dart';

class NavigationBottom2 extends StatefulWidget {
  const NavigationBottom2({super.key});

  @override
  State<NavigationBottom2> createState() => _NavigationExampleState();
}

class _NavigationExampleState extends State<NavigationBottom2>
    with WidgetsBindingObserver {
  Timer? _timer;
  int currentPageIndex = 0;
  late PageController _pageController;
  final Key _refreshKey = UniqueKey();

  late final List<Widget> _pages = <Widget>[
    HomeScreen(
      title: 'HomeScreen',
      jumpToPage: _jumpToPage,
    ),
    const Transaction(),
    const MoneyToolsHubScreen(),
    TabNavigator(
      tabItem: 'ProfileScreen',
      navigatorKey: GlobalKey<NavigatorState>(),
    ),
  ];

  List<BottomObject> _getNavigationBarItems(BuildContext context) {
    final s = S.of(context);
    final isEn = s.languageCode == 'en';
    return [
      BottomObject(
        Icons.home_rounded,
        Icons.home_outlined,
        isEn ? 'Home' : 'Trang chủ',
      ),
      BottomObject(
        Icons.receipt_long_rounded,
        Icons.receipt_long_outlined,
        s.get('transactions') ?? 'Giao dịch',
      ),
      BottomObject(
        Icons.grid_view_rounded,
        Icons.grid_view_outlined,
        isEn ? 'Money Tools' : 'Công cụ tiền bạc',
      ),
      BottomObject(
        Icons.settings_rounded,
        Icons.settings_outlined,
        isEn ? 'Settings' : 'Cài đặt',
      ),
    ];
  }

  Widget _buildNavTab(
    BuildContext context,
    BottomObject item,
    VoidCallback onTap,
    bool isSelected,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = isDark ? const Color(0xFF6CD1DC) : AppPalette.primaryDark;
    final inactiveColor =
        isDark ? AppPalette.textSecondaryDark : AppPalette.textSecondaryLight;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppPalette.primary.withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  isSelected ? item.selectedIcon : item.icon,
                  color: isSelected ? activeColor : inactiveColor,
                  size: 22,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.8,
                  height: 1.1,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                  color: isSelected ? activeColor : inactiveColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _jumpToPage(int index) {
    setState(() {
      currentPageIndex = index;
      _pageController.jumpToPage(currentPageIndex);
    });
  }

  void _showQuickPlusMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppPalette.primarySoft,
                  child: Icon(Icons.auto_awesome_rounded,
                      color: AppPalette.primaryDark),
                ),
                title: const Text('Chat & Giọng nói với Mochi AI',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle:
                    const Text('Ghi nhiều giao dịch tự nhiên trong 1 câu'),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ChatScreen()),
                  );
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppPalette.primarySoft,
                  child: Icon(Icons.qr_code_scanner_rounded,
                      color: AppPalette.primaryDark),
                ),
                title: const Text('Quét Live VietQR / Hóa đơn OCR',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Tự động bắt mã QR & đọc biên lai giấy'),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          const ReceiptScanScreen(standaloneMode: true),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppPalette.primarySoft,
                  child: Icon(Icons.edit_note_rounded,
                      color: AppPalette.primaryDark),
                ),
                title: const Text('Nhập giao dịch thủ công',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Biểu mẫu chi tiết truyền thống'),
                onTap: () {
                  Navigator.pop(ctx);
                  ShowTransactionPage(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    currentPageIndex = 0;
    _pageController = PageController(initialPage: currentPageIndex);

    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        context.read<AppNotificationProvider>().syncNotifications();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<AppNotificationProvider>().syncNotifications();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = _getNavigationBarItems(context);

    return Scaffold(
      key: _refreshKey,
      resizeToAvoidBottomInset: false,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      // Bottom-right floating Dark-Slate '+' FAB matching ref_30!
      floatingActionButton: Tooltip(
        message: 'Thêm chi tiêu với Mochi AI • Nhấn giữ mở menu nhanh',
        child: GestureDetector(
          onLongPress: () => _showQuickPlusMenu(context),
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppPalette.fabSlate,
              boxShadow: [
                BoxShadow(
                  color: AppPalette.fabSlate.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ChatScreen()),
                  );
                },
                child: const Icon(
                  Icons.add_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        children: _pages,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? AppPalette.darkCard : Colors.white,
          border: Border(
            top: BorderSide(
              color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
              width: 0.9,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: List.generate(
                items.length,
                (i) => _buildNavTab(
                  context,
                  items[i],
                  () => _jumpToPage(i),
                  currentPageIndex == i,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BottomObject {
  final IconData selectedIcon;
  final IconData icon;
  final String label;

  BottomObject(this.selectedIcon, this.icon, this.label);
}
