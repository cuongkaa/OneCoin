
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:modal_bottom_sheet/modal_bottom_sheet.dart';
import 'package:onemorecoin/model/GroupModel.dart';
import 'package:onemorecoin/model/TransactionModel.dart';
import 'package:provider/provider.dart';
import 'package:slide_switcher/slide_switcher.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../../Objects/TabTransaction.dart';
import '../../utils/Utils.dart';
import 'package:onemorecoin/widgets/CustomIcon.dart';
import 'package:onemorecoin/utils/app_localizations.dart';
import 'package:onemorecoin/utils/currency_provider.dart';

class ReportForPeriod extends StatefulWidget {

  const ReportForPeriod({super.key
    , this.tabIndex
  });

  final int? tabIndex;

  @override
  State<ReportForPeriod> createState() => _ReportForPeriodState();
}


class _ReportForPeriodState extends State<ReportForPeriod> with TickerProviderStateMixin {

  int chartType = 0;

  final List<Tab> _tabs = <Tab>[];
  List<TabTransaction> listTab = [];
  TabController? _tabController;

  void _syncTabController(int length, int initialIndex) {
    if (length <= 0) {
      _tabController?.dispose();
      _tabController = null;
      return;
    }
    final safeIndex = initialIndex.clamp(0, length - 1);
    if (_tabController == null || _tabController!.length != length) {
      _tabController?.dispose();
      _tabController = TabController(vsync: this, length: length, initialIndex: safeIndex);
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  List<Tab> getTabs() {
    _tabs.clear();
    for (int i = 0; i < listTab.length; i++) {
      _tabs.add(
        Tab(
          child: Text(Utils.translateTabName(context, listTab[i].name)),
        ),
      );
    }
    return _tabs;
  }

  List<Widget> _generateListTabTransaction(BuildContext context, List<TransactionModel> transactions, List<TabTransaction> listTab){
      List<Widget> list = [];
      double amountBefore = 0;
      for (int i = 0; i < listTab.length; i++) {
        final counted = listTab[i].transactions.where((t) => !t.excludeFromReport).toList();
        double amountInPeriod = Utils.sumAmountTransaction(counted);
        List<ChartData> data = _calculate(context, counted);
        if (data.isNotEmpty) {
          list.add(
              ListView(
                controller: ModalScrollController.of(context),
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 1.0),
                    padding: const EdgeInsets.only(top: 10.0),
                    color: Theme.of(context).cardColor,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 15.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              SizedBox(
                                child: Text(S.of(context).get('opening_balance') ?? "Số dư đầu kỳ"),
                              ),
                              Flexible(
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(Utils.currencyFormat(amountBefore), maxLines: 1)
                                ),
                              )
                            ],
                          ),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 15.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              SizedBox(
                                child: Text(S.of(context).get('spending_in_period') ?? "Chi tiêu trong kỳ"),
                              ),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(Utils.currencyFormat(amountInPeriod), maxLines: 1),
                                ),
                              )
                            ],
                          ),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 15.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              SizedBox(
                                child: Text(S.of(context).get('ending_balance') ?? "Số dư cuối kỳ"),
                              ),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text("${(amountBefore + amountInPeriod > 0 ? "+" : "")}${Utils.currencyFormat(amountBefore + amountInPeriod)}", maxLines: 1),
                                ),
                              )
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                      color: Theme.of(context).cardColor,
                      padding: const EdgeInsets.symmetric(vertical: 20.0),
                      child: Column(
                        children: [
                          if(chartType == 0)
                            Center(
                              child: SfCircularChart(
                                margin: const EdgeInsets.all(0),
                                series: <CircularSeries>[
                                  DoughnutSeries<ChartData, String>(
                                      dataLabelSettings: DataLabelSettings(
                                          isVisible: true,
                                          labelPosition: ChartDataLabelPosition.outside,
                                          connectorLineSettings: const ConnectorLineSettings(
                                              type: ConnectorType.curve,
                                              length: '15%',
                                          ),
                                          useSeriesColor: true,
                                          builder: (dynamic data, dynamic point, dynamic series, int pointIndex, int seriesIndex) {
                                            return Text(data.percent.toStringAsFixed(2) + "%", style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold));
                                            // return Container(
                                            //   width: 30,
                                            //   height: 60,
                                            //   child: CircleAvatar(
                                            //       backgroundColor: Colors.transparent,
                                            //       radius: 10,
                                            //       child: Column(
                                            //         mainAxisAlignment: MainAxisAlignment.center,
                                            //         children: [
                                            //           Image.asset(data.groupModel.icon ?? Constants.IMAGE_DEFAULT),
                                            //           Text(data.groupModel.name, style:
                                            //           TextStyle(
                                            //             color: Colors.black,
                                            //             fontSize: 10,
                                            //           ))
                                            //         ],
                                            //       )
                                            //   ),
                                            // );
                                          }
                                      ),
                                      dataSource: data,
                                      xValueMapper: (ChartData sales, _) => sales.x,
                                      yValueMapper: (ChartData sales, _) => sales.y,
                                      dataLabelMapper: (ChartData data, _) => data.x,
                                      animationDuration: 0
                                  ),
                                ],
                              ),
                            ),
                          for (final item in data)
                            ListTile(
                              leading: CircleAvatar(
                                  backgroundColor: Colors.transparent,
                                  radius: 20,
                                  child: CustomIcon(iconPath: item.groupModel.icon, size: 40)
                              ),
                              title: Text(Utils.translateGroupName(context, item.groupModel.name)),
                              subtitle: Text("${item.percent.toStringAsFixed(2)}%", style: TextStyle(color: Colors.grey[500] )),
                              trailing: Text(Utils.currencyFormat(item.y),
                                  style:  TextStyle(
                                      color: item.groupModel.type == 'expense' ? Colors.red : Colors.green,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16.0
                                  )
                              ),
                            )
                        ],
                      )
                  )
                ],
              )
          );
        }else{
          list.add(
              LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
                return Center(
                  child: ListView(
                      children: [
                        SizedBox(
                            width: constraints.maxWidth,
                            height: constraints.maxHeight,
                            child: Align(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Image.asset("assets/images/empty-box.png",
                                    width: 100,
                                    height: 100,
                                    fit: BoxFit.cover,
                                  ),
                                  Text(S.of(context).get('no_transactions_yet') ?? "Không có giao dịch nào",
                                    style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 13.0
                                    ),
                                  ),
                                ],
                              ),
                            )
                        ),
                      ]
                  ),
                );
              })
          );
        }
        amountBefore += amountInPeriod;
      }
      return list;
  }


  List<ChartData> _calculate(BuildContext context, List<TransactionModel> transactions){
    List<ChartData> data = [];
    Map<int, List<TransactionModel>> mapByGroup = {};
    for (final item in transactions) {
      if (mapByGroup.containsKey(item.groupId)) {
        mapByGroup[item.groupId]!.add(item);
      } else {
        mapByGroup[item.groupId] = [item];
      }
    }

    for (final key in mapByGroup.keys) {
      double totalAmount = 0;
      for (final item in mapByGroup[key]!) {
        totalAmount += item.amount ?? 0;
      }
      GroupModel groupModel = context.read<GroupModelProxy>().getById(key);
      data.add(ChartData(Utils.translateGroupName(context, groupModel.name), totalAmount, groupModel));
    }
    if (data.isEmpty) {
      return data;
    }
    double totalAmount = data.map((e) => e.y).reduce((value, element) => value + element);
    for (final item in data) {
      item.percent = item.y / totalAmount * 100;
    }
    data.sort((a, b) => b.y.compareTo(a.y));
    return data;
  }

  @override
  Widget build(BuildContext context) {
    context.watch<CurrencyProvider>();
    listTab = context.watch<TransactionModelProxy>().listTab;
    final int tabIndex = widget.tabIndex ?? (listTab.length > 2 ? listTab.length - 2 : 0);
    _syncTabController(listTab.length, tabIndex);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(S.of(context).get('period_report') ?? 'Báo cáo theo giai đoạn',
            style: const TextStyle(fontWeight: FontWeight.bold)),
          leading: TextButton(
          child: Text(
              S.of(context).get('cancel') ?? 'Hủy',
              style: const TextStyle(
                fontSize: 16.0,
              )
          ),
          onPressed: () {
            Navigator.of(context, rootNavigator: true).pop(context);
          },
        ),
      ),
      body: _tabController == null
          ? Center(
              child: Text(
                S.of(context).get('no_transactions_yet') ?? "Không có giao dịch nào",
                style: const TextStyle(color: Colors.grey),
              ),
            )
          : Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 1.0),
                  height: 50,
                  color: Theme.of(context).cardColor,
                  child: TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    tabs: getTabs(),
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      ..._generateListTabTransaction(context, [], listTab),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class ChartData {
  ChartData(this.x, this.y, this.groupModel);
  final String x;
  final double y;
  final GroupModel groupModel;
  double percent = 0;

}