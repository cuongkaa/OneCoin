import 'package:flutter/cupertino.dart';
import '../utils/database_helper.dart';
import '../services/session_events.dart';
import '../utils/id_generator.dart';
import '../services/sync_queue.dart';

class WalletModel {
  int id;
  int index;
  String? name;
  String? icon;
  double? balance;
  String? currency;
  bool isDefault;
  bool isReport;

  WalletModel(
    this.id, {
    this.index = 0,
    this.name,
    this.icon,
    this.balance,
    this.currency,
    this.isDefault = false,
    this.isReport = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'icon': icon,
      'currency': currency,
      'balance': balance,
      'isReport': isReport ? 1 : 0,
      'updatedAt': DateTime.now().toIso8601String(),
    };
  }

  factory WalletModel.fromMap(Map<String, dynamic> map) {
    return WalletModel(
      map['id'],
      name: map['name'],
      icon: map['icon'],
      currency: map['currency'],
      balance: map['balance']?.toDouble(),
      isReport: map['isReport'] == 1,
    );
  }
}

class WalletModelProxy extends ChangeNotifier with SessionBound {
  List<WalletModel> _wallets = [];
  bool _isLoading = true;

  WalletModelProxy() {
    bindSession();
    init();
  }

  @override
  void clearSessionData() {
    _wallets = [];
    notifyListeners();
  }

  @override
  Future<void> loadSessionData() => init();

  bool get isLoading => _isLoading;

  Future<void> init() async {
    _isLoading = true;
    notifyListeners();
    await fetchAll();
    if (_wallets.isEmpty) {
      final defaultWallet = WalletModel(
        1,
        index: 0,
        name: "Ví chính",
        icon: "assets/images/icon_wallet_primary.png",
        balance: 0,
        currency: "VND",
        isDefault: true,
        isReport: true,
      );
      await add(defaultWallet);
    }
  }

  Future<void> fetchAll() async {
    final db = await DatabaseHelper.instance.database;
    final maps = await db.query('wallets', where: 'isDeleted = 0 OR isDeleted IS NULL');
    _wallets = maps.map((e) => WalletModel.fromMap(e)).toList();
    _wallets.sort((a, b) => a.index.compareTo(b.index));
    _isLoading = false;
    notifyListeners();
  }

  WalletModel getById(int id) {
    if (_wallets.isEmpty) {
      return WalletModel(0, name: "Loading...", icon: "assets/images/icon_wallet_primary.png", balance: 0, currency: "VND");
    }
    return _wallets.firstWhere((w) => w.id == id, orElse: () => _wallets.first);
  }

  WalletModel getByPosition(int position) {
    if (_wallets.isEmpty) {
      return WalletModel(0, name: "Loading...", icon: "assets/images/icon_wallet_primary.png", balance: 0, currency: "VND");
    }
    if (position >= 0 && position < _wallets.length) {
      return _wallets[position];
    }
    return _wallets.first;
  }

  List<WalletModel> getAll() {
    return _wallets;
  }

  Future<void> add(WalletModel wallet) async {
    await SyncQueue.instance
        .commit([LocalWrite.create('wallets', wallet.toMap())]);
    _wallets.add(wallet);
    _wallets.sort((a, b) => a.index.compareTo(b.index));
    notifyListeners();
  }

  Future<void> update(WalletModel wallet) async {
    await SyncQueue.instance
        .commit([LocalWrite.update('wallets', wallet.toMap())]);
    final idx = _wallets.indexWhere((w) => w.id == wallet.id);
    if (idx != -1) {
      _wallets[idx] = wallet;
    }
    notifyListeners();
  }

  /// Đọc lại số dư vừa được ghi trực tiếp vào SQLite.
  Future<void> reloadBalances(Iterable<int> ids) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query('wallets',
        columns: ['id', 'balance'],
        where: 'id IN (${List.filled(ids.length, '?').join(',')})',
        whereArgs: ids.toList());
    for (final row in rows) {
      for (final wallet in _wallets.where((w) => w.id == row['id'])) {
        wallet.balance = (row['balance'] as num?)?.toDouble() ?? 0;
      }
    }
    notifyListeners();
  }

  Future<void> updateBalance(WalletModel wallet, double balance) async {
    wallet.balance = balance;
    await update(wallet);
  }

  Future<void> delete(WalletModel wallet) async {
    await SyncQueue.instance.commit([
      LocalWrite.delete('wallets', wallet.id,
          cascade: {'transactions_table': 'walletId', 'budgets': 'walletId'}),
    ]);
    _wallets.removeWhere((w) => w.id == wallet.id);
    notifyListeners();
  }


  int getId() => newClientId(_wallets.map((e) => e.id));
}