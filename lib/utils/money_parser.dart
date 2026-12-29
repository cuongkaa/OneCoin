import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Đọc số tiền gõ theo cả kiểu Việt Nam ("1.500.000") lẫn quốc tế ("1,500,000.50").
///
/// Một dấu phân cách theo sau bởi đúng 3 chữ số được hiểu là hàng nghìn, vì tiền
/// Việt không có phần lẻ. Trả về null nếu không có chữ số nào.
double? parseMoney(String? text) {
  if (text == null) return null;
  final negative = text.trimLeft().startsWith('-');
  var s = text
      .replaceAll(RegExp(r'[^0-9.,]'), '')
      .replaceAll(RegExp(r'^[.,]+(?=\d{3})|[.,]+$'), '');
  if (!s.contains(RegExp(r'\d'))) return null;

  final lastSep = s.lastIndexOf(RegExp(r'[.,]'));
  if (lastSep != -1) {
    final sep = s[lastSep];
    final other = sep == '.' ? ',' : '.';
    final count = sep.allMatches(s).length;
    final head = s.substring(0, lastSep);
    final tail = s.substring(lastSep + 1);
    final isDecimal = count == 1 &&
        (s.contains(other) ||
            tail.length != 3 ||
            head.length > 3 ||
            head == '0' ||
            head.isEmpty);
    s = isDecimal
        ? '${head.replaceAll(RegExp(r'[.,]'), '')}.$tail'
        : s.replaceAll(RegExp(r'[.,]'), '');
  }
  final value = double.tryParse(s);
  return value == null ? null : (negative ? -value : value);
}

/// Tự chèn dấu phẩy hàng nghìn khi gõ. Với VND, dấu chấm người dùng gõ
/// ("50.000") được bỏ qua thay vì bị hiểu thành phần thập phân.
class MoneyInputFormatter extends TextInputFormatter {
  MoneyInputFormatter({this.decimals, this.emptyText = ''});

  /// Có cho nhập phần lẻ không (USD). Bỏ trống nghĩa là không.
  final bool Function()? decimals;
  final String emptyText;

  static final NumberFormat _whole = NumberFormat('#,##0', 'en_US');

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    if (text.isEmpty) return _value(emptyText);

    final fresh = oldValue.text.isEmpty || oldValue.text == '0';
    if (fresh && text.length > oldValue.text.length + 1) {
      // Dán hoặc tự điền cả con số: có thể mang định dạng bất kỳ.
      final pasted = parseMoney(text);
      if (pasted == null) return oldValue;
      return _value(_format(pasted.abs()));
    }

    if (decimals?.call() ?? false) {
      final clean = text.replaceAll(RegExp(r'[^0-9.]'), '');
      final dot = clean.indexOf('.');
      if (dot != -1) {
        if (clean.indexOf('.', dot + 1) != -1) return oldValue;
        final fraction = clean.substring(dot + 1);
        return _value('${_whole.format(int.tryParse(clean.substring(0, dot)) ?? 0)}'
            '.${fraction.length > 2 ? fraction.substring(0, 2) : fraction}');
      }
    }
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    final value = int.tryParse(digits);
    if (value == null) return digits.isEmpty ? _value(emptyText) : oldValue;
    return _value(_whole.format(value));
  }

  String _format(double value) {
    if (!(decimals?.call() ?? false) || value == value.roundToDouble()) {
      return _whole.format(value.round());
    }
    return NumberFormat('#,##0.##', 'en_US').format(value);
  }

  TextEditingValue _value(String text) => TextEditingValue(
      text: text, selection: TextSelection.collapsed(offset: text.length));
}

/// Số tiền tìm thấy trong một câu, kèm vị trí để tách khỏi phần ghi chú.
class AmountMatch {
  const AmountMatch(this.value, this.start, this.end);
  final double value;
  final int start;
  final int end;

  String removeFrom(String input) =>
      '${input.substring(0, start)} ${input.substring(end)}';
}

const _number = r'\d{1,3}(?:[.,]\d{3})+(?!\d)|\d+(?:[.,]\d+)?';
const _notLetter = r'(?![a-zà-ỹ])';
final _billion =
    RegExp('($_number)\\s*(?:tỷ|tỉ|ty)$_notLetter', caseSensitive: false);
final _million = RegExp(
    '($_number)\\s*(?:triệu|trieu|tr|củ)'
    '(?:\\s*(\\d+)\\s*(?:k|nghìn|nghin|ngàn|ngan)$_notLetter' // 1tr200k
    '|\\s*(rưỡi|ruoi)' // 2 triệu rưỡi
    '|(\\d{1,3})(?!\\d)' // 1tr5, 1tr250
    '|\\s+(\\d{1,3})\\s*\$' // 1 triệu 2 (cuối câu)
    '|$_notLetter)',
    caseSensitive: false);
final _thousand = RegExp(
    '($_number)\\s*(?:k|nghìn|nghin|ngàn|ngan|cành)$_notLetter',
    caseSensitive: false);
final _dong =
    RegExp('($_number)\\s*(?:đồng|dong|đ|vnd|vnđ)$_notLetter', caseSensitive: false);
// Không lấy ngày tháng (29/12/2026) hay số điện thoại có gạch nối.
final _bare = RegExp(
    r'(?<![\d/\-.,])(\d{1,3}(?:[.,]\d{3})+|\d{4,})(?![\d/\-])');

/// Tìm số tiền trong câu nói/chat tiếng Việt: "1,5tr", "1tr5", "50.000đ", "35k"...
AmountMatch? findVndAmount(String input) {
  var m = _billion.firstMatch(input);
  if (m != null) {
    return AmountMatch(_scaled(m.group(1)!) * 1e9, m.start, m.end);
  }
  m = _million.firstMatch(input);
  if (m != null) {
    var value = _scaled(m.group(1)!) * 1e6;
    final digits = m.group(4) ?? m.group(5);
    if (m.group(2) != null) {
      value += double.parse(m.group(2)!) * 1000;
    } else if (m.group(3) != null) {
      value += 500000;
    } else if (digits != null) {
      value += double.parse('0.$digits') * 1e6;
    }
    return AmountMatch(value.roundToDouble(), m.start, m.end);
  }
  m = _thousand.firstMatch(input);
  if (m != null) {
    return AmountMatch(
        (parseMoney(m.group(1)) ?? 0) * 1000, m.start, m.end);
  }
  m = _dong.firstMatch(input) ?? _bare.firstMatch(input);
  if (m != null) {
    return AmountMatch(parseMoney(m.group(1)) ?? 0, m.start, m.end);
  }
  return null;
}

/// Trước "triệu"/"tỷ", một dấu phân cách luôn là phần thập phân.
double _scaled(String number) =>
    double.tryParse(number.replaceAll(',', '.')) ?? parseMoney(number) ?? 0;
