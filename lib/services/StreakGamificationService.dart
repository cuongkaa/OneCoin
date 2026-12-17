import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../model/TransactionModel.dart';

/// Từng vật phẩm xây dựng trên 1 hòn đảo ứng với từng Mốc Chi Tiêu Tiền (VND)
class IslandBuildStageMeta {
  final String stageId;
  final String name;
  final String emoji;
  final double requiredExpenseVnd;

  const IslandBuildStageMeta({
    required this.stageId,
    required this.name,
    required this.emoji,
    required this.requiredExpenseVnd,
  });
}

class IslandItemMeta {
  final String id;
  final String islandName;
  final String name;
  final String biomeTag;
  final String emoji;
  final int requiredStreakOrDays;
  final double unlockExpenseVnd;
  final double completeExpenseVnd;
  final List<IslandBuildStageMeta> buildStages;
  final bool isRare;
  final String description;
  final String mochiStory;

  const IslandItemMeta({
    required this.id,
    required this.islandName,
    required this.name,
    required this.biomeTag,
    required this.emoji,
    required this.requiredStreakOrDays,
    required this.unlockExpenseVnd,
    required this.completeExpenseVnd,
    required this.buildStages,
    this.isRare = false,
    required this.description,
    required this.mochiStory,
  });
}

class StreakStats {
  final int currentStreak;
  final int bestStreak;
  final int totalLoggedDays;
  final double totalExpenseVnd;
  final bool loggedToday;
  final Duration timeUntilReset;
  final Set<String> loggedDateKeys; // 'yyyy-MM-dd'

  const StreakStats({
    required this.currentStreak,
    required this.bestStreak,
    required this.totalLoggedDays,
    this.totalExpenseVnd = 0.0,
    required this.loggedToday,
    required this.timeUntilReset,
    required this.loggedDateKeys,
  });
}

class StreakGamificationService extends ChangeNotifier {
  static const List<IslandItemMeta> islandCatalog = [
    // ĐẢO 1: 0đ -> 300.000đ
    IslandItemMeta(
      id: 'meadow_flowers',
      islandName: 'Đảo Đồng Cỏ',
      name: 'Thảm Hoa & Anh Đào',
      biomeTag: 'Đồng cỏ',
      emoji: '🌼',
      requiredStreakOrDays: 0,
      unlockExpenseVnd: 0,
      completeExpenseVnd: 300000,
      buildStages: [
        IslandBuildStageMeta(
          stageId: 'm1_fence',
          name: 'Hàng Rào Gỗ Mộc',
          emoji: '🪵',
          requiredExpenseVnd: 0,
        ),
        IslandBuildStageMeta(
          stageId: 'm1_daisy',
          name: 'Thảm Hoa Cúc Trắng',
          emoji: '🌼',
          requiredExpenseVnd: 100000,
        ),
        IslandBuildStageMeta(
          stageId: 'm1_sakura',
          name: 'Cây Anh Đào Hồng',
          emoji: '🌸',
          requiredExpenseVnd: 300000,
        ),
      ],
      description: 'Đảo khởi đầu: Đạt mốc chi tiêu 300k để xây đủ 3 vật phẩm.',
      mochiStory:
          'Mochi đang chạy nhảy trên Đảo Đồng Cỏ! Ghi chép chi tiêu đạt mốc mới để nhận vật phẩm xây đảo nhé!',
    ),

    // ĐẢO 2: 500.000đ -> 1.200.000đ
    IslandItemMeta(
      id: 'oak_trees',
      islandName: 'Đảo Rừng Thông',
      name: 'Rừng Thông Nguyên Sinh',
      biomeTag: 'Rừng thông',
      emoji: '🌲',
      requiredStreakOrDays: 1,
      unlockExpenseVnd: 500000,
      completeExpenseVnd: 1200000,
      buildStages: [
        IslandBuildStageMeta(
          stageId: 'm2_path',
          name: 'Lối Mòn Đá Cuội',
          emoji: '🪨',
          requiredExpenseVnd: 500000,
        ),
        IslandBuildStageMeta(
          stageId: 'm2_bush',
          name: 'Bụi Thảo Mộc Xanh',
          emoji: '🌿',
          requiredExpenseVnd: 850000,
        ),
        IslandBuildStageMeta(
          stageId: 'm2_pines',
          name: 'Rừng Thông Cổ Thụ',
          emoji: '🌲',
          requiredExpenseVnd: 1200000,
        ),
      ],
      description: 'Mốc chi tiêu 500k – 1,2 triệu mở khóa trọn vẹn Đảo Rừng Thông.',
      mochiStory:
          'Tuyệt vời! Mochi đã chuyển nhà sang Đảo Rừng Thông mát rượi và nhảy chân sáo trên lối đá!',
    ),

    // ĐẢO 3: 1.800.000đ -> 3.000.000đ
    IslandItemMeta(
      id: 'cozy_tent',
      islandName: 'Đảo Lửa Trại',
      name: 'Lều Trại Ánh Sao',
      biomeTag: 'Bãi cắm trại',
      emoji: '⛺',
      requiredStreakOrDays: 3,
      unlockExpenseVnd: 1800000,
      completeExpenseVnd: 3000000,
      buildStages: [
        IslandBuildStageMeta(
          stageId: 'm3_bench',
          name: 'Ghế Gỗ & Đèn Bão',
          emoji: '🏮',
          requiredExpenseVnd: 1800000,
        ),
        IslandBuildStageMeta(
          stageId: 'm3_fire',
          name: 'Bếp Lửa Trại Hồng',
          emoji: '🔥',
          requiredExpenseVnd: 2400000,
        ),
        IslandBuildStageMeta(
          stageId: 'm3_tent',
          name: 'Lều Vải Cam Ánh Sao',
          emoji: '⛺',
          requiredExpenseVnd: 3000000,
        ),
      ],
      description: 'Mốc chi tiêu 1,8 – 3 triệu xây dựng khu cắm trại bên bờ biển.',
      mochiStory:
          'Mochi vừa nhảy vọt qua Đảo Lửa Trại! Ngọn lửa hồng ấm áp đang bập bùng đón gió biển!',
    ),

    // ĐẢO 4: 4.000.000đ -> 6.500.000đ
    IslandItemMeta(
      id: 'pond_bridge',
      islandName: 'Đảo Hồ Sen',
      name: 'Hồ Sen Pha Lê',
      biomeTag: 'Hồ sen ngọc',
      emoji: '🪷',
      requiredStreakOrDays: 5,
      unlockExpenseVnd: 4000000,
      completeExpenseVnd: 6500000,
      isRare: true,
      buildStages: [
        IslandBuildStageMeta(
          stageId: 'm4_rim',
          name: 'Bờ Kè Đá Rêu Phong',
          emoji: '🪨',
          requiredExpenseVnd: 4000000,
        ),
        IslandBuildStageMeta(
          stageId: 'm4_water',
          name: 'Hồ Nước Pha Lê Xanh',
          emoji: '💧',
          requiredExpenseVnd: 5200000,
        ),
        IslandBuildStageMeta(
          stageId: 'm4_lotus',
          name: 'Đóa Sen Hồng Nở Rộ',
          emoji: '🪷',
          requiredExpenseVnd: 6500000,
        ),
      ],
      description: 'Mốc chi tiêu 4 – 6,5 triệu đánh thức Hồ Sen Pha Lê hiếm.',
      mochiStory:
          'Mochi đã di cư sang Đảo Hồ Sen! Chạy vòng quanh mặt hồ ngắm hoa sen hồng thích mê!',
    ),

    // ĐẢO 5: 8.000.000đ -> 12.000.000đ
    IslandItemMeta(
      id: 'red_roof_house',
      islandName: 'Đảo Biệt Thự',
      name: 'Nhà Ngói Đỏ & Vườn Táo',
      biomeTag: 'Thị trấn nhỏ',
      emoji: '🏡',
      requiredStreakOrDays: 7,
      unlockExpenseVnd: 8000000,
      completeExpenseVnd: 12000000,
      isRare: true,
      buildStages: [
        IslandBuildStageMeta(
          stageId: 'm5_yard',
          name: 'Sân Gạch Đá Hoa',
          emoji: '🧱',
          requiredExpenseVnd: 8000000,
        ),
        IslandBuildStageMeta(
          stageId: 'm5_apple',
          name: 'Cây Táo Chín Đỏ',
          emoji: '🍎',
          requiredExpenseVnd: 10000000,
        ),
        IslandBuildStageMeta(
          stageId: 'm5_house',
          name: 'Biệt Thự Ngói Đỏ',
          emoji: '🏡',
          requiredExpenseVnd: 12000000,
        ),
      ],
      description: 'Mốc chi tiêu 8 – 12 triệu xây dựng Biệt Thự & Vườn Táo.',
      mochiStory:
          'Tân gia rộn ràng! Mochi đã dọn tới Đảo Biệt Thự Ngói Đỏ dưới tán cây táo trĩu quả!',
    ),

    // ĐẢO 6: 15.000.000đ -> 22.000.000đ
    IslandItemMeta(
      id: 'windmill',
      islandName: 'Đảo Đồi Gió',
      name: 'Cối Xay Gió Hoa Vàng',
      biomeTag: 'Đồi hướng dương',
      emoji: '🌻',
      requiredStreakOrDays: 14,
      unlockExpenseVnd: 15000000,
      completeExpenseVnd: 22000000,
      isRare: true,
      buildStages: [
        IslandBuildStageMeta(
          stageId: 'm6_wildflower',
          name: 'Thảm Hoa Đồng Nội',
          emoji: '🌼',
          requiredExpenseVnd: 15000000,
        ),
        IslandBuildStageMeta(
          stageId: 'm6_sunflower',
          name: 'Đồi Hướng Dương Vàng',
          emoji: '🌻',
          requiredExpenseVnd: 18500000,
        ),
        IslandBuildStageMeta(
          stageId: 'm6_mill',
          name: 'Cối Xay Gió Hà Lan',
          emoji: '🌾',
          requiredExpenseVnd: 22000000,
        ),
      ],
      description: 'Mốc chi tiêu 15 – 22 triệu mở khóa Đảo Cối Xay Gió.',
      mochiStory:
          'Gió mát quá! Mochi đang tung tăng chạy nhảy giữa cánh đồng hoa hướng dương trên Đảo Đồi Gió!',
    ),

    // ĐẢO 7: 26.000.000đ -> 35.000.000đ
    IslandItemMeta(
      id: 'lighthouse_rainbow',
      islandName: 'Đảo Hải Đăng',
      name: 'Hải Đăng & Cầu Vồng',
      biomeTag: 'Mũi hải đăng',
      emoji: '🌈',
      requiredStreakOrDays: 21,
      unlockExpenseVnd: 26000000,
      completeExpenseVnd: 35000000,
      isRare: true,
      buildStages: [
        IslandBuildStageMeta(
          stageId: 'm7_woods',
          name: 'Rừng Cây Gió Biển',
          emoji: '🌳',
          requiredExpenseVnd: 26000000,
        ),
        IslandBuildStageMeta(
          stageId: 'm7_tower',
          name: 'Tháp Hải Đăng Đỏ Trắng',
          emoji: '🗼',
          requiredExpenseVnd: 30000000,
        ),
        IslandBuildStageMeta(
          stageId: 'm7_rainbow',
          name: 'Cầu Vồng Đôi Rực Rỡ',
          emoji: '🌈',
          requiredExpenseVnd: 35000000,
        ),
      ],
      description: 'Mốc chi tiêu 26 – 35 triệu thắp sáng Hải Đăng & Cầu Vồng.',
      mochiStory:
          'Mochi đã leo lên Đảo Hải Đăng ngắm cầu vồng rực rỡ bắc ngang bầu trời biển xanh!',
    ),

    // ĐẢO 8: 42.000.000đ -> 60.000.000đ
    IslandItemMeta(
      id: 'golden_castle',
      islandName: 'Đảo Kim Tự Tháp',
      name: 'Ốc Đảo Kim Tự Tháp Vàng',
      biomeTag: 'Siêu hiếm ★',
      emoji: '👑',
      requiredStreakOrDays: 30,
      unlockExpenseVnd: 42000000,
      completeExpenseVnd: 60000000,
      isRare: true,
      buildStages: [
        IslandBuildStageMeta(
          stageId: 'm8_palm',
          name: 'Ốc Đảo Cọ Xanh & Sao Biển',
          emoji: '🌴',
          requiredExpenseVnd: 42000000,
        ),
        IslandBuildStageMeta(
          stageId: 'm8_boat',
          name: 'Thuyền Buồm Hoàng Gia',
          emoji: '⛵',
          requiredExpenseVnd: 50000000,
        ),
        IslandBuildStageMeta(
          stageId: 'm8_pyramid',
          name: 'Đôi Kim Tự Tháp Hoàng Kim',
          emoji: '👑',
          requiredExpenseVnd: 60000000,
        ),
      ],
      description: 'Đảo Huyền Thoại 42 – 60 triệu với đôi Kim Tự Tháp Vàng!',
      mochiStory:
          'ĐỈNH CAO! Mochi đã đặt chân lên Ốc Đảo Kim Tự Tháp Vàng — bậc thầy quản lý tài chính!',
    ),
  ];

  final Set<String> _disabledItems = {};
  bool _previewAllIslandItems = false;
  int _demoStageCount = 0; // 0 = dùng số tiền thật; 2..24 = tổng số vật phẩm mở thử!
  int? _manualMochiIslandOverride;
  int? _lastUpgradedIslandIndex;
  int _upgradeEventSerial = 0;
  String? _lastCelebratedDateKey;

  bool get previewAllIslandItems => _previewAllIslandItems;
  int get demoStageCount => _demoStageCount;
  int? get manualMochiIslandOverride => _manualMochiIslandOverride;
  int? get lastUpgradedIslandIndex => _lastUpgradedIslandIndex;
  int get upgradeEventSerial => _upgradeEventSerial;

  StreakGamificationService() {
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final hidden = prefs.getStringList('mochi_island_disabled') ?? const [];
    _disabledItems
      ..clear()
      ..addAll(hidden);
    _lastCelebratedDateKey = prefs.getString('mochi_last_celebrated_day');
    notifyListeners();
  }

  void setPreviewAll(bool value) {
    _previewAllIslandItems = value;
    if (!value) {
      _demoStageCount = 0;
    }
    _manualMochiIslandOverride = null;
    _upgradeEventSerial++;
    notifyListeners();
  }

  /// Nâng cấp thử ĐÚNG +1 vật phẩm tiếp theo ngay lập tức (không bao giờ bị trễ nhịp 0đ!)
  void advanceDemoStage([StreakStats? currentStats]) {
    final allStages = _allStagesFlat;
    final stats = currentStats ??
        const StreakStats(
          currentStreak: 0,
          bestStreak: 0,
          totalLoggedDays: 0,
          loggedToday: false,
          timeUntilReset: Duration.zero,
          loggedDateKeys: {},
        );

    if (_previewAllIslandItems || _demoStageCount >= allStages.length) {
      _demoStageCount = 0;
      _previewAllIslandItems = false;
      _lastUpgradedIslandIndex = 0;
    } else {
      // Đếm số vật phẩm hiện đã mở (ít nhất là 1 vì Hàng Rào Gỗ Mộc = 0đ)
      int currentlyUnlocked = 0;
      for (int i = 0; i < islandCatalog.length; i++) {
        currentlyUnlocked += unlockedStageCountForIsland(i, stats);
      }
      final nextTarget = (currentlyUnlocked + 1).clamp(1, allStages.length);
      _demoStageCount = nextTarget;
      _lastUpgradedIslandIndex = ((nextTarget - 1) ~/ 3).clamp(0, islandCatalog.length - 1);
      if (_demoStageCount >= allStages.length) {
        _previewAllIslandItems = true;
      }
    }
    _manualMochiIslandOverride = null;
    _upgradeEventSerial++;
    notifyListeners();
  }

