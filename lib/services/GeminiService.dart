import 'dart:convert';
import 'package:http/http.dart' as http;
import '../model/GroupModel.dart';
import '../model/WalletModel.dart';
import 'SmartCategorizerService.dart';
import 'api_config.dart';
import 'api_service.dart';

enum ChatIntent { addTransaction, queryTransactions, createWallet }

class TransactionExtracted {
  double amount;
  final int groupId;
  final String type;
  final String note;
  final bool isRealTransaction;
  final DateTime date;
  final ChatIntent intent;
  final DateTime? queryDateFrom;
  final DateTime? queryDateTo;
  final String currency;
  final int walletId;
  final String? walletName;
  final double walletBalance;
  final String? aiReply;

  TransactionExtracted({
    required this.amount,
    required this.groupId,
    required this.type,
    required this.note,
    required this.isRealTransaction,
    DateTime? date,
    this.intent = ChatIntent.addTransaction,
    this.queryDateFrom,
    this.queryDateTo,
    this.currency = 'VND',
    this.walletId = 0,
    this.walletName,
    this.walletBalance = 0,
    this.aiReply,
  }) : date = date ?? DateTime.now();

  factory TransactionExtracted.fromJson(Map<String, dynamic> json) {
    ChatIntent intent;
    final intentStr = json['intent']?.toString() ?? '';
    if (intentStr == 'queryTransactions') {
      intent = ChatIntent.queryTransactions;
    } else if (intentStr == 'createWallet') {
      intent = ChatIntent.createWallet;
    } else {
      intent = ChatIntent.addTransaction;
    }

    return TransactionExtracted(
      amount: _parseDouble(json['amount']),
      groupId: _parseInt(json['groupId'], 1),
      type: json['type']?.toString() ?? 'expense',
      note: json['note']?.toString() ?? '',
      isRealTransaction: _parseBool(json['isRealTransaction'], true),
      date: json['date'] != null
          ? DateTime.tryParse(json['date'].toString())
          : null,
      currency: json['currency']?.toString().toUpperCase() ?? 'VND',
      walletId: _parseInt(json['walletId'], 0),
      intent: intent,
      queryDateFrom: json['queryDateFrom'] != null
          ? DateTime.tryParse(json['queryDateFrom'].toString())
          : null,
      queryDateTo: json['queryDateTo'] != null
          ? DateTime.tryParse(json['queryDateTo'].toString())
          : null,
      walletName: json['walletName']?.toString(),
      walletBalance: _parseDouble(json['walletBalance']),
      aiReply: json['personaReply']?.toString() ?? json['aiReply']?.toString(),
    );
  }

  static double _parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) {
      final cleaned = value.replaceAll(RegExp(r'[^0-9.]'), '');
      return double.tryParse(cleaned) ?? 0.0;
    }
    return 0.0;
  }

  static int _parseInt(dynamic value, int defaultValue) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) {
      return int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), '')) ??
          defaultValue;
    }
    return defaultValue;
  }

  static bool _parseBool(dynamic value, bool defaultValue) {
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true';
    return defaultValue;
  }
}

class ChatParseBatchResult {
  final List<TransactionExtracted> items;
  final String? aiReply;

  const ChatParseBatchResult({
    required this.items,
    this.aiReply,
  });
}

class GeminiService {
  static const double usdToVndRate = 26294.0;

