import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AiPersona {
  cheerleader,
  strictMom,
  wiseAdvisor,
}

class AiPersonaMeta {
  final AiPersona persona;
  final String titleVi;
  final String titleEn;
  final String subtitleVi;
  final String badgeEmoji;
  final Color primaryColor;
  final Color softBgColor;

  const AiPersonaMeta({
    required this.persona,
    required this.titleVi,
    required this.titleEn,
    required this.subtitleVi,
    required this.badgeEmoji,
    required this.primaryColor,
    required this.softBgColor,
  });
}

class AiPersonaProvider extends ChangeNotifier {
  static const String assistantName = 'Mochi';

  static const Map<AiPersona, AiPersonaMeta> catalog = {
    AiPersona.cheerleader: AiPersonaMeta(
      persona: AiPersona.cheerleader,
      titleVi: 'Cổ Động Viên Ủng Hộ',
      titleEn: 'Supportive Cheerleader',
      subtitleVi:
          'Ấm áp, tích cực, luôn cổ vũ mỗi khi bạn ghi chép và tiết kiệm đều đặn.',
      badgeEmoji: '💖',
      primaryColor: Color(0xFFF472B6),
      softBgColor: Color(0xFFFDF2F8),
    ),
    AiPersona.strictMom: AiPersonaMeta(
      persona: AiPersona.strictMom,
      titleVi: 'Mẹ Hay Cằn Nhằn',
      titleEn: 'Strict Nagging Mom',
      subtitleVi:
          'Hài hước mà "thấm", sẵn sàng cầm dép nhắc nhở ngay khi bạn tiêu quá tay!',
      badgeEmoji: '🩴',
      primaryColor: Color(0xFFE56B6F),
      softBgColor: Color(0xFFFFF1F2),
    ),
    AiPersona.wiseAdvisor: AiPersonaMeta(
      persona: AiPersona.wiseAdvisor,
      titleVi: 'Người Cố Vấn Thông Thái',
      titleEn: 'Wise Financial Advisor',
      subtitleVi:
          'Điềm tĩnh, phân tích số liệu sắc bén và gợi ý tối ưu dòng tiền khoa học.',
      badgeEmoji: '🧐',
      primaryColor: Color(0xFF3B82F6),
      softBgColor: Color(0xFFEFF6FF),
    ),
  };

  AiPersona _persona = AiPersona.cheerleader;
  bool _hasSeenWelcome = false;
  final Set<String> _completedWizardUsers = {};
  String _financialGoal = 'Tiết kiệm nhiều hơn';
  String _cutbackCategory = 'Mua sắm trực tuyến';
  int _reminderHour = 20;
  int _reminderMinute = 0;
  bool _initialized = false;

  AiPersona get persona => _persona;
  AiPersonaMeta get meta => catalog[_persona]!;
  bool get hasSeenWelcome => _hasSeenWelcome;
  String get financialGoal => _financialGoal;
  String get cutbackCategory => _cutbackCategory;
  int get reminderHour => _reminderHour;
  int get reminderMinute => _reminderMinute;
  bool get initialized => _initialized;

  String get personaCode {
    switch (_persona) {
      case AiPersona.cheerleader:
        return 'cheerleader';
      case AiPersona.strictMom:
        return 'strict_mom';
      case AiPersona.wiseAdvisor:
        return 'wise_advisor';
    }
  }

  AiPersonaProvider() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedCode = prefs.getString('mochi_ai_persona') ?? 'cheerleader';
    _persona = _fromCode(savedCode);
    _hasSeenWelcome = prefs.getBool('mochi_seen_welcome_v1') ?? false;
    _financialGoal =
        prefs.getString('mochi_financial_goal') ?? 'Tiết kiệm nhiều hơn';
    _cutbackCategory =
        prefs.getString('mochi_cutback_category') ?? 'Mua sắm trực tuyến';
    _reminderHour = prefs.getInt('mochi_reminder_hour') ?? 20;
    _reminderMinute = prefs.getInt('mochi_reminder_minute') ?? 0;

