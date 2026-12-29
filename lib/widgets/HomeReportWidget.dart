import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:onemorecoin/model/GroupModel.dart';
import 'package:onemorecoin/utils/app_localizations.dart';
import 'package:onemorecoin/utils/currency_provider.dart';
import 'package:onemorecoin/utils/theme_provider.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../Objects/ShowType.dart';
import '../Objects/TabTransaction.dart';
import '../model/TransactionModel.dart';
import '../utils/MyDateUtils.dart';
import '../utils/Utils.dart';
import '../widgets/CustomIcon.dart';

class HomeReportWidget extends StatefulWidget {
  final bool zeroHorizontalMargin;

  const HomeReportWidget({
    super.key,
    this.zeroHorizontalMargin = false,
  });

  @override
  State<HomeReportWidget> createState() => _HomeReportWidgetState();
}

class _HomeReportWidgetState extends State<HomeReportWidget> {
  int chartType = 0; // 0: Tuần, 1: Tháng
  List<TabTransaction> listTab = [];
  int totalTab = 20;
  double totalSpent = 0;
  List<ChartData> chartData = [];
  Map<GroupModel, double> mostGroupExpense = {};
  int limitMostGroupExpense = 3;
  double percent = 0;
  List<TransactionModel> transactions = [];
  int? _cachedRevision;

  @override
  void initState() {
    super.initState();
    final ls = Utils.getListTabShowTypeTransaction(ShowType.week, totalTab);
    listTab = [ls[ls.length - 3], ls[ls.length - 2]];
  }

  void _generateListTab(int index) {
    if (index == chartType) return;
    final ls = Utils.getListTabShowTypeTransaction(
      index == 0 ? ShowType.week : ShowType.month,
      totalTab,
    );
    setState(() {
      chartType = index;
      listTab = [ls[ls.length - 3], ls[ls.length - 2]];
    });
  }

