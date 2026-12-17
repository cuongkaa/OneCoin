
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:modal_bottom_sheet/modal_bottom_sheet.dart';
import 'package:onemorecoin/Objects/AlertDiaLogItem.dart';
import 'package:onemorecoin/Objects/TabTransaction.dart';
import 'package:onemorecoin/model/GroupModel.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/navigations/NavigationBottom_2.dart';
import 'package:onemorecoin/pages/Transaction/addtransaction/ListIconPage.dart';
import 'package:onemorecoin/pages/Transaction/addtransaction/ListWalletPage.dart';
import 'package:onemorecoin/utils/MyDateUtils.dart';
import 'package:onemorecoin/utils/Utils.dart';
import 'package:onemorecoin/widgets/AlertDiaLog.dart';
import 'package:onemorecoin/widgets/ShowListWallet.dart';
import 'package:onemorecoin/widgets/TransactionItem.dart';
import 'package:onemorecoin/widgets/CustomIcon.dart';
import 'package:provider/provider.dart';
import 'package:sticky_headers/sticky_headers.dart';
import '../Objects/ShowType.dart';
import '../model/TransactionModel.dart';
import '../widgets/ShowReportForPeriod.dart';
import 'Transaction/addtransaction/AddWalletPage.dart';
import 'Transaction/addtransaction/ListCurrencyPage.dart';
import 'package:onemorecoin/utils/app_localizations.dart';
import 'package:onemorecoin/utils/currency_provider.dart';

class Transaction extends StatefulWidget {
  const Transaction({super.key});

  static const String routeName = '/Transaction';

  @override
  State createState() => _Transaction();
}

class _Transaction extends State<Transaction> with TickerProviderStateMixin, AutomaticKeepAliveClientMixin<Transaction> {

  @override
  bool get wantKeepAlive => true;

  List<TabTransaction> listTab = [];
  final List<Tab> _tabs = <Tab>[];
  TabController? _tabController;
  int totalTab = 20;
  int _tabIndex = 0;
  WalletModel _wallet = WalletModel(0, name: null, icon: null, currency: "VND");
  String _transactionViewModel = "date";
  bool _isBackToday = false;

  void _syncTabController(int length, {bool resetToLatest = false}) {
    final safeLength = length > 0 ? length : 1;
    final desiredIndex = safeLength > 2 ? safeLength - 2 : 0;
    if (_tabController == null || _tabController!.length != safeLength) {
      _tabController?.dispose();
      _tabIndex = desiredIndex;
      _tabController = TabController(vsync: this, length: safeLength, initialIndex: _tabIndex);
    } else if (resetToLatest) {
      _tabIndex = desiredIndex;
      _tabController!.index = _tabIndex;
    }
  }

  void _generateListTab(ShowType showType){
    setState(() {
      _isBackToday = false;
      listTab = context.read<TransactionModelProxy>().generateListTabTransactionInTransactionPage(false, showType, _wallet);
      _syncTabController(listTab.length, resetToLatest: true);
    });
  }

  List<AlertDiaLogItem> _getListAlertDialogItem(BuildContext context) {
    final s = S.of(context);
    return [
      AlertDiaLogItem(text: s.get('time_period') ?? "Khoảng thời gian", okOnPressed: () async {
          await showAlertDialog(
            context: context,
            title: Text(s.get('time_period') ?? "Khoảng thời gian"),
            optionItems: [
              AlertDiaLogItem(text: s.get('day') ?? "Ngày", okOnPressed: ()=> {
                setState(() {
                  _generateListTab(ShowType.date);
                })
              }),
              AlertDiaLogItem(text: s.get('week') ?? "Tuần", okOnPressed: ()=> {
                setState(() {
                  _generateListTab(ShowType.week);
                })
              }),
              AlertDiaLogItem(text: s.get('month') ?? "Tháng", okOnPressed: ()=> {
                setState(() {
                  _generateListTab(ShowType.month);
                })
              }),
              AlertDiaLogItem(text: s.get('quarter') ?? "Quý", okOnPressed: ()=> {
                setState(() {
                  _generateListTab(ShowType.quarter);
                })
              }),
              AlertDiaLogItem(text: s.get('year') ?? "Năm", okOnPressed: ()=> {
                setState(() {
                  _generateListTab(ShowType.year);
                })
              }),
              AlertDiaLogItem(text: s.get('all') ?? "Tất cả", okOnPressed: ()=> {
                setState(() {
                  _generateListTab(ShowType.all);
                })
              }),
            ],
          );
      }),
      AlertDiaLogItem(
          text: _transactionViewModel == 'date' ? (s.get('view_by_group') ?? "Xem theo nhóm") : (s.get('view_by_date') ?? "Xem theo ngày giao dịch"),
          okOnPressed: () async {
          setState(() {
            _transactionViewModel = _transactionViewModel == 'date' ? 'group' : 'date';
          });
      }),
    ];
  }