  void moveMochiToIsland(int? islandIndex) {
    _manualMochiIslandOverride = islandIndex;
    notifyListeners();
  }

  static List<IslandBuildStageMeta> get _allStagesFlat => [
        for (final island in islandCatalog) ...island.buildStages,
      ];

  /// Mức chi tiêu hiệu lực (tính cả chế độ xem thử Full hoặc nâng cấp từng bậc Demo)
  double effectiveExpenseVnd(StreakStats stats) {
    if (_previewAllIslandItems) {
      return islandCatalog.last.completeExpenseVnd;
    }
    if (_demoStageCount > 0) {
      final flat = _allStagesFlat;
      final idx = (_demoStageCount - 1).clamp(0, flat.length - 1);
      final demoAmount = flat[idx].requiredExpenseVnd;
      return demoAmount > stats.totalExpenseVnd
          ? demoAmount
          : stats.totalExpenseVnd;
    }
    return stats.totalExpenseVnd;
  }

  /// Trả về số vật phẩm đã xây dựng xong trên hòn đảo [islandIndex] (từ 0 đến 3)
  int unlockedStageCountForIsland(int islandIndex, StreakStats stats) {
    if (islandIndex < 0 || islandIndex >= islandCatalog.length) return 0;
    if (_previewAllIslandItems) return 3;

    final island = islandCatalog[islandIndex];
    final expense = effectiveExpenseVnd(stats);

    int count = 0;
    for (final stage in island.buildStages) {
      if (expense >= stage.requiredExpenseVnd) {
        count++;
      }
    }

    // Tương thích ngược với các bài kiểm thử theo mốc ngày chuỗi (Streak Days) nếu chưa có tiền giao dịch
    if (count == 0 && stats.totalExpenseVnd <= 0 && _demoStageCount == 0) {
      final dayProgress = stats.bestStreak > stats.totalLoggedDays
          ? stats.bestStreak
          : stats.totalLoggedDays;
      if (dayProgress >= island.requiredStreakOrDays &&
          island.requiredStreakOrDays > 0) {
        return 3;
      }
    }

    return count;
  }