  /// Phân tích ĐA GIAO DỊCH trong cùng 1 câu chat (vd: "bữa tối 100k, mua sắm 400k")
  /// kết hợp giọng điệu 3 Tính cách Mochi AI và mô hình ML 3 tầng khi Offline.
  static Future<ChatParseBatchResult> parseMultipleTransactions(
    String userInput,
    List<GroupModel> groups,
    List<WalletModel> wallets,
    String locale,
    String currentCurrency, {
    String personaCode = 'cheerleader',
    List<Map<String, dynamic>>? mlHistory,
    bool skipRemoteForTest = false,
  }) async {
    final trimmed = userInput.trim();
    final lower = trimmed.toLowerCase();

    if (trimmed.isEmpty) {
      return const ChatParseBatchResult(items: []);
    }

    // 1. Query intent
    if (_isQueryIntent(lower)) {
      final dateRange = _extractDateRange(lower);
      return ChatParseBatchResult(
        items: [
          TransactionExtracted(
            amount: 0,
            groupId: 0,
            type: '',
            note: '',
            isRealTransaction: false,
            intent: ChatIntent.queryTransactions,
            queryDateFrom: dateRange['from'],
            queryDateTo: dateRange['to'],
          ),
        ],
      );
    }

    // 2. Create wallet intent
    final localWalletResult = _parseCreateWallet(lower);
    if (localWalletResult != null) {
      return ChatParseBatchResult(items: [localWalletResult]);
    }

    // 3. Try Gemini Cloud / Proxy (supports returning multiple items + personaReply)
    if (!skipRemoteForTest) {
      try {
        final remoteBatch = await _tryGeminiBatchAPI(
          trimmed,
          groups,
          wallets,
          locale,
          currentCurrency,
          personaCode: personaCode,
        );
        if (remoteBatch != null && remoteBatch.items.isNotEmpty) {
          return remoteBatch;
        }
      } catch (_) {}
    }

    // 4. Local Multi-Transaction Splitter + 3-Layer ML Categorizer
    final segments = splitMultiTransactionSegments(trimmed);
    final extractedItems = <TransactionExtracted>[];

    for (final seg in segments) {
      final item = await _parseSingleSegmentLocallyWithMl(
        seg,
        groups,
        wallets,
        mlHistory: mlHistory,
      );
      if (item != null && item.isRealTransaction && item.amount > 0) {
        extractedItems.add(item);
      }
    }

    if (extractedItems.isNotEmpty) {
      return ChatParseBatchResult(items: extractedItems);
    }

    // Non-transaction / greeting fallback
    return ChatParseBatchResult(
      items: [
        TransactionExtracted(
          amount: 0,
          groupId: groups.isNotEmpty ? groups.first.id : 1,
          type: 'expense',
          note: trimmed,
          isRealTransaction: false,
        ),
      ],
    );
  }

