import 'package:flutter_test/flutter_test.dart';
import 'package:onemorecoin/model/GroupModel.dart';
import 'package:onemorecoin/model/WalletModel.dart';
import 'package:onemorecoin/services/GeminiService.dart';
import 'package:onemorecoin/services/QrInvoiceParserService.dart';
import 'package:onemorecoin/services/ReceiptOcrService.dart';
import 'package:onemorecoin/services/StreakGamificationService.dart';
import 'package:onemorecoin/utils/ai_persona_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleGroups = <GroupModel>[
    GroupModel(1, 1, name: 'Ăn uống', type: 'expense'),
    GroupModel(2, 1, name: 'Di chuyển', type: 'expense'),
    GroupModel(3, 1, name: 'Mua sắm', type: 'expense'),
    GroupModel(5, 1, name: 'Giải trí', type: 'expense'),
    GroupModel(12, 1, name: 'Lương', type: 'income'),
    GroupModel(13, 1, name: 'Thưởng', type: 'income'),
  ];

  final sampleWallets = <WalletModel>[
    WalletModel(1, name: 'Chi Tiêu Hàng Ngày', balance: 5000000, currency: 'VND'),
    WalletModel(2, name: 'Tiết Kiệm', balance: 10000000, currency: 'VND'),
  ];

  group('Phase 4 - Multi-Transaction NLP & AI Memory Tests', () {
    test('Parses "bữa tối 100k, mua sắm 400k" into 2 accurate transactions', () async {
      final res = await GeminiService.parseMultipleTransactions(
        'bữa tối 100k, mua sắm 400k',
        sampleGroups,
        sampleWallets,
        'vi',
        'VND',
        skipRemoteForTest: true,
      );

      expect(res.items.length, 2);
      expect(res.items[0].amount, 100000);
      expect(res.items[0].groupId, 1); // Ăn uống
      expect(res.items[0].type, 'expense');

      expect(res.items[1].amount, 400000);
      expect(res.items[1].groupId, 3); // Mua sắm
      expect(res.items[1].type, 'expense');
    });

    test('Preserves decimal comma in "1,5 triệu" while splitting 3 items', () async {
      final res = await GeminiService.parseMultipleTransactions(
        'highlands 55k rồi đổ xăng 70k và nhận thưởng 1,5 triệu',
        sampleGroups,
        sampleWallets,
        'vi',
        'VND',
        skipRemoteForTest: true,
      );

      expect(res.items.length, 3);
      expect(res.items[0].amount, 55000);
      expect(res.items[0].groupId, 1); // Ăn uống
      expect(res.items[1].amount, 70000);
      expect(res.items[1].groupId, 2); // Di chuyển
      expect(res.items[2].amount, 1500000);
      expect(res.items[2].groupId, 13); // Thưởng
      expect(res.items[2].type, 'income');
    });

    test('Respects AI Memory Layer 1 custom learned rule', () async {
      final customHistory = [
        {'note': 'quán a mập', 'groupId': 5},
        {'note': 'quán a mập cuối tuần', 'groupId': 5},
      ];

      final res = await GeminiService.parseMultipleTransactions(
        'quán a mập 120k',
        sampleGroups,
        sampleWallets,
        'vi',
        'VND',
        mlHistory: customHistory,
        skipRemoteForTest: true,
      );

      expect(res.items.length, 1);
      expect(res.items.first.amount, 120000);
      expect(res.items.first.groupId, 5); // Giải trí (learned from AI Memory!)
    });
  });

  group('Phase 1 & 4 - Mochi AI 3 Personas Tests', () {
    test('Generates distinct replies across Cheerleader, Strict Mom & Wise Advisor', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = AiPersonaProvider();
      final sampleItems = [
        {'amount': 350000.0, 'type': 'expense', 'groupName': 'Mua sắm'},
      ];
      String fmt(double v) => '${v.toInt()} đ';

      await provider.setPersona(AiPersona.cheerleader);
      final cheerReply = provider.buildTransactionReply(
        items: sampleItems,
        formatMoney: fmt,
      );

      await provider.setPersona(AiPersona.strictMom);
      final momReply = provider.buildTransactionReply(
        items: sampleItems,
        formatMoney: fmt,
      );

      await provider.setPersona(AiPersona.wiseAdvisor);
      final advisorReply = provider.buildTransactionReply(
        items: sampleItems,
        formatMoney: fmt,
      );

      expect(cheerReply, isNot(equals(momReply)));
      expect(momReply, isNot(equals(advisorReply)));
      expect(momReply.contains('350000 đ'), isTrue);
    });
  });

  group('Phase 5 - Streak, Coin Calendar & Savings Island Unlock Tests', () {
    test('Computes consecutive streak, grace window & island unlocks accurately', () {
      SharedPreferences.setMockInitialValues({});
      final service = StreakGamificationService();

      final refNow = DateTime(2026, 11, 26, 14, 0);
      final keys = {
        '2026-11-20',
        '2026-11-23',
        '2026-11-24',
        '2026-11-25',
        '2026-11-26',
      };

      final stats = StreakGamificationService.computeFromDateKeys(
        keys,
        now: refNow,
      );

      expect(stats.currentStreak, 4); // 23, 24, 25, 26
      expect(stats.bestStreak, 4);
      expect(stats.totalLoggedDays, 5);
      expect(stats.loggedToday, isTrue);
      expect(stats.timeUntilReset.inHours, greaterThanOrEqualTo(33));

      // 5 total logged days should unlock 0, 1, 3, 5-day items, while 7-day house stays locked
      final pond = StreakGamificationService.islandCatalog
          .firstWhere((e) => e.id == 'pond_bridge');
      final house = StreakGamificationService.islandCatalog
          .firstWhere((e) => e.id == 'red_roof_house');

      expect(service.isItemUnlocked(pond, stats), isTrue);
      expect(service.isItemUnlocked(house, stats), isFalse);

      // Demo preview toggle unlocks all items immediately
      service.setPreviewAll(true);
      expect(service.isItemUnlocked(house, stats), isTrue);
      service.setPreviewAll(false);

      // Spending milestone progression: 900.000đ builds 3/3 on Island 1 and 2/3 on Island 2, migrating Mochi to Island 2 (index 1)!
      final statsWithSpending = StreakGamificationService.computeFromDateKeys(
        {'2026-11-26'},
        now: refNow,
        totalExpenseVnd: 900000,
      );
      expect(service.unlockedStageCountForIsland(0, statsWithSpending), 3);
      expect(service.unlockedStageCountForIsland(1, statsWithSpending), 2);
      expect(service.unlockedStageCountForIsland(2, statsWithSpending), 0);
      expect(service.activeMochiIslandIndex(statsWithSpending), 1);

      // Every single tap of advanceDemoStage strictly builds +1 new item immediately!
      final zeroStats = StreakGamificationService.computeFromDateKeys({}, now: refNow);
      expect(service.unlockedStageCountForIsland(0, zeroStats), 1); // Stage 1/3 (0đ)
      service.advanceDemoStage(zeroStats);
      expect(service.unlockedStageCountForIsland(0, zeroStats), 2); // Stage 2/3!
      service.advanceDemoStage(zeroStats);
      expect(service.unlockedStageCountForIsland(0, zeroStats), 3); // Stage 3/3!
      service.advanceDemoStage(zeroStats);
      expect(service.unlockedStageCountForIsland(1, zeroStats), 1); // Island 2 Stage 1/3 + Mochi migrates!
      expect(service.activeMochiIslandIndex(zeroStats), 1);
    });
  });

  group('Core Thesis Regression - VietQR EMVCo + Spatial OCR Fusion', () {
    test('Fuses static shop VietQR with restaurant OCR receipt (130.000đ)', () {
      final staticShopVietQr = QrInvoiceParserService.buildVietQr(
        bankBin: '970443',
        accountNumber: '1022333939',
        amountVnd: 0,
        merchantName: 'NGUYEN THI MINH NGOC',
      );
      const ocrReceipt = '''
NHÀ HÀNG CƠM GÀ
1 CƠM GÀ RANG GỪNG 1 65.000 65.000
2 CƠM BA CHỈ RANG TÔM 1 65.000 65.000
Tổng thanh toán 130.000đ
SHB - NGUYEN THI MINH NGOC - 1022333939
''';

      final qrRes = ReceiptOcrService.analyzeRawInput(staticShopVietQr);
      final ocrRes = OfflineReceiptResult.fromText(
        ocrReceipt,
        scanMethod: 'mlkit_spatial_ocr',
      );
      final fused = ReceiptOcrService.fuseQrAndOcr(qrRes, ocrRes);

      expect(fused.totalAmount, 130000);
      expect(fused.bankInfo, 'SHB • 1022333939');
    });
  });
}
