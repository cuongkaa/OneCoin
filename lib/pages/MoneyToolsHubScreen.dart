import 'package:flutter/material.dart';
import 'package:onemorecoin/model/BudgetModel.dart';
import 'package:onemorecoin/model/LoanModel.dart';
import 'package:onemorecoin/model/ReminderModel.dart';
import 'package:onemorecoin/pages/BudgetScreen.dart';
import 'package:onemorecoin/pages/ExportBackupScreen.dart';
import 'package:onemorecoin/pages/Loan/LoanListScreen.dart';
import 'package:onemorecoin/pages/Reminders/RemindersScreen.dart';
import 'package:onemorecoin/pages/Transaction/addtransaction/ReceiptScanScreen.dart';
import 'package:onemorecoin/utils/Utils.dart';
import 'package:onemorecoin/utils/theme_provider.dart';
import 'package:onemorecoin/widgets/FinancialForecastCard.dart';
import 'package:onemorecoin/widgets/HomeReportWidget.dart';
import 'package:onemorecoin/widgets/ShowReportForPeriod.dart';
import 'package:provider/provider.dart';

class MoneyToolsHubScreen extends StatelessWidget {
  const MoneyToolsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final budgetCount = context.watch<BudgetModelProxy>().getAll().length;
    final loanProvider = context.watch<LoanProvider>();
    final reminderProvider = context.watch<ReminderProvider>();

    final totalBorrowed = loanProvider.getTotalBorrowed();
    final totalLent = loanProvider.getTotalLent();
    final unpaidReminders = reminderProvider.reminders
        .where((r) => r.isPaid == 0)
        .length;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Công cụ tiền bạc'),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          // ── 1. FEATURED HERO BANNER: LIVE VIETQR + SPATIAL OCR + ML ──
          InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ReceiptScanScreen(standaloneMode: true),
                ),
              );
            },
            borderRadius: BorderRadius.circular(24),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF3E5C6B), Color(0xFF3E9FA9), Color(0xFF5BC0CB)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Quét Live VietQR & Hóa đơn OCR',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Tự động bắt mã QR EMVCo CRC-16, đọc biên lai không gian 2D và phân loại ML 3 tầng.',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ── 2. GRID OF CORE FINANCIAL TOOLS ──
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.24,
            children: [
              _buildToolCard(
                context: context,
                isDark: isDark,
                icon: Icons.pie_chart_rounded,
                iconColor: AppPalette.primaryDark,
                title: 'Ngân sách',
                subtitle: '$budgetCount hạn mức đang theo dõi',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Ngân sách chi tiêu')),
                        body: const BudgetScreen(title: 'BudgetScreen'),
                      ),
                    ),
                  );
                },
              ),
              _buildToolCard(
                context: context,
                isDark: isDark,
                icon: Icons.handshake_rounded,
                iconColor: const Color(0xFFF59E0B),
                title: 'Sổ nợ & Cho vay',
                subtitle:
                    'Vay: ${Utils.currencyFormat(totalBorrowed)}\nCho vay: ${Utils.currencyFormat(totalLent)}',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LoanListScreen()),
                  );
                },
              ),
              _buildToolCard(
                context: context,
                isDark: isDark,
                icon: Icons.event_repeat_rounded,
                iconColor: const Color(0xFF8B5CF6),
                title: 'Định kỳ & Nhắc hẹn',
                subtitle: '$unpaidReminders lịch thanh toán sắp tới',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const RemindersScreen()),
                  );
                },
              ),
              _buildToolCard(
                context: context,
                isDark: isDark,
                icon: Icons.cloud_sync_rounded,
                iconColor: AppPalette.income,
                title: 'Sao lưu & Xuất CSV',
                subtitle: 'Đồng bộ đám mây & trích xuất Excel',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const ExportBackupScreen()),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 22),

          // ── 3. ANALYTICS & ML FORECAST HUB ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Phân tích sâu & Dự báo Học máy',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => ShowReportForPeriod(context),
                child: const Text(
                  'Báo cáo kỳ hạn',
                  style: TextStyle(
                    color: AppPalette.primaryDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FinancialForecastCard(
            zeroHorizontalMargin: true,
            onSetupBudget: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Ngân sách chi tiêu')),
                    body: const BudgetScreen(title: 'BudgetScreen'),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          const HomeReportWidget(zeroHorizontalMargin: true),
        ],
      ),
    );
  }

  Widget _buildToolCard({
    required BuildContext context,
    required bool isDark,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: isDark ? AppPalette.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.25,
                    color: isDark
                        ? AppPalette.textSecondaryDark
                        : AppPalette.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