  List<ChartData> _generateChartData(List<TransactionModel> transactions) {
    mostGroupExpense = {};
    for (final item in listTab) {
      item.transactions.clear();
    }
    for (final tran in transactions) {
      final dt = tran.parsedDate;
      if (dt == null) continue;
      for (final tab in listTab) {
        if (tab.isAll) {
          tab.transactions.add(tran);
          break;
        }
        if (tab.isFuture) {
          if (MyDateUtils.isAfter(dt, tab.from)) {
            tab.transactions.add(tran);
            break;
          }
        } else {
          if (MyDateUtils.isBetween(dt, tab.from, tab.to)) {
            tab.transactions.add(tran);
            break;
          }
        }
      }
    }

    final result = <ChartData>[];
    for (final tab in listTab) {
      double expense = 0;
      double income = 0;
      for (final item in tab.transactions) {
        if (item.type == 'expense') {
          expense += item.amount ?? 0;
        } else {
          income += item.amount ?? 0;
        }
      }
      if (CurrencyProvider.currentCurrency == 'USD') {
        result.add(ChartData(
          Utils.translateTabName(context, tab.name),
          expense / CurrencyProvider.usdToVnd,
          income / CurrencyProvider.usdToVnd,
          expense,
          income,
        ));
      } else {
        result.add(ChartData(
          Utils.translateTabName(context, tab.name),
          expense,
          income,
          expense,
          income,
        ));
      }
    }

    Map<int, double> mostExpenseByGroup = {};
    if (listTab.isNotEmpty && listTab.last.transactions.isNotEmpty) {
      for (final item in listTab.last.transactions) {
        if (item.type == 'expense') {
          mostExpenseByGroup[item.groupId] =
              (mostExpenseByGroup[item.groupId] ?? 0) + (item.amount ?? 0);
        }
      }
    }
    mostExpenseByGroup = Map.fromEntries(
      mostExpenseByGroup.entries.toList()
        ..sort((e1, e2) => e2.value.compareTo(e1.value)),
    );

    if (mostExpenseByGroup.isNotEmpty) {
      for (final key in mostExpenseByGroup.keys) {
        if (mostGroupExpense.length == limitMostGroupExpense) break;
        mostGroupExpense[context.read<GroupModelProxy>().getById(key)] =
            mostExpenseByGroup[key]!;
      }
    }

    if (result.isNotEmpty) {
      totalSpent = result.last.rawExpense;
      if (result.length < 2 || result[result.length - 2].expense == 0) {
        percent = totalSpent > 0 ? 100 : 0;
      } else {
        percent = double.parse(
              ((result.last.expense - result[result.length - 2].expense) /
                      result[result.length - 2].expense)
                  .toStringAsFixed(3),
            ) *
            100;
      }
    } else {
      totalSpent = 0;
      percent = 0;
    }

    return result.reversed.toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderCol = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final subCol =
        isDark ? AppPalette.textSecondaryDark : AppPalette.textSecondaryLight;

    final groupsLen = context.watch<GroupModelProxy>().getAll().length;
    transactions = context
        .watch<TransactionModelProxy>()
        .getAll()
        .where((t) => !t.excludeFromReport)
        .toList();
    final lang = s.languageCode;
    final curr = CurrencyProvider.currentCurrency;

    final nextRevision = Object.hash(
      Object.hashAll(transactions.map(
          (t) => Object.hash(t.id, t.amount, t.date, t.type, t.groupId))),
      groupsLen,
      chartType,
      curr,
      lang,
    );
    if (_cachedRevision != nextRevision) {
      _cachedRevision = nextRevision;
      chartData = _generateChartData(transactions);
    }

    final trendDown = percent <= 0;
    final trendColor = trendDown ? AppPalette.income : AppPalette.expense;

    return Container(
      margin: widget.zeroHorizontalMargin
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 16.0),
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Tổng chi kỳ này + Nút chuyển đổi Tuần / Tháng tinh gọn
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      chartType == 0
                          ? (s.get('total_spent_this_week') ?? 'Đã chi tuần này')
                          : (s.get('total_spent_this_month') ?? 'Đã chi tháng này'),
                      style: TextStyle(fontSize: 12.5, color: subCol),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Utils.currencyFormat(totalSpent),
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (percent != 0) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: trendColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              trendDown
                                  ? Icons.trending_down_rounded
                                  : Icons.trending_up_rounded,
                              size: 13,
                              color: trendColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${percent.abs().toStringAsFixed(1)}% so với kỳ trước',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: trendColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildPeriodPill(0, s.get('week') ?? 'Tuần'),
                    _buildPeriodPill(1, s.get('month') ?? 'Tháng'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          RepaintBoundary(
            child: SizedBox(
              height: 215,
              child: SfCartesianChart(
                plotAreaBorderWidth: 0,
                primaryXAxis: CategoryAxis(
                  majorGridLines: const MajorGridLines(width: 0),
                  axisLine: AxisLine(color: borderCol),
                  labelStyle: TextStyle(fontSize: 11.5, color: subCol),
                ),
                primaryYAxis: NumericAxis(
                  axisLine: const AxisLine(width: 0),
                  numberFormat: CurrencyProvider.currentCurrency == 'USD'
                      ? NumberFormat.compactCurrency(
                          symbol: '\$',
                          decimalDigits: 0,
                        )
                      : NumberFormat.compact(locale: 'vi'),
                  majorTickLines: const MajorTickLines(size: 0),
                  majorGridLines: MajorGridLines(
                    width: 0.8,
                    color: borderCol,
                    dashArray: const <double>[4, 4],
                  ),
                  labelStyle: TextStyle(fontSize: 11, color: subCol),
                  minimum: 0,
                ),
                legend: Legend(
                  isVisible: true,
                  position: LegendPosition.bottom,
                  overflowMode: LegendItemOverflowMode.wrap,
                  alignment: ChartAlignment.center,
                  itemPadding: 14,
                  toggleSeriesVisibility: true,
                  textStyle: TextStyle(fontSize: 12, color: subCol),
                ),
                series: <CartesianSeries<ChartData, String>>[
                  ColumnSeries<ChartData, String>(
                    legendItemText: s.get('income_item') ?? 'Khoản thu',
                    dataSource: chartData,
                    xValueMapper: (ChartData data, _) => data.x,
                    yValueMapper: (ChartData data, _) => data.income,
                    color: AppPalette.income,
                    width: 0.55,
                    spacing: 0.18,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(6),
                    ),
                    animationDuration: 0,
                    dataLabelSettings: DataLabelSettings(
                      isVisible: true,
                      labelAlignment: ChartDataLabelAlignment.outer,
                      builder: (dynamic data, _, __, ___, ____) {
                        final item = data as ChartData;
                        if (item.rawIncome == 0) return const SizedBox.shrink();
                        return Text(
                          Utils.currencyFormatShort(item.rawIncome),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.income,
                          ),
                        );
                      },
                    ),
                  ),
                  ColumnSeries<ChartData, String>(
                    legendItemText: s.get('expense_item') ?? 'Khoản chi',
                    dataSource: chartData,
                    xValueMapper: (ChartData data, _) => data.x,
                    yValueMapper: (ChartData data, _) => data.expense,
                    color: AppPalette.expense,
                    width: 0.55,
                    spacing: 0.18,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(6),
                    ),
                    animationDuration: 0,
                    dataLabelSettings: DataLabelSettings(
                      isVisible: true,
                      labelAlignment: ChartDataLabelAlignment.outer,
                      builder: (dynamic data, _, __, ___, ____) {
                        final item = data as ChartData;
                        if (item.rawExpense == 0) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          Utils.currencyFormatShort(item.rawExpense),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.expense,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (mostGroupExpense.isNotEmpty) ...[
            Divider(height: 20, color: borderCol),
            Text(
              chartType == 0
                  ? (s.get('most_spent_group_in_week') ??
                      'Nhóm chi nhiều nhất tuần này')
                  : (s.get('most_spent_group_in_month') ??
                      'Nhóm chi nhiều nhất tháng này'),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (final entry in mostGroupExpense.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppPalette.expense.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: CustomIcon(iconPath: entry.key.icon, size: 24),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        Utils.translateGroupName(context, entry.key.name),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '-${Utils.currencyFormat(entry.value)}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.expense,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPeriodPill(int index, String label) {
    final active = chartType == index;
    return GestureDetector(
      onTap: () => _generateListTab(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: active ? AppPalette.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : Colors.grey.shade600,
          ),
        ),
      ),
    );
  }
}

class ChartData {
  ChartData(this.x, this.expense, this.income, this.rawExpense, this.rawIncome);
  final String x;
  final double expense;
  final double income;
  final double rawExpense;
  final double rawIncome;
}
