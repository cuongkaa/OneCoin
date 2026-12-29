import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:onemorecoin/utils/money_input.dart';
import 'package:onemorecoin/model/AppNotificationModel.dart';
import 'package:onemorecoin/model/GroupModel.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/pages/ChatBot/ChatScreen.dart';
import 'package:onemorecoin/pages/Gamification/MilestonesScreen.dart';
import 'package:onemorecoin/pages/Gamification/SavingsIslandScreen.dart';
import 'package:onemorecoin/pages/Notification/NotificationListScreen.dart';
import 'package:onemorecoin/pages/Transaction/addtransaction/ReceiptScanScreen.dart';
import 'package:onemorecoin/services/StreakGamificationService.dart';
import 'package:onemorecoin/utils/Utils.dart';
import 'package:onemorecoin/utils/ai_persona_provider.dart';
import 'package:onemorecoin/utils/app_localizations.dart';
import 'package:onemorecoin/utils/currency_provider.dart';
import 'package:onemorecoin/utils/theme_provider.dart';
import 'package:onemorecoin/widgets/AiMascotWidget.dart';
import 'package:onemorecoin/widgets/AppUpdateDialog.dart';
import 'package:onemorecoin/widgets/FinancialForecastCard.dart';
import 'package:provider/provider.dart';