  /// Tách thông minh câu nhập có nhiều khoản thu/chi:
  /// Ví dụ: "bữa tối 100k, mua sắm 400k" -> ["bữa tối 100k", "mua sắm 400k"]
  /// Không tách nhầm dấu phẩy thập phân như "1,5 triệu"!
  static List<String> splitMultiTransactionSegments(String raw) {
    // Tách theo dấu phẩy/chấm phẩy/xuống dòng khi phía trước không phải số lẻ kiểu "1,5tr"
    final normalized = raw
        .replaceAllMapped(
          RegExp(
            r'(\d),(\d+\s*(?:tr|triệu|củ|k|ngàn|nghìn))',
            caseSensitive: false,
          ),
          (m) => '${m.group(1)}.${m.group(2)}',
        )
        .replaceAll(
          RegExp(r'\s+(?:và|rồi|với thêm)\s+', caseSensitive: false),
          ' | ',
        );

    final parts = normalized
        .split(RegExp(r'[;\n|]|,\s*(?=[^\d])'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    if (parts.length <= 1) return [raw.trim()];

    // Chỉ coi là đa giao dịch nếu có >= 2 vế thực sự chứa con số tiền
    final partsWithAmount =
        parts.where((p) => _extractAmount(p.toLowerCase()) > 0).toList();
    if (partsWithAmount.length >= 2) {
      return partsWithAmount;
    }
    return [raw.trim()];
  }

  // ========================
  // BACKWARDS-COMPATIBLE SINGLE ENTRY
  // ========================
  static Future<TransactionExtracted?> parseTransactionText(
    String userInput,
    List<GroupModel> groups,
    List<WalletModel> wallets,
    String locale,
    String currentCurrency,
  ) async {
    final batch = await parseMultipleTransactions(
      userInput,
      groups,
      wallets,
      locale,
      currentCurrency,
    );
    return batch.items.isNotEmpty ? batch.items.first : null;
  }

  static bool _isQueryIntent(String input) {
    const queryKeywords = [
      'liệt kê', 'liet ke', 'những khoản', 'nhung khoan',
      'có những gì', 'co nhung gi', 'đã chi', 'da chi',
      'đã thu', 'da thu', 'tổng chi', 'tong chi', 'tổng thu', 'tong thu',
      'xem lại', 'xem lai', 'bao nhiêu', 'bao nhieu',
      'chi những gì', 'chi nhung gi', 'thu những gì', 'thu nhung gi',
      'chi tiêu gì', 'chi tieu gi', 'giao dịch nào', 'giao dich nao',
      'khoản chi nào', 'khoan chi nao', 'khoản thu nào', 'khoan thu nao',
      'tổng kết', 'tong ket', 'thống kê', 'thong ke',
      'chi gì', 'chi gi', 'thu gì', 'thu gi', 'tiêu gì', 'tieu gi',
      'làm gì', 'lam gi', 'tốn gì', 'ton gi'
    ];
    return queryKeywords.any((kw) => input.contains(kw));
  }

  static Map<String, DateTime> _extractDateRange(String input) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (RegExp(r'hôm qua|hom qua').hasMatch(input)) {
      final yesterday = today.subtract(const Duration(days: 1));
      return {
        'from': yesterday,
        'to': yesterday.add(
            const Duration(hours: 23, minutes: 59, seconds: 59)),
      };
    }
    if (RegExp(r'hôm kia|hom kia').hasMatch(input)) {
      final d = today.subtract(const Duration(days: 2));
      return {
        'from': d,
        'to': d.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
      };
    }
    if (RegExp(r'hôm nay|hom nay').hasMatch(input)) {
      return {
        'from': today,
        'to': today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
      };
    }
    if (RegExp(r'tuần này|tuan nay').hasMatch(input)) {
      final startOfWeek = today.subtract(Duration(days: today.weekday - 1));
      return {
        'from': startOfWeek,
        'to': today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
      };
    }
    if (RegExp(r'tuần trước|tuan truoc').hasMatch(input)) {
      final startOfLastWeek = today.subtract(Duration(days: today.weekday + 6));
      final endOfLastWeek = today.subtract(Duration(days: today.weekday));
      return {
        'from': startOfLastWeek,
        'to': endOfLastWeek
            .add(const Duration(hours: 23, minutes: 59, seconds: 59)),
      };
    }
    if (RegExp(r'tháng này|thang nay').hasMatch(input)) {
      final startOfMonth = DateTime(now.year, now.month, 1);
      return {
        'from': startOfMonth,
        'to': today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
      };
    }
    if (RegExp(r'tháng trước|thang truoc').hasMatch(input)) {
      final startOfLastMonth = DateTime(now.year, now.month - 1, 1);
      final endOfLastMonth = DateTime(now.year, now.month, 0, 23, 59, 59);
      return {'from': startOfLastMonth, 'to': endOfLastMonth};
    }

    final specificDateMatch = RegExp(
            r'(?:ngày |ngay )?(\d{1,2})(?:\s*tháng\s*|\s*thang\s*|\s*/\s*)(\d{1,2})(?:\s*năm\s*|\s*nam\s*|\s*/\s*)?(\d{4})?')
        .firstMatch(input);
    if (specificDateMatch != null) {
      try {
        final day = int.parse(specificDateMatch.group(1)!);
        final month = int.parse(specificDateMatch.group(2)!);
        final year = specificDateMatch.group(3) != null
            ? int.parse(specificDateMatch.group(3)!)
            : now.year;
        final specificDate = DateTime(year, month, day);
        return {
          'from': specificDate,
          'to': specificDate
              .add(const Duration(hours: 23, minutes: 59, seconds: 59)),
        };
      } catch (_) {}
    }

    return {
      'from': today,
      'to': today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
    };
  }

  static Future<ChatParseBatchResult?> _tryGeminiBatchAPI(
    String userInput,
    List<GroupModel> groups,
    List<WalletModel> wallets,
    String locale,
    String currentCurrency, {
    required String personaCode,
  }) async {
    // 1. Ưu tiên Backend AI Proxy
    if (await ApiService.instance.hasToken()) {
      try {
        final proxyRes = await ApiService.instance.post(
          ApiConfig.aiParseTransaction,
          {
            'userInput': userInput,
            'groups': groups
                .map((g) => {'id': g.id, 'name': g.name, 'type': g.type})
                .toList(),
            'wallets':
                wallets.map((w) => {'id': w.id, 'name': w.name}).toList(),
            'locale': locale,
            'currentCurrency': currentCurrency,
            'persona': personaCode,
          },
        );
        if (proxyRes['success'] == true && proxyRes['data']?['result'] != null) {
          return _decodeGeminiResultPayload(proxyRes['data']['result']);
        }
      } catch (_) {}
    }

    // 2. Fallback Local Dev --dart-define=GEMINI_API_KEY=...
    const definedKey = String.fromEnvironment('GEMINI_API_KEY');
    final rawKey = definedKey.replaceAll('"', '').replaceAll("'", '').trim();
    if (rawKey.isEmpty) return null;

    final groupsMapping =
        groups.map((g) => '${g.id}: ${g.name} (${g.type})').join('\n');
    final walletsMapping =
        wallets.map((w) => '${w.id}: ${w.name}').join('\n');

    final personaInstruction = personaCode == 'strict_mom'
        ? 'Nhập vai "Mẹ Hay Cằn Nhằn": hài hước, nghiêm khắc đáng yêu, hay xót tiền khi con tiêu hoang.'
        : personaCode == 'wise_advisor'
            ? 'Nhập vai "Người Cố Vấn Thông Thái": điềm tĩnh, chuyên nghiệp, nhận xét ngắn gọn sắc bén.'
            : 'Nhập vai "Cổ Động Viên Ủng Hộ": vui vẻ, ấm áp, khích lệ tích cực.';

    final prompt = '''
Bạn là trợ lý tài chính Mochi AI. $personaInstruction
Hãy bóc tách câu nói của người dùng (có thể chứa 1 hoặc NHIỀU giao dịch, vd: "bữa tối 100k, mua sắm 400k") thành ĐÚNG 1 JSON OBJECT:
{
  "personaReply": "Câu phản hồi ngắn 1-2 câu đúng tính cách được giao",
  "items": [
    {
      "intent": "addTransaction" | "queryTransactions" | "createWallet",
      "amount": number,
      "currency": "VND" | "USD",
      "groupId": number,
      "walletId": number,
      "type": "expense" | "income",
      "note": "ghi chú gọn",
      "isRealTransaction": boolean,
      "date": "${DateTime.now().toIso8601String()}"
    }
  ]
}
Danh sách danh mục:
$groupsMapping

Danh sách ví:
$walletsMapping

Mặc định tiền tệ: "$currentCurrency". Không tự nhân tỷ giá.
Câu nói người dùng: "$userInput"
''';

    const attempts = [
      {'version': 'v1beta', 'model': 'gemini-2.5-flash'},
      {'version': 'v1beta', 'model': 'gemini-2.0-flash'},
    ];

    for (final attempt in attempts) {
      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/${attempt['version']}/models/${attempt['model']}:generateContent?key=$rawKey',
      );
      try {
        final response = await http
            .post(
              url,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'contents': [
                  {
                    'parts': [
                      {'text': prompt}
                    ]
                  }
                ],
                'generationConfig': {'responseMimeType': 'application/json'},
              }),
            )
            .timeout(const Duration(seconds: 14));

        if (response.statusCode == 200) {
          final jsonBody = jsonDecode(response.body);
          final text =
              jsonBody['candidates']?[0]?['content']?['parts']?[0]?['text'];
          if (text != null && text.toString().isNotEmpty) {
            final cleaned = text
                .toString()
                .replaceAll('```json', '')
                .replaceAll('```', '')
                .trim();
            return _decodeGeminiResultPayload(jsonDecode(cleaned));
          }
        }
      } catch (_) {}
    }
    return null;
  }

  static ChatParseBatchResult? _decodeGeminiResultPayload(dynamic decoded) {
    if (decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      final reply = map['personaReply']?.toString();
      if (map['items'] is List) {
        final list = (map['items'] as List)
            .whereType<Map>()
            .map((e) {
              final item =
                  TransactionExtracted.fromJson(Map<String, dynamic>.from(e));
              if (item.currency == 'USD') {
                item.amount = item.amount * usdToVndRate;
              }
              return item;
            })
            .toList();
        return ChatParseBatchResult(items: list, aiReply: reply);
      }
      final single = TransactionExtracted.fromJson(map);
      if (single.currency == 'USD') {
        single.amount = single.amount * usdToVndRate;
      }
      return ChatParseBatchResult(items: [single], aiReply: reply ?? single.aiReply);
    }
    return null;
  }

  static Future<TransactionExtracted?> _parseSingleSegmentLocallyWithMl(
    String userInput,
    List<GroupModel> groups,
    List<WalletModel> wallets, {
    List<Map<String, dynamic>>? mlHistory,
  }) async {
    final input = userInput.toLowerCase().trim();
    if (input.isEmpty) return null;

    final amount = _extractAmount(input);
    if (amount <= 0) {
      return TransactionExtracted(
        amount: 0,
        groupId: groups.isNotEmpty ? groups.first.id : 1,
        type: 'expense',
        note: userInput,
        isRealTransaction: false,
      );
    }

    final matchedWalletInfo = _matchWalletAndCleanInput(input, wallets);
    final walletId = matchedWalletInfo['walletId'] as int;
    final cleanedInput = matchedWalletInfo['cleanedInput'] as String;
    final note = _extractNote(cleanedInput);
    final date = _extractDate(cleanedInput);

    // Kiểm tra trước xem có phải khoản THU NHẬP không (lương, thưởng, lãi, bán đồ...)
    final keywordMatched = _matchGroup(input, groups);
    GroupModel finalGroup = keywordMatched;

    if (keywordMatched.type != 'income') {
      // Áp dụng Mô hình Học máy 3 Tầng (User Habit Memory -> TF-IDF Naive Bayes -> Prior)
      try {
        final mlPred = await SmartCategorizerService.predictWithConfidence(
          note.isNotEmpty ? note : cleanedInput,
          groups,
          history: mlHistory,
        );
        if (mlPred != null) {
          final found = groups.cast<GroupModel?>().firstWhere(
                (g) => g?.id == mlPred.groupId,
                orElse: () => null,
              );
          if (found != null) {
            finalGroup = found;
          }
        }
      } catch (_) {}
    }

    return TransactionExtracted(
      amount: amount,
      groupId: finalGroup.id,
      type: finalGroup.type ?? 'expense',
      note: note,
      isRealTransaction: true,
      date: date,
      walletId: walletId,
    );
  }

  static DateTime _extractDate(String input) {
    final now = DateTime.now();
    if (RegExp(r'ngày mai|ngay mai').hasMatch(input)) {
      return DateTime(now.year, now.month, now.day + 1, now.hour, now.minute);
    }
    if (RegExp(r'ngày kia|ngay kia|ngày mốt|ngay mot').hasMatch(input)) {
      return DateTime(now.year, now.month, now.day + 2, now.hour, now.minute);
    }
    if (RegExp(r'hôm qua|hom qua|tối qua|toi qua').hasMatch(input)) {
      return DateTime(now.year, now.month, now.day - 1, now.hour, now.minute);
    }
    if (RegExp(r'hôm kia|hom kia').hasMatch(input)) {
      return DateTime(now.year, now.month, now.day - 2, now.hour, now.minute);
    }
    if (RegExp(r'tuần trước|tuan truoc').hasMatch(input)) {
      return now.subtract(const Duration(days: 7));
    }
    return now;
  }

  static double _extractAmount(String input) {
    final patterns = [
      RegExp(
        r'(\d+[\.,]?\d*)\s*(?:triệu|trieu|tr|củ)(?![a-zà-ỹ])',
        caseSensitive: false,
      ),
      RegExp(
        r'(\d+[\.,]?\d*)\s*(?:k|nghìn|nghin|ngàn|ngan|cành)(?![a-zà-ỹ])',
        caseSensitive: false,
      ),
      RegExp(
        r'(\d+[\.,]?\d*)\s*(?:đồng|dong|đ|vnd|vnđ)(?![a-zà-ỹ])',
        caseSensitive: false,
      ),
      RegExp(r'(\d{4,})', caseSensitive: false),
    ];

    const multipliers = [1000000.0, 1000.0, 1.0, 1.0];

    for (int i = 0; i < patterns.length; i++) {
      final match = patterns[i].firstMatch(input);
      if (match != null) {
        final numStr = match.group(1)!.replaceAll(',', '.');
        final value = double.tryParse(numStr) ?? 0;
        return value * multipliers[i];
      }
    }

    final anyNumber = RegExp(r'(\d+)').firstMatch(input);
    if (anyNumber != null) {
      final value = double.tryParse(anyNumber.group(1)!) ?? 0;
      if (value > 0 && value < 1000) {
        return value * 1000;
      }
      return value;
    }

    return 0;
  }

  static GroupModel _matchGroup(String input, List<GroupModel> groups) {
    const keywordMap = {
      'Ăn uống': [
        'ăn', 'an', 'bữa', 'bua', 'cơm', 'com', 'phở', 'pho', 'bún', 'bun',
        'mì', 'mi', 'cafe', 'cà phê', 'ca phe', 'trà', 'tra', 'uống', 'uong',
        'nhậu', 'nhau', 'lẩu', 'lau', 'bia', 'rượu', 'bánh', 'banh',
        'sáng', 'trưa', 'tối', 'pizza', 'burger', 'xôi',
      ],
      'Di chuyển': [
        'xăng', 'xang', 'taxi', 'grab', 'bus', 'gửi xe', 'gui xe',
        'vé xe', 'tàu', 'máy bay', 'đi lại', 'đổ xăng', 'be ',
      ],
      'Mua sắm': [
        'mua', 'sắm', 'sam', 'shopping', 'quần', 'áo', 'giày',
        'dép', 'túi', 'váy', 'shopee', 'lazada', 'siêu thị',
      ],
      'Sức khỏe': [
        'thuốc', 'bệnh viện', 'khám', 'bác sĩ', 'y tế', 'gym', 'yoga',
      ],
      'Giải trí': [
        'xem phim', 'phim', 'game', 'giải trí', 'karaoke', 'du lịch',
        'netflix', 'spotify',
      ],
      'Tiền nhà': ['thuê nhà', 'tiền nhà', 'tiền trọ', 'phòng trọ'],
      'Tiền điện': ['tiền điện', 'tien dien', 'evn'],
      'Tiền nước': ['tiền nước', 'tien nuoc', 'cấp nước'],
      'Tiền internet': ['internet', 'wifi', 'mạng', 'cáp quang'],
      'Tiền điện thoại': ['điện thoại', 'nạp tiền', 'nạp thẻ', '4g', '5g'],
      'Tiền học': ['học phí', 'tiền học', 'sách', 'khóa học'],
      'Lương': ['lương', 'luong', 'salary'],
      'Thưởng': ['thưởng', 'thuong', 'bonus'],
      'Lãi': ['lãi', 'lợi nhuận', 'cổ tức'],
      'Bán đồ': ['bán đồ', 'thanh lý'],
    };

    String? bestGroupName;
    int bestScore = 0;

    keywordMap.forEach((groupName, kws) {
      int score = 0;
      for (final keyword in kws) {
        if (input.contains(keyword)) {
          score += keyword.length;
        }
      }
      if (score > bestScore) {
        bestScore = score;
        bestGroupName = groupName;
      }
    });

    if (bestGroupName != null) {
      final match = groups.cast<GroupModel?>().firstWhere(
            (g) => g?.name == bestGroupName,
            orElse: () => null,
          );
      if (match != null) return match;
    }

    final defaultGroup = groups.cast<GroupModel?>().firstWhere(
          (g) => g?.name == 'Tiền khác' && g?.type == 'expense',
          orElse: () => groups.isNotEmpty ? groups.first : null,
        );
    return defaultGroup ?? GroupModel(1, 0, name: 'Khác', type: 'expense');
  }

  static String _extractNote(String input) {
    String note = input
        .replaceAll(
            RegExp(
                r'\d+[\.,]?\d*\s*(?:triệu|tr|củ|k|nghìn|ngàn|cành|đồng|dong|đ|vnd|vnđ)',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\d{4,}'), '')
        .replaceAll(
            RegExp(r'\bhết\b|\btốn\b|\bmất\b|\bchi\b|\btiêu\b',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\bhôm nay\b|\bsáng nay\b|\bchiều nay\b|\btối nay\b|\bhôm qua\b|\btối qua\b',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\b(bằng|từ|vào) ví\b.*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (note.isEmpty) {
      note = input.replaceAll(RegExp(r'[\d]+[kK]?'), '').trim();
    }
    if (note.isEmpty) note = input;

    // Viết hoa chữ cái đầu cho đẹp trên thẻ giao dịch
    return note[0].toUpperCase() + note.substring(1);
  }

  static Map<String, dynamic> _matchWalletAndCleanInput(
      String input, List<WalletModel> wallets) {
    int walletId = 0;
    String cleanedInput = input;

    final sortedWallets = List<WalletModel>.from(wallets)
      ..sort((a, b) => (b.name?.length ?? 0).compareTo(a.name?.length ?? 0));

    for (final wallet in sortedWallets) {
      if (wallet.name == null || wallet.name!.isEmpty) continue;
      final walletNameLower = wallet.name!.toLowerCase();
      if (input.contains(walletNameLower)) {
        walletId = wallet.id;
        cleanedInput = input.replaceAll(walletNameLower, '').trim();
        break;
      }
    }

    return {
      'walletId': walletId,
      'cleanedInput': cleanedInput,
    };
  }

  static TransactionExtracted? _parseCreateWallet(String input) {
    final createWalletPatterns = [
      RegExp(r'^(?:tạo|tao|thêm|them|mở|mo|lập|lap)\s+(?:ví|vi)\s+(.+)',
          caseSensitive: false),
      RegExp(r'^create\s+wallet\s+(.+)', caseSensitive: false),
      RegExp(r'^new\s+wallet\s+(.+)', caseSensitive: false),
    ];

    for (final pattern in createWalletPatterns) {
      final match = pattern.firstMatch(input);
      if (match != null) {
        final remaining = match.group(1)!.trim();
        double balance = 0;
        String walletName = remaining;

        final balancePatterns = [
          RegExp(r'(?:số dư|so du|balance)?\s*(\d+[\.,]?\d*)\s*(?:triệu|tr)',
              caseSensitive: false),
          RegExp(
              r'(?:số dư|so du|balance)?\s*(\d+[\.,]?\d*)\s*(?:k|nghìn|ngàn|ngan|nghin)',
              caseSensitive: false),
          RegExp(
              r'(?:số dư|so du|balance)?\s*(\d+[\.,]?\d*)\s*(?:đồng|dong|đ|vnd|vnđ)',
              caseSensitive: false),
          RegExp(r'(?:số dư|so du|balance)?\s*(\d{4,})', caseSensitive: false),
        ];
        const balanceMultipliers = [1000000.0, 1000.0, 1.0, 1.0];

        for (int i = 0; i < balancePatterns.length; i++) {
          final balanceMatch = balancePatterns[i].firstMatch(remaining);
          if (balanceMatch != null) {
            final numStr = balanceMatch.group(1)!.replaceAll(',', '.');
            balance = (double.tryParse(numStr) ?? 0) * balanceMultipliers[i];
            walletName =
                remaining.replaceAll(balanceMatch.group(0)!, '').trim();
            walletName = walletName
                .replaceAll(
                    RegExp(r'\b(?:số dư|so du|balance|với|voi|có|co)\b',
                        caseSensitive: false),
                    '')
                .trim();
            break;
          }
        }

        if (walletName.isEmpty) walletName = remaining;

        return TransactionExtracted(
          amount: 0,
          groupId: 0,
          type: '',
          note: '',
          isRealTransaction: true,
          intent: ChatIntent.createWallet,
          walletName: walletName,
          walletBalance: balance,
        );
      }
    }
    return null;
  }
}