    final list = prefs.getStringList('mochi_wizard_done_users') ?? const [];
    _completedWizardUsers
      ..clear()
      ..addAll(list);
    _initialized = true;
    notifyListeners();
  }

  static AiPersona _fromCode(String code) {
    switch (code) {
      case 'strict_mom':
        return AiPersona.strictMom;
      case 'wise_advisor':
        return AiPersona.wiseAdvisor;
      default:
        return AiPersona.cheerleader;
    }
  }

  Future<void> setPersona(AiPersona next) async {
    _persona = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mochi_ai_persona', personaCode);
  }

  Future<void> markWelcomeSeen() async {
    _hasSeenWelcome = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('mochi_seen_welcome_v1', true);
  }

  bool isWizardCompleted(String userKey) {
    final normalized = userKey.trim().isEmpty ? '__guest__' : userKey.trim();
    return _completedWizardUsers.contains(normalized);
  }

  Future<void> markWizardCompleted(String userKey) async {
    final normalized = userKey.trim().isEmpty ? '__guest__' : userKey.trim();
    _completedWizardUsers.add(normalized);
    _hasSeenWelcome = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('mochi_seen_welcome_v1', true);
    await prefs.setStringList(
      'mochi_wizard_done_users',
      _completedWizardUsers.toList(),
    );
  }

  Future<void> saveSurveyPreferences({
    String? goal,
    String? cutback,
    int? hour,
    int? minute,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (goal != null && goal.isNotEmpty) {
      _financialGoal = goal;
      await prefs.setString('mochi_financial_goal', goal);
    }
    if (cutback != null && cutback.isNotEmpty) {
      _cutbackCategory = cutback;
      await prefs.setString('mochi_cutback_category', cutback);
    }
    if (hour != null) {
      _reminderHour = hour;
      await prefs.setInt('mochi_reminder_hour', hour);
    }
    if (minute != null) {
      _reminderMinute = minute;
      await prefs.setInt('mochi_reminder_minute', minute);
    }
    notifyListeners();
  }

  /// Sinh câu chào & nhận xét thông minh trên Trang chủ dựa vào số liệu thật
  String buildHomeGreetingTip({
    required double periodIncome,
    required double periodExpense,
    required int streakDays,
  }) {
    final net = periodIncome - periodExpense;
    switch (_persona) {
      case AiPersona.cheerleader:
        if (periodExpense == 0 && periodIncome == 0) {
          return 'Hôm nay bạn có chi tiêu gì chưa? Kể cho Mochi nghe để giữ chuỗi $streakDays ngày nhé! ✨';
        }
        if (net >= 0) {
          return 'Quá đỉnh luôn! Dòng tiền kỳ này đang dương, tiếp tục phát huy nhé nhà vô địch! 💖';
        }
        return 'Bạn đang ghi chép rất chăm chỉ! Cùng Mochi cân đối nhẹ lại chi tiêu tuần này nha 💪';
      case AiPersona.strictMom:
        if (periodExpense == 0 && periodIncome == 0) {
          return 'Đi đâu cả ngày chưa thấy khai báo đồng nào thế hả? Ghi ngay kẻo quên! 🩴';
        }
        if (periodExpense > periodIncome && periodIncome > 0) {
          return 'Ối giời ơi thu chưa kịp ấm túi đã tiêu lố rồi! Bớt $_cutbackCategory lại ngay cho mẹ! 😤';
        }
        if (periodExpense >= 500000) {
          return 'Tiền chứ có phải lá mít đâu mà tiêu đều tay thế! Nhớ nhìn kỹ bảng Thay đổi ròng bên dưới đấy! 👀';
        }
        return 'Hôm nay biết đường ghi chép gọn gàng đấy, giữ vững kỷ luật nghe chưa! 🩴';
      case AiPersona.wiseAdvisor:
        if (periodExpense == 0 && periodIncome == 0) {
          return 'Dữ liệu kỳ này đang trống. Ghi nhận giao dịch sớm giúp mô hình ML dự báo chính xác hơn.';
        }
        if (periodIncome > 0) {
          final ratio = ((periodExpense / periodIncome) * 100).round();
          return 'Tỷ lệ chi/thu kỳ này ở mức $ratio%. Mục tiêu "$financialGoal" đang trong tầm kiểm soát.';
        }
        return 'Mochi đã phân nhóm chi phí của bạn bên dưới. Hãy ưu tiên tối ưu nhóm chiếm tỷ trọng cao nhất.';
    }
  }

  /// Sinh câu phản hồi nhập vai trong khung Chat cho 1 hoặc nhiều giao dịch vừa ghi
  String buildTransactionReply({
    required List<Map<String, dynamic>> items,
    required String Function(double) formatMoney,
  }) {
    if (items.isEmpty) {
      return 'Mochi đã cập nhật sổ thu chi cho bạn rồi nhé!';
    }

    final totalExpense = items
        .where((e) => e['type'] == 'expense')
        .fold<double>(0.0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
    final totalIncome = items
        .where((e) => e['type'] != 'expense')
        .fold<double>(0.0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
    final firstCategory = items.first['groupName']?.toString() ?? 'Chi tiêu';
    final count = items.length;

    switch (_persona) {
      case AiPersona.cheerleader:
        if (count > 1) {
          return 'Tuyệt cú mèo! 🎉 Mochi đã bóc tách và ghi gọn cả $count giao dịch của bạn một lượt luôn. Giữ thói quen xịn sò này nhé! 💖';
        }
        if (totalIncome > 0 && totalExpense == 0) {
          return 'Ting ting! 🥳 Khoản thu ${formatMoney(totalIncome)} mục "$firstCategory" đã vào ví an toàn. Chúc mừng bạn nha!';
        }
        return 'Đã ghi sổ ${formatMoney(totalExpense)} vào mục "$firstCategory" rồi nha! Từng bước nhỏ làm nên tự do tài chính lớn đó! ✨';

      case AiPersona.strictMom:
        if (count > 1) {
          return 'Gì mà một lúc quẹt tới $count khoản (${formatMoney(totalExpense + totalIncome)}) thế này hả?! 🩴 Mẹ ghi hết vào sổ rồi đấy, liệu mà tém tém cái tay lại!';
        }
        if (totalIncome > 0 && totalExpense == 0) {
          return 'Có thêm ${formatMoney(totalIncome)} ("$firstCategory") rồi thì cất bớt vào tiết kiệm đi, đừng có thấy tiền về là ngứa tay mua sắm đấy nhé! 👀';
        }
        if (totalExpense >= 200000) {
          return 'Á à lại bay mất ${formatMoney(totalExpense)} cho "$firstCategory" rồi! 😤 Nhà còn cơm không ăn hay sao mà tiêu sang thế hả con?! Đã ghi sổ để cuối tháng tổng tội!';
        }
        return 'Đã ghi ${formatMoney(totalExpense)} vào "$firstCategory". Khoản nhỏ nhưng tích tiểu thành đại, tiêu gì cũng phải nghĩ nghe chưa! 🩴';

      case AiPersona.wiseAdvisor:
        if (count > 1) {
          return 'Đã phân tách và hạch toán chính xác $count bút toán (tổng chi ${formatMoney(totalExpense)}${totalIncome > 0 ? ", thu ${formatMoney(totalIncome)}" : ""}). Số dư ví và mô hình dự báo đã được cập nhật.';
        }
        if (totalIncome > 0 && totalExpense == 0) {
          return 'Đã ghi nhận dòng tiền vào ${formatMoney(totalIncome)} tại danh mục "$firstCategory". Gợi ý trích tối thiểu 20% khoản này cho mục tiêu tiết kiệm.';
        }
        return 'Đã hạch toán ${formatMoney(totalExpense)} vào nhóm "$firstCategory". Mochi đang theo dõi sát hạn mức để tối ưu mục tiêu "$financialGoal" của bạn.';
    }
  }
}