  /// Xác định Hòn đảo hiện tại mà Mochi đang đứng chạy nhảy:
  /// Mặc định là hòn đảo mới nhất (cao nhất) đã được mở khóa!
  int activeMochiIslandIndex(StreakStats stats) {
    int highestUnlocked = 0;
    for (int i = 0; i < islandCatalog.length; i++) {
      if (unlockedStageCountForIsland(i, stats) > 0) {
        highestUnlocked = i;
      }
    }
    if (_manualMochiIslandOverride != null &&
        _manualMochiIslandOverride! >= 0 &&
        _manualMochiIslandOverride! < islandCatalog.length &&
        unlockedStageCountForIsland(_manualMochiIslandOverride!, stats) > 0) {
      return _manualMochiIslandOverride!;
    }
    return highestUnlocked;
  }

  /// Tìm vật phẩm tiếp theo gần nhất sắp mở khóa để hiển thị thanh tiến trình tiền chi tiêu
  IslandBuildStageMeta? nextStageToUnlock(StreakStats stats) {
    if (_previewAllIslandItems) return null;
    final expense = effectiveExpenseVnd(stats);
    for (final stage in _allStagesFlat) {
      if (expense < stage.requiredExpenseVnd) {
        return stage;
      }
    }
    return null;
  }

  Future<void> toggleIslandItem(String itemId) async {
    if (_disabledItems.contains(itemId)) {
      _disabledItems.remove(itemId);
    } else {
      _disabledItems.add(itemId);
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('mochi_island_disabled', _disabledItems.toList());
  }

  bool isItemUnlocked(IslandItemMeta item, StreakStats stats) {
    final idx = islandCatalog.indexWhere((e) => e.id == item.id);
    if (idx == -1) return false;
    return unlockedStageCountForIsland(idx, stats) > 0;
  }

  bool isItemPlaced(IslandItemMeta item, StreakStats stats) {
    if (!isItemUnlocked(item, stats)) return false;
    return !_disabledItems.contains(item.id);
  }

  Future<bool> checkAndMarkDailyCelebration({DateTime? now}) async {
    final todayKey = DateFormat('yyyy-MM-dd').format(now ?? DateTime.now());
    if (_lastCelebratedDateKey == todayKey) {
      return false;
    }
    _lastCelebratedDateKey = todayKey;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mochi_last_celebrated_day', todayKey);
    notifyListeners();
    return true;
  }

  static StreakStats computeFromTransactions(
    List<TransactionModel> transactions, {
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final dateKeys = <String>{};
    double totalExpense = 0.0;

    for (final tx in transactions) {
      final amt = tx.amount ?? 0.0;
      if (tx.type == 'expense' && amt > 0) {
        totalExpense += amt;
      }
      if (amt <= 0 && tx.title == 'AI Memory Rule') continue;

      final dt = tx.parsedDate;
      if (dt != null) {
        dateKeys.add(DateFormat('yyyy-MM-dd').format(dt));
      } else if (tx.date != null && tx.date!.length >= 10) {
        dateKeys.add(tx.date!.substring(0, 10));
      }
    }

    return computeFromDateKeys(
      dateKeys,
      now: refNow,
      totalExpenseVnd: totalExpense,
    );
  }

  static StreakStats computeFromDateKeys(
    Set<String> dateKeys, {
    DateTime? now,
    double totalExpenseVnd = 0.0,
  }) {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final todayKey = DateFormat('yyyy-MM-dd').format(today);
    final yesterday = today.subtract(const Duration(days: 1));
    final yesterdayKey = DateFormat('yyyy-MM-dd').format(yesterday);

    final loggedToday = dateKeys.contains(todayKey);

    int currentStreak = 0;
    if (loggedToday || dateKeys.contains(yesterdayKey)) {
      DateTime cursor = loggedToday ? today : yesterday;
      while (dateKeys.contains(DateFormat('yyyy-MM-dd').format(cursor))) {
        currentStreak++;
        cursor = cursor.subtract(const Duration(days: 1));
      }
    }

    int bestStreak = 0;
    if (dateKeys.isNotEmpty) {
      final sortedDates = dateKeys
          .map((k) => DateTime.tryParse(k))
          .whereType<DateTime>()
          .map((d) => DateTime(d.year, d.month, d.day))
          .toList()
        ..sort();

      int run = 1;
      bestStreak = 1;
      for (int i = 1; i < sortedDates.length; i++) {
        final diff = sortedDates[i].difference(sortedDates[i - 1]).inDays;
        if (diff == 1) {
          run++;
          if (run > bestStreak) bestStreak = run;
        } else if (diff > 1) {
          run = 1;
        }
      }
    }

    final deadline = loggedToday
        ? DateTime(today.year, today.month, today.day + 1, 23, 59, 59)
        : DateTime(today.year, today.month, today.day, 23, 59, 59);
    final remaining = deadline.isAfter(refNow)
        ? deadline.difference(refNow)
        : Duration.zero;

    return StreakStats(
      currentStreak: currentStreak,
      bestStreak: bestStreak,
      totalLoggedDays: dateKeys.length,
      totalExpenseVnd: totalExpenseVnd,
      loggedToday: loggedToday,
      timeUntilReset: remaining,
      loggedDateKeys: dateKeys,
    );
  }
}
