import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';

class CurrencyProvider extends ChangeNotifier {
  static String currentCurrency = 'VND';

  /// Tỷ giá cố định dùng cho toàn app.
  static const double usdToVnd = 26294.0;
  static final NumberFormat _usdFmt =
      NumberFormat.currency(customPattern: '#,##0.00', symbol: "", decimalDigits: 2);
  static final NumberFormat _vndFmt =
      NumberFormat.currency(customPattern: '###,###', symbol: "", decimalDigits: 0);

  String _currency = 'VND';

  String get currency => _currency;

  CurrencyProvider() {
    _loadFromPrefs();
  }

  void toggleCurrency(String newCurrency) {
    _currency = newCurrency;
    currentCurrency = newCurrency;
    _saveToPrefs();
    notifyListeners();
  }

  Future<SharedPreferences> _initPrefs() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs;
  }

  Future<void> _loadFromPrefs() async {
    var prefs = await _initPrefs();
    _currency = prefs.getString('currency') ?? 'VND';
    currentCurrency = _currency;
    notifyListeners();
  }

  Future<void> _saveToPrefs() async {
    var prefs = await _initPrefs();
    prefs.setString('currency', _currency);
  }

  String format(double amount) {
    if (_currency == 'USD') {
      return "\$${_usdFmt.format(amount / usdToVnd)}";
    }
    return "${_vndFmt.format(amount)} đ";
  }

  double get rate {
    if (_currency == 'USD') return 1 / usdToVnd;
    return 1.0;
  }
}
