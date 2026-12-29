import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/services/ReceiptOcrService.dart';

void main() {
  test('extracts total, merchant and Vietnamese date', () {
    final result = OfflineReceiptResult.fromText(
      'Highlands Coffee\nĐịa chỉ: Hà Nội\nNgày 09/10/2026\n1 Cà phê 35.000\nTổng tiền: 35.000 đ',
    );
    expect(result.merchantName, 'Highlands Coffee');
    expect(result.transactionDate, DateTime(2026, 10, 9));
    expect(result.totalAmount, 35000);
  });

  test('accepts ISO date and rejects invalid dates', () {
    expect(
        OfflineReceiptResult.fromText('WinMart\n2026-10-09\nTotal: 120,000')
            .transactionDate,
        DateTime(2026, 10, 9));
    expect(OfflineReceiptResult.fromText('Shop\n31/02/2026').transactionDate,
        isNull);
  });

  test('does not concatenate multiple numbers on one line', () {
    expect(
        OfflineReceiptResult.fromText('Shop\nTổng tiền 2 25.000 50.000')
            .totalAmount,
        50000);
  });

  test('preserves the exact VND amount without rounding to thousands', () {
    expect(OfflineReceiptResult.fromText('Shop\nThanh toán: 35.650 đ').totalAmount,
        35650);
    expect(OfflineReceiptResult.fromText('Shop\nTổng cộng\n12,999 VND').totalAmount,
        12999);
    expect(OfflineReceiptResult.fromText('Shop\nTotal: 999 đ').totalAmount,
        999);
    expect(OfflineReceiptResult.fromText('Shop\nTotal: 1 đ').totalAmount,
        1);
  });

  test('reconstructs horizontal lines from 2D spatial bounding boxes and fixes OCR noise', () {
    final spatialLines = [
      const SpatialTextLine(
          text: 'PHÚC LONG COFFEE & TEA', top: 10, bottom: 32, left: 20, right: 240),
      const SpatialTextLine(
          text: 'Ngày 18 tháng 11 năm 2026', top: 45, bottom: 60, left: 20, right: 200),
      // Two columns on the same horizontal row (Y ~ 120..136)
      const SpatialTextLine(
          text: 'Thanh toán:', top: 120, bottom: 136, left: 20, right: 110),
      const SpatialTextLine(
          text: '65.O00 đ', top: 121, bottom: 137, left: 180, right: 260),
    ];
    final result = OfflineReceiptResult.fromText(
      'PHÚC LONG COFFEE & TEA\nThanh toán:\nTiền khách đưa: 100.000\n65.O00 đ',
      spatialLines: spatialLines,
    );
    expect(result.merchantName, 'PHÚC LONG COFFEE & TEA');
    expect(result.transactionDate, DateTime(2026, 11, 18));
    expect(result.totalAmount, 65000);
    expect(result.confidence, greaterThanOrEqualTo(0.9));
  });

  test('giữ số lẻ, tổng tiền lớn và vẫn lọc nhiễu', () {
    double total(String s) => OfflineReceiptResult.fromText(s).totalAmount;
    expect(total('WinMart\nTổng cộng: 187.450 đ'), 187450);
    expect(total('WinMart\nTổng cộng: 187.450'), 187450);
    expect(total('Shop\nTổng cộng: 150.000.000 đ'), 150000000);
    expect(total('Shop\nTổng tiền: 2.000 đ'), 2000);
    expect(total('Shop\nThanh toán 1295\nCơm 35.000'), 35000,
        reason: '1295 là nhiễu giờ 12:95');
  });

  test('QR key-value thật vẫn được nhận', () {
    final r = OfflineReceiptResult.fromText(
        'MST=0100109106;SOHD=00045821;NGAY=2026-11-25;TONGTIEN=185000;TEN=HIGHLANDS');
    expect(r.scanMethod, 'einvoice_qr');
    expect(r.totalAmount, 185000);
    expect(r.transactionDate, DateTime(2026, 11, 25));
  });
}