  Container _renderStickyHeaderTransaction(String date, List<TransactionModel> transactions ) {
    double totalAmount = Utils.sumAmountTransaction(transactions);

    if(_transactionViewModel == 'group'){
      GroupModel? groupModel = transactions[0].group;
      return Container(
        color: Theme.of(context).cardColor,
        child: Column(
          children: [
            Center(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ListTile(
                    leading: CustomIcon(iconPath: groupModel?.icon, size: 40),
                    title: Text(Utils.translateGroupName(context, groupModel?.name)),
                    subtitle: Text("${transactions.length} ${S.of(context).get('transaction_count') ?? 'giao dịch'}", style: TextStyle(color: Colors.grey[500] )),
                    trailing: Text((totalAmount > 0 ? "+" : "") + Utils.currencyFormat(totalAmount),
                        style: TextStyle(
                            color: totalAmount > 0 ? Colors.green : (totalAmount < 0 ? Colors.red : null),
                            fontWeight: FontWeight.bold,
                            fontSize: 16.0
                        )
                    ),
                  ),
                )
            ),
            Divider(
              height: 1,
                color: Theme.of(context).dividerColor
            )
          ],
        ),

      );
    }
    return Container(
      color: Theme.of(context).cardColor,
      child: Column(
        children: [
          Center(
              child: Align(
                alignment: Alignment.centerLeft,
                child: ListTile(
                  leading: FittedBox(
                    fit: BoxFit.fill,
                    child: Container(
                        child: Text(MyDateUtils.getDateInMonthFromString(date).toString(),
                          style: const TextStyle(fontSize: 50.0),
                        )),
                  ),
                  title: Text(MyDateUtils.getNameDayOfWeekFromString(date, context: context),
                  ),
                  subtitle: Text(MyDateUtils.getMonthAndYearFromString(date, context: context),
                  ),
                  trailing: Text((totalAmount > 0 ? "+" : "") + Utils.currencyFormat(totalAmount),
                      style: TextStyle(
                          color: totalAmount > 0 ? Colors.green : (totalAmount < 0 ? Colors.red : null),
                          fontWeight: FontWeight.bold,
                          fontSize: 16.0
                      )
                  ),
                ),

              )
          ),
        ],
      ),
    );
  }

  List<Widget> _generateListTabTransaction(BuildContext context, List<TransactionModel> transactions, List<TabTransaction> listTab){
    List<Widget> list = [];
    double amountBefore = 0;
    for (final item in listTab) {
      double amountInPeriod = Utils.sumAmountTransaction(item.transactions);
      list.add(
        PageStorage(
          key: ValueKey('$_transactionViewModel-${item.name}'),
          bucket: PageStorageBucket(),
          child: _generateListTransaction(item.transactions, amountBefore, amountInPeriod),
        )
      );
      amountBefore += amountInPeriod;
    }

    return list;
  }

  Widget _generateListTransaction(List<TransactionModel> transactions, double amountBefore, double amountInPeriod) {
    double sumIncome = Utils.sumIncomeAmountTransaction(transactions);
    double sumExpense = Utils.sumExpenseAmountTransaction(transactions);

    List<Widget> list = [];
    if(transactions.isEmpty){
      return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
        return Center(
          child: ListView(
              shrinkWrap: true,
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
                          Text(S.of(context).get('no_transactions') ?? "Không có giao dịch nào",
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
      });
    }

    final sections = _transactionViewModel == "group"
        ? _renderTransactionAccordingGroup(transactions)
        : _renderTransactionAccordingDate(transactions);

    // Sử dụng ListView.builder (Lazy Rendering) để chỉ vẽ các nhóm ngày đang hiển thị trên khung nhìn
    return ListView.builder(
      itemCount: sections.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final borderCol = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
          return Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: borderCol),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      S.of(context).get('opening_balance') ?? "Số dư đầu kỳ",
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5),
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          Utils.currencyFormat(amountBefore),
                          maxLines: 1,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
                if (sumIncome > 0) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        S.of(context).get('total_income') ?? "Tổng thu",
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            "+${Utils.currencyFormat(sumIncome)}",
                            maxLines: 1,
                            style: const TextStyle(
                              color: Color(0xFF10B981),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (sumExpense > 0) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        S.of(context).get('total_expense') ?? "Tổng chi",
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            "-${Utils.currencyFormat(sumExpense)}",
                            maxLines: 1,
                            style: const TextStyle(
                              color: Color(0xFFEF4444),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: borderCol),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      S.of(context).get('ending_balance') ?? "Số dư cuối kỳ",
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          "${(amountBefore + amountInPeriod > 0 ? "+" : "")}${Utils.currencyFormat(amountBefore + amountInPeriod)}",
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 16.0,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _showReportForPeriod(context),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.bar_chart_rounded, size: 17, color: Color(0xFF0D9488)),
                        SizedBox(width: 5),
                        Text(
                          "Xem báo cáo cho giai đoạn này",
                          style: TextStyle(
                            color: Color(0xFF0D9488),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        if (index == sections.length + 1) {
          return const SizedBox(height: 100.0);
        }
        return sections[index - 1];
      },
    );
  }

  List<Widget> _renderTransactionAccordingDate(List<TransactionModel> transactions) {

    List<Widget> result = [];
    Map<String, List<TransactionModel>> map = {};
    for (final item in transactions) {
      final dt = item.parsedDate;
      if (dt == null) continue;
      DateTime day = MyDateUtils.dateOnly(dt);
      if (map.containsKey(day.toString())) {
        map[day.toString()]!.add(item);
      } else {
        map[day.toString()] = [item];
      }
    }
    for(final key in map.keys){
      result.add(Container(
        margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Theme.of(context).dividerColor,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: StickyHeader(
            header: _renderStickyHeaderTransaction(key, map[key]!),
            content: Column(
              children: [
                for (final item in map[key]!)
                  TransactionItem(transaction: item, showType: 'date'),
              ],
            ),
          ),
        ),
      ));
    }
    return result;
  }

  List<Widget> _renderTransactionAccordingGroup(List<TransactionModel> transactions) {

    List<Widget> result = [];
    Map<String, List<TransactionModel>> map = {};
    for (final item in transactions) {
      String groupId = item.groupId.toString();
      if (map.containsKey(groupId)) {
        map[groupId]!.add(item);
      } else {
        map[groupId] = [item];
      }
    }
    for(final key in map.keys){
      result.add(Container(
        margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Theme.of(context).dividerColor,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: StickyHeader(
            header: _renderStickyHeaderTransaction(key, map[key]!),
            content: Column(
              children: [
                for (final item in map[key]!)
                  TransactionItem(transaction: item, showType: 'group',),
              ],
            ),
          ),
        ),
      ));
    }
    return result;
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

  void _selectWallet(BuildContext context) async {

    ShowListWalletPage(context, wallet: _wallet).then((value) => {
      if(value != null && value['wallet'] != null){
        if(value['wallet'].id != _wallet.id){
          // setState(() {
          //   _wallet = context.read<TransactionModelProxy>().walletModel;
          //   listTab = context.read<TransactionModelProxy>().generateListTabTransactionInTransactionPage(false, context.read<TransactionModelProxy>().showType, value['wallet']);
          // })
        }
      }
    });
  }

  void _showReportForPeriod(BuildContext context) async {
    ShowReportForPeriod(context, tabIndex: _tabController?.index ?? 0);
  }

  @override
  void initState() {
    super.initState();
    _generateListTab(ShowType.date);
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    context.watch<CurrencyProvider>();
    final s = S.of(context);
    _wallet = context.read<TransactionModelProxy>().walletModel;
    if (_wallet.id == 0) _wallet.name = s.get('all_wallets') ?? "Tất cả các ví";
    listTab = context.read<TransactionModelProxy>().listTab;
    _syncTabController(listTab.length);
    var transactions = context.watch<TransactionModelProxy>().getTransactionByWalletId(_wallet.id);
    if(_wallet.id == 0){
      double totalAmount = context
          .read<WalletModelProxy>()
          .getAll()
          .where((w) => w.isReport)
          .fold(0.0, (previousValue, element) => previousValue + (element.balance ?? 0.0));
      _wallet.balance = totalAmount;
    }

    print("build Transaction ${transactions.length}");
    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
        backgroundColor: Theme.of(context).cardColor,
        body: SafeArea(
          child: Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            appBar: PreferredSize(
              preferredSize: const Size.fromHeight(80.0),
              child:  AppBar(
                actions: [
                  // IconButton(
                  //   icon: const Icon(Icons.search),
                  //   tooltip: 'Tìm kiếm',
                  //   onPressed: () {
                  //   },
                  // ),
                  IconButton(
                    icon: const Icon(Icons.more_vert),
                    tooltip: 'Tuỳ chọn',
                    onPressed: () {
                      showAlertDialog(
                        context: context,
                        optionItems: _getListAlertDialogItem(context),
                      );
                    },
                  ),
                ],
                flexibleSpace: SizedBox(
                  width: double.infinity,
                  child: Center(
                      child: Column(
                        children: [
                          Text(s.get('balance') ?? "Số dư",
                            style: const TextStyle(
                                fontSize: 13.0,
                                color: Colors.grey
                            ),
                          ),
                          Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(Utils.currencyFormat(_wallet.balance ?? 0),
                                  style: TextStyle(
                                      fontSize: 24.0,
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context).textTheme.bodyLarge?.color
                                  ),
                                ),
                              )
                          ),
                          Material(
                            color: Colors.transparent,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 185),
                              height: 32,
                              margin: const EdgeInsets.only(bottom: 4.0),
                              decoration: BoxDecoration(
                                color: Theme.of(context).cardColor,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Theme.of(context).dividerColor),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 10.0),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  _selectWallet(context);
                                },
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    _wallet.id == 0
                                        ? const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF0D9488), size: 17)
                                        : SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CustomIcon(iconPath: _wallet.icon, size: 18),
                                          ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        Utils.translateWalletName(context, _wallet.name),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.grey, size: 18),
                                  ],
                                ),
                              ),
                            ),
                          )

                        ],
                      )
                  ),
                ),
              ),
            ),
            body: Stack(
                children: [
                  Column(
                    children: [
                      Container(
                        height: 50,
                        color: Theme.of(context).cardColor,
                        child: TabBar(
                            controller: _tabController,
                            isScrollable: true,
                            tabAlignment: TabAlignment.start,
                            tabs: getTabs()
                        ),
                      ),
                      Expanded(
                        child: PageStorage(
                          bucket: PageStorageBucket(),
                          child: TabBarView(
                            controller: _tabController,
                            children: [
                              ..._generateListTabTransaction(context, [], listTab),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if(_isBackToday)
                    Positioned(
                      top: 35.0,
                      right: 10.0,
                      child: CircleAvatar(
                      radius: 15.0,
                      backgroundColor: Colors.grey,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _tabIndex = listTab.length > 2 ? listTab.length  - 2 : 0;
                            _tabController?.animateTo(_tabIndex);
                            _isBackToday = false;
                          });
                        },
                        child: const Icon(Icons.keyboard_double_arrow_right, color: Colors.white),
                      ),
                    ),
                  )
                ],
              ),
          ),
        ),
      )
    );
  }
}

