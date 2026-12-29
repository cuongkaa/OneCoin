import 'package:intl/intl.dart';
import 'package:onemorecoin/utils/currency_provider.dart';
import 'package:onemorecoin/utils/money_parser.dart';

/// Chuyển số tiền giữa ô nhập và dữ liệu lưu.
///
/// Mọi số tiền trong CSDL là VND; ô nhập dùng [currency], bỏ trống nghĩa là đơn
/// vị người dùng đang chọn trong app.
String amountToInput(double vnd, {String? currency}) => _isUsd(currency)
    ? NumberFormat('#,##0.00', 'en_US').format(vnd / CurrencyProvider.usdToVnd)
    : NumberFormat('#,##0', 'en_US').format(vnd);

/// [original] là số tiền đã điền sẵn: người dùng không sửa ô thì trả lại đúng số
/// đó, tránh lệch do làm tròn hai chữ số USD.
double amountFromInput(String text, {String? currency, double? original}) {
  if (original != null && text == amountToInput(original, currency: currency)) {
    return original;
  }
  final value = parseMoney(text) ?? 0;
  return _isUsd(currency) ? value * CurrencyProvider.usdToVnd : value;
}

/// Bộ định dạng đi kèm hai hàm trên.
MoneyInputFormatter amountFormatter({String emptyText = ''}) =>
    MoneyInputFormatter(decimals: () => _isUsd(null), emptyText: emptyText);

bool _isUsd(String? currency) =>
    (currency ?? CurrencyProvider.currentCurrency) == 'USD';