enum HomePeriodScope { day, week, month, year }

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.title,
    this.jumpToPage,
  });

  final String title;
  final dynamic jumpToPage;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  bool _showAmount = true;
  HomePeriodScope _periodScope = HomePeriodScope.month;
  DateTime _anchorDate = DateTime.now();
  String _breakdownType = 'expense'; // 'expense' | 'income'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateDialog.checkSilentlyOnStartup(context);
      }
    });
  }

  DateTimeRange _currentRange() {
    final d = _anchorDate;
    switch (_periodScope) {
      case HomePeriodScope.day:
        final start = DateTime(d.year, d.month, d.day);
        return DateTimeRange(
          start: start,
          end: DateTime(d.year, d.month, d.day, 23, 59, 59, 999),
        );
      case HomePeriodScope.week:
        final monday = DateTime(d.year, d.month, d.day)
            .subtract(Duration(days: d.weekday - 1));
        final sunday = monday.add(const Duration(
            days: 6, hours: 23, minutes: 59, seconds: 59));
        return DateTimeRange(start: monday, end: sunday);
      case HomePeriodScope.month:
        final start = DateTime(d.year, d.month, 1);
        final end = DateTime(d.year, d.month + 1, 0, 23, 59, 59, 999);
        return DateTimeRange(start: start, end: end);
      case HomePeriodScope.year:
        final start = DateTime(d.year, 1, 1);
        final end = DateTime(d.year, 12, 31, 23, 59, 59, 999);
        return DateTimeRange(start: start, end: end);
    }
  }

  void _shiftPeriod(int delta) {
    setState(() {
      switch (_periodScope) {
        case HomePeriodScope.day:
          _anchorDate = _anchorDate.add(Duration(days: delta));
          break;
        case HomePeriodScope.week:
          _anchorDate = _anchorDate.add(Duration(days: 7 * delta));
          break;
        case HomePeriodScope.month:
          _anchorDate =
              DateTime(_anchorDate.year, _anchorDate.month + delta, 1);
          break;
        case HomePeriodScope.year:
          _anchorDate = DateTime(_anchorDate.year + delta, 1, 1);
          break;
      }
    });
  }

  String _scopeLabel() {
    switch (_periodScope) {
      case HomePeriodScope.day:
        return 'Theo ngày';
      case HomePeriodScope.week:
        return 'Theo tuần';
      case HomePeriodScope.month:
        return 'Theo tháng';
      case HomePeriodScope.year:
        return 'Theo năm';
    }
  }

  String _periodLabel(DateTimeRange range) {
    switch (_periodScope) {
      case HomePeriodScope.day:
        return DateFormat('dd/MM/yyyy').format(range.start);
      case HomePeriodScope.week:
        return '${DateFormat('dd/MM').format(range.start)} - ${DateFormat('dd/MM').format(range.end)}';
      case HomePeriodScope.month:
        return 'tháng ${range.start.month} năm ${range.start.year}';
      case HomePeriodScope.year:
        return 'năm ${range.start.year}';
    }
  }

  Future<void> _showCreateOrEditWalletModal({WalletModel? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final balCtrl = TextEditingController(
      text: existing != null
          ? amountToInput(existing.balance ?? 0)
          : '',
    );

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            20,
            22,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                existing == null ? 'Tạo ví mới' : 'Chỉnh sửa ví',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tên ví (vd: Chi Tiêu Hàng Ngày, Tiết Kiệm)',
                  prefixIcon: Icon(Icons.account_balance_wallet_rounded,
                      color: AppPalette.primary),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: balCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Số dư hiện tại',
                  suffixText: CurrencyProvider.currentCurrency,
                  prefixIcon: const Icon(Icons.payments_outlined,
                      color: AppPalette.income),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  if (existing != null &&
                      context.read<WalletModelProxy>().getAll().length > 1) ...[
                    OutlinedButton(
                      onPressed: () async {
                        final walletProxy = context.read<WalletModelProxy>();
                        final txProxy = context.read<TransactionModelProxy>();
                        await walletProxy.delete(existing);
                        txProxy.walletModel =
                            WalletModel(0, name: null, currency: 'VND');
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppPalette.expense,
                        side: const BorderSide(color: AppPalette.expense),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: const Text('Xóa ví'),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final name = nameCtrl.text.trim();
                        if (name.isEmpty) return;
                        final bal = amountFromInput(balCtrl.text,
                            original: existing?.balance);
                        final walletProxy = context.read<WalletModelProxy>();
                        final txProxy = context.read<TransactionModelProxy>();

                        if (existing == null) {
                          final created = WalletModel(
                            walletProxy.getId(),
                            name: name,
                            icon: 'assets/images/icon_wallet_primary.png',
                            balance: bal,
                            currency: CurrencyProvider.currentCurrency,
                            isReport: true,
                          );
                          await walletProxy.add(created);
                          txProxy.walletModel = created;
                        } else {
                          existing.name = name;
                          existing.balance = bal;
                          await walletProxy.update(existing);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppPalette.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: const Text(
                        'Lưu ví',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    context.watch<CurrencyProvider>();
    final s = S.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final txProxy = context.watch<TransactionModelProxy>();
    final walletProxy = context.watch<WalletModelProxy>();
    final groupProxy = context.watch<GroupModelProxy>();
    final personaProv = context.watch<AiPersonaProvider>();
    final currentUser = context.watch<StorageStageProxy>().getCurrentUser();

    final wallets = walletProxy.getAll();
    final totalBalance = wallets
        .where((w) => w.isReport)
        .fold<double>(0.0, (sum, w) => sum + (w.balance ?? 0.0));
    final selectedWalletId = txProxy.walletModel.id;

    final allTransactions = txProxy.getAll();
    final streakStats =
        StreakGamificationService.computeFromTransactions(allTransactions);

    final scopedTransactions = selectedWalletId == 0
        ? allTransactions
        : txProxy.getTransactionByWalletId(selectedWalletId);

    final range = _currentRange();
    final startMs = range.start.millisecondsSinceEpoch;
    final endMs = range.end.millisecondsSinceEpoch;

    double periodIncome = 0;
    double periodExpense = 0;
    final periodTxList = <TransactionModel>[];

    for (final t in scopedTransactions) {
      final ms = t.dateEpochMs;
      if (ms >= startMs && ms <= endMs) {
        periodTxList.add(t);
        if (t.excludeFromReport) continue;
        final amt = t.amount ?? 0.0;
        if (t.type == 'income') {
          periodIncome += amt;
        } else if (t.type == 'expense') {
          periodExpense += amt;
        }
      }
    }

    final netChange = periodIncome - periodExpense;
    final displayName =
        (currentUser?['name'] ?? currentUser?['username'] ?? 'Bạn').toString();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: [
            // ── 1. TOP ROW: MILESTONES PILL • SAVINGS ISLAND PILL • BELL (ref_30) ──
            _buildTopGamificationBar(
              context: context,
              streakDays: streakStats.currentStreak,
              isDark: isDark,
              s: s,
            ),
            const SizedBox(height: 16),

            // ── 2. MOCHI AI MASCOT + DYNAMIC PERSONA SPEECH BUBBLE (ref_30) ──
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AiMascotWidget(
                  persona: personaProv.persona,
                  size: 86,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ChatScreen()),
                    );
                  },
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MascotSpeechBubble(
                    greetingTitle: 'Chào $displayName 👋',
                    message: personaProv.buildHomeGreetingTip(
                      periodIncome: periodIncome,
                      periodExpense: periodExpense,
                      streakDays: streakStats.currentStreak,
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ChatScreen()),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ── 3. HORIZONTAL WALLET CARDS STRIP + "+ VÍ MỚI" (ref_30) ──
            _buildHorizontalWalletStrip(
              wallets: wallets,
              selectedWalletId: selectedWalletId,
              totalBalance: totalBalance,
              txProxy: txProxy,
              isDark: isDark,
            ),
            const SizedBox(height: 16),

            // ── 4. DUAL PERIOD SELECTOR PILLS (ref_30) ──
            _buildPeriodSelectorsRow(range, isDark),
            const SizedBox(height: 14),

            // ── 5. HERO NET CHANGE CARD ("Thay đổi ròng" — ref_30) ──
            _buildNetChangeHeroCard(
              netChange: netChange,
              periodExpense: periodExpense,
              periodIncome: periodIncome,
              isDark: isDark,
            ),
            const SizedBox(height: 18),

            // ── 6. CATEGORY BREAKDOWN TOGGLE PILLS & LIST (ref_30) ──
            _buildCategoryBreakdownSection(
              periodTxList: periodTxList,
              groupProxy: groupProxy,
              totalExpense: periodExpense,
              totalIncome: periodIncome,
              isDark: isDark,
            ),
            const SizedBox(height: 20),

            // ── 7. COMPACT ML FORECAST INSIGHT (OLS + EWMA) ──
            FinancialForecastCard(
              zeroHorizontalMargin: true,
              onSetupBudget: () => widget.jumpToPage?.call(2),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopGamificationBar({
    required BuildContext context,
    required int streakDays,
    required bool isDark,
    required S s,
  }) {
    return Row(
      children: [
        // Gold Milestones Pill
        Expanded(
          child: InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MilestonesScreen()),
              );
            },
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                gradient: isDark
                    ? null
                    : const LinearGradient(
                        colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
                      ),
                color: isDark ? AppPalette.darkCard : null,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('🏆', style: TextStyle(fontSize: 15)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Những cột mốc • 🔥$streakDays',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Aqua Savings Island Pill
        Expanded(
          child: InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SavingsIslandScreen()),
              );
            },
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                gradient: isDark
                    ? null
                    : const LinearGradient(
                        colors: [Color(0xFFECFAFB), Color(0xFFDDF4F6)],
                      ),
                color: isDark ? AppPalette.darkCard : null,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('🏝️', style: TextStyle(fontSize: 15)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Đảo tiết kiệm',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? const Color(0xFF6CD1DC)
                            : AppPalette.primaryDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Compact Notification Bell
        Stack(
          alignment: Alignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                color: isDark ? AppPalette.darkCard : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
                ),
              ),
              child: IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: s.get('notifications') ?? 'Thông báo',
                icon: const Icon(Icons.notifications_none_rounded, size: 20),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationListScreen(),
                    ),
                  );
                },
              ),
            ),
            Consumer<AppNotificationProvider>(
              builder: (context, provider, _) {
                if (provider.unreadCount == 0) return const SizedBox.shrink();
                return Positioned(
                  right: 2,
                  top: 2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
                    decoration: BoxDecoration(
                      color: AppPalette.expense,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      provider.unreadCount > 99
                          ? '99+'
                          : '${provider.unreadCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHorizontalWalletStrip({
    required List<WalletModel> wallets,
    required int selectedWalletId,
    required double totalBalance,
    required TransactionModelProxy txProxy,
    required bool isDark,
  }) {
    return SizedBox(
      height: 92,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          // Individual Wallets first (matching ref_30 "Chi Tiêu Hàng Ngày")
          ...wallets.map((w) {
            final isSelected = selectedWalletId == w.id;
            return _buildWalletCardItem(
              title: Utils.translateWalletName(context, w.name),
              balance: w.balance ?? 0.0,
              isSelected: isSelected,
              isDark: isDark,
              onTap: () => txProxy.walletModel = w,
              onEdit: () => _showCreateOrEditWalletModal(existing: w),
            );
          }),

          // "Tất cả các ví" summary card
          if (wallets.length > 1)
            _buildWalletCardItem(
              title: 'Tất cả các ví',
              balance: totalBalance,
              isSelected: selectedWalletId == 0,
              isDark: isDark,
              onTap: () => txProxy.walletModel =
                  WalletModel(0, name: null, currency: 'VND'),
              onEdit: null,
            ),

          // "+ Ví mới" card (ref_30)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              onTap: () => _showCreateOrEditWalletModal(),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 122,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? AppPalette.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color:
                        isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
                    style: BorderStyle.solid,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: AppPalette.primarySoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        size: 20,
                        color: AppPalette.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Ví mới',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWalletCardItem({
    required String title,
    required double balance,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
    required VoidCallback? onEdit,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 205,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark
                    ? AppPalette.primary.withValues(alpha: 0.20)
                    : AppPalette.primarySoft)
                : (isDark ? AppPalette.darkCard : Colors.white),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected
                  ? AppPalette.primary
                  : (isDark ? AppPalette.darkBorder : AppPalette.lightBorder),
              width: isSelected ? 1.6 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_rounded,
                    size: 16,
                    color: AppPalette.primaryDark,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (onEdit != null)
                    GestureDetector(
                      onTap: onEdit,
                      child: const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 15.5,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _showAmount ? Utils.currencyFormat(balance) : '•••••••',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _showAmount = !_showAmount),
                    child: Icon(
                      _showAmount
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 16,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPeriodSelectorsRow(DateTimeRange range, bool isDark) {
    return Row(
      children: [
        // Scope dropdown pill (Ngày / Tuần / Tháng / Năm)
        PopupMenuButton<HomePeriodScope>(
          onSelected: (scope) {
            setState(() {
              _periodScope = scope;
              _anchorDate = DateTime.now();
            });
          },
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          itemBuilder: (_) => const [
            PopupMenuItem(value: HomePeriodScope.day, child: Text('Theo ngày')),
            PopupMenuItem(
                value: HomePeriodScope.week, child: Text('Theo tuần')),
            PopupMenuItem(
                value: HomePeriodScope.month, child: Text('Theo tháng')),
            PopupMenuItem(value: HomePeriodScope.year, child: Text('Theo năm')),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.calendar_today_rounded,
                    size: 15, color: AppPalette.primaryDark),
                const SizedBox(width: 6),
                Text(
                  _scopeLabel(),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 17),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Specific Period Navigator Pill (< tháng 11 năm 2026 >)
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: () => _shiftPeriod(-1),
                  borderRadius: BorderRadius.circular(14),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.chevron_left_rounded, size: 20),
                  ),
                ),
                Flexible(
                  child: Text(
                    _periodLabel(range),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => _shiftPeriod(1),
                  borderRadius: BorderRadius.circular(14),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.chevron_right_rounded, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNetChangeHeroCard({
    required double netChange,
    required double periodExpense,
    required double periodIncome,
    required bool isDark,
  }) {
    final sign = netChange > 0 ? '+' : '';
    final netColor = netChange >= 0 ? AppPalette.income : AppPalette.expense;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                colors: [Color(0xFF172A3A), Color(0xFF162332)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : const LinearGradient(
                colors: [Color(0xFFECFAFB), Color(0xFFDDF4F6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
        ),
      ),
      child: Column(
        children: [
          Text(
            'Thay đổi ròng',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppPalette.textSecondaryDark
                  : AppPalette.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _showAmount
                  ? '$sign${Utils.currencyFormat(netChange)}'
                  : '••••••••',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: netColor,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              // Sub-card: Chi phí ▼
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark ? AppPalette.darkBg : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Text(
                            'Chi phí',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.expense,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(Icons.arrow_drop_down_rounded,
                              color: AppPalette.expense, size: 20),
                        ],
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _showAmount
                              ? Utils.currencyFormat(periodExpense)
                              : '••••••',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Sub-card: Thu nhập ▲
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark ? AppPalette.darkBg : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Text(
                            'Thu nhập',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.income,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(Icons.arrow_drop_up_rounded,
                              color: AppPalette.income, size: 20),
                        ],
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _showAmount
                              ? Utils.currencyFormat(periodIncome)
                              : '••••••',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBreakdownSection({
    required List<TransactionModel> periodTxList,
    required GroupModelProxy groupProxy,
    required double totalExpense,
    required double totalIncome,
    required bool isDark,
  }) {
    final filtered =
        periodTxList.where((t) => t.type == _breakdownType).toList();
    final denominator =
        _breakdownType == 'expense' ? totalExpense : totalIncome;

    // Group by category
    final totalsByGroup = <int, double>{};
    final countsByGroup = <int, int>{};
    for (final tx in filtered) {
      totalsByGroup[tx.groupId] =
          (totalsByGroup[tx.groupId] ?? 0.0) + (tx.amount ?? 0.0);
      countsByGroup[tx.groupId] = (countsByGroup[tx.groupId] ?? 0) + 1;
    }

    final sortedEntries = totalsByGroup.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Toggle Pills: Chi phí | Thu nhập (ref_30)
        Row(
          children: [
            _buildTypeTogglePill(
              label: 'Chi phí',
              selected: _breakdownType == 'expense',
              onTap: () => setState(() => _breakdownType = 'expense'),
              isDark: isDark,
            ),
            const SizedBox(width: 10),
            _buildTypeTogglePill(
              label: 'Thu nhập',
              selected: _breakdownType == 'income',
              onTap: () => setState(() => _breakdownType = 'income'),
              isDark: isDark,
            ),
            const Spacer(),
            TextButton(
              onPressed: () => widget.jumpToPage?.call(1),
              child: const Text(
                'Tất cả giao dịch',
                style: TextStyle(
                  color: AppPalette.primaryDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (sortedEntries.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
              ),
            ),
            child: Column(
              children: [
                Text(
                  _breakdownType == 'expense'
                      ? 'Chưa có chi phí nào trong kỳ này ✨'
                      : 'Chưa có thu nhập nào trong kỳ này ✨',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Bấm nút + hoặc quét mã VietQR / Hóa đơn để Mochi tự động ghi sổ nhé!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark
                        ? AppPalette.textSecondaryDark
                        : AppPalette.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const ChatScreen()),
                        );
                      },
                      icon: const Icon(Icons.chat_bubble_outline_rounded,
                          size: 17),
                      label: const Text('Chat với Mochi'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppPalette.primaryDark,
                        side: const BorderSide(color: AppPalette.mintBorder),
                        shape: const StadiumBorder(),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                const ReceiptScanScreen(standaloneMode: true),
                          ),
                        );
                      },
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                      label: const Text('Quét QR / Hóa đơn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppPalette.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
              ),
            ),
            child: Column(
              children: sortedEntries.map((entry) {
                final group = groupProxy.getById(entry.key);
                final pct =
                    denominator > 0 ? (entry.value / denominator).clamp(0.0, 1.0) : 0.0;
                final count = countsByGroup[entry.key] ?? 1;
                final iconCode = int.tryParse(group.icon ?? '');
                final barColor = _breakdownType == 'expense'
                    ? AppPalette.expense
                    : AppPalette.income;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: barColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              iconCode != null
                                  ? IconData(iconCode,
                                      fontFamily: 'MaterialIcons')
                                  : Icons.category_rounded,
                              size: 20,
                              color: barColor,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  Utils.translateGroupName(context, group.name),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  '$count giao dịch • ${(pct * 100).toStringAsFixed(0)}%',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            _showAmount
                                ? Utils.currencyFormat(entry.value)
                                : '••••••',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: barColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 6,
                          backgroundColor: barColor.withValues(alpha: 0.10),
                          valueColor: AlwaysStoppedAnimation<Color>(barColor),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildTypeTogglePill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? AppPalette.primary
              : (isDark ? AppPalette.darkCard : Colors.white),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected
                ? AppPalette.primary
                : (isDark ? AppPalette.darkBorder : AppPalette.lightBorder),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected
                ? Colors.white
                : (isDark
                    ? AppPalette.textSecondaryDark
                    : AppPalette.textSecondaryLight),
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
          ),
        ),
      ),
    );
  }
}
