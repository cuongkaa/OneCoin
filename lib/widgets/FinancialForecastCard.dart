import 'package:flutter/material.dart';
import 'package:onemorecoin/model/BudgetModel.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:onemorecoin/services/FinancialForecastService.dart';
import 'package:onemorecoin/utils/Utils.dart';
import 'package:onemorecoin/utils/theme_provider.dart';
import 'package:provider/provider.dart';

class FinancialForecastCard extends StatefulWidget {
  final VoidCallback? onSetupBudget;
  final bool zeroHorizontalMargin;

  const FinancialForecastCard({
    super.key,
    this.onSetupBudget,
    this.zeroHorizontalMargin = false,
  });

  @override
  State<FinancialForecastCard> createState() => _FinancialForecastCardState();
}

class _FinancialForecastCardState extends State<FinancialForecastCard> {
  Future<ForecastResult?>? _forecast;
  int? _revision;

  @override
  Widget build(BuildContext context) {
    final transactionsProxy = context.watch<TransactionModelProxy>();
    final budgetsProxy = context.watch<BudgetModelProxy>();
    final allTransactions = transactionsProxy.getAll();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final revision = Object.hash(
      Object.hashAll(allTransactions.map((t) =>
          Object.hash(t.id, t.amount, t.date, t.walletId, t.groupId, t.type))),
      Object.hashAll(budgetsProxy.getAll().map((b) => Object.hash(
          b.id, b.budget, b.fromDate, b.toDate, b.walletId, b.groupId))),
      DateTime.now().day,
    );
    if (_revision != revision) {
      _revision = revision;
      _forecast = FinancialForecastService.getForecast();
    }

    final outerMargin = widget.zeroHorizontalMargin
        ? EdgeInsets.zero
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 8);

    return FutureBuilder<ForecastResult?>(
      future: _forecast,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const SizedBox.shrink();
        }
        final result = snapshot.data;

        if (result == null) {
          return _buildMlInsightSummaryCard(
            context,
            allTransactions,
            isDark,
            outerMargin,
          );
        }

        final color = result.risk == RiskLevel.danger
            ? AppPalette.expense
            : result.risk == RiskLevel.warning
                ? AppPalette.warning
                : AppPalette.income;
        final label = result.risk == RiskLevel.danger
            ? 'Nguy cơ vượt ngân sách tháng'
            : result.risk == RiskLevel.warning
                ? 'Sắp chạm ngưỡng ngân sách (>80%)'
                : 'Chi tiêu an toàn trong giới hạn';

        return Container(
          margin: outerMargin,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(Icons.insights_rounded, color: color, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Dự báo ML: ${result.budgetTitle}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppPalette.aiAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      result.method == 'hybrid_ols_ewma'
                          ? 'OLS + EWMA'
                          : 'Burn Rate',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.aiAccent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Dự phóng: ${Utils.currencyFormat(result.projectedTotal)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    'Còn ${result.daysRemaining} ngày',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppPalette.textSecondaryDark
                          : AppPalette.textSecondaryLight,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Đã chi ${Utils.currencyFormat(result.currentSpent)} / ${Utils.currencyFormat(result.budgetLimit)}'
                '${result.dailyBurnRate > 0 ? ' • ${Utils.currencyFormat(result.dailyBurnRate)}/ngày' : ''}',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? AppPalette.textSecondaryDark
                      : AppPalette.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  minHeight: 7,
                  value: (result.projectedTotal / result.budgetLimit)
                      .clamp(0.0, 1.0),
                  backgroundColor:
                      isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
                  color: color,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMlInsightSummaryCard(
    BuildContext context,
    List<TransactionModel> allTransactions,
    bool isDark,
    EdgeInsetsGeometry outerMargin,
  ) {
    final now = DateTime.now();
    final monthPrefix = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final subCol =
        isDark ? AppPalette.textSecondaryDark : AppPalette.textSecondaryLight;

    double monthSpent = 0;
    int learnedSamples = 0;
    final categoryTotals = <String, double>{};

    for (final t in allTransactions) {
      if (t.type == 'expense') {
        if (t.categorySource != CategorySource.mlSuggestedIgnored) {
          learnedSamples++;
        }
        if (!t.excludeFromReport &&
            t.date != null &&
            t.date!.startsWith(monthPrefix)) {
          final amt = t.amount ?? 0;
          monthSpent += amt;
          final gName = t.group?.name ?? 'Khác';
          categoryTotals[gName] = (categoryTotals[gName] ?? 0) + amt;
        }
      }
    }

    String? topCategory;
    double topCategoryAmt = 0;
    categoryTotals.forEach((k, v) {
      if (v > topCategoryAmt) {
        topCategory = k;
        topCategoryAmt = v;
      }
    });

    final avgPerDay = now.day > 0 ? monthSpent / now.day : 0.0;

    return Container(
      margin: outerMargin,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppPalette.aiAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.psychology_rounded,
                  color: AppPalette.aiAccent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Trợ lý Phân tích & Học máy (ML)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppPalette.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Naive Bayes',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            learnedSamples > 0
                ? 'Đã học $learnedSamples giao dịch cá nhân • Nhịp chi trung bình ${Utils.currencyFormat(avgPerDay)}/ngày.'
                : 'Tự động nhận diện danh mục chi tiêu khi bạn Quét mã QR hóa đơn hoặc nhập ghi chú.',
            style: TextStyle(fontSize: 12.5, height: 1.4, color: subCol),
          ),
          if (topCategory != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppPalette.aiAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Chi nhiều nhất tháng này: $topCategory (${Utils.currencyFormat(topCategoryAmt)})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppPalette.aiAccent,
                ),
              ),
            ),
          ],
          if (widget.onSetupBudget != null) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: widget.onSetupBudget,
              borderRadius: BorderRadius.circular(8),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.trending_up_rounded,
                      size: 16,
                      color: AppPalette.primary,
                    ),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Thiết lập ngân sách để bật Dự báo Hồi quy cuối tháng',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppPalette.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
