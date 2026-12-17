import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../model/TransactionModel.dart';
import '../../services/StreakGamificationService.dart';
import '../../utils/ai_persona_provider.dart';
import '../../utils/theme_provider.dart';
import '../../widgets/AiMascotWidget.dart';
import 'SavingsIslandScreen.dart';

class MilestonesScreen extends StatefulWidget {
  const MilestonesScreen({super.key});

  @override
  State<MilestonesScreen> createState() => _MilestonesScreenState();
}

class _MilestonesScreenState extends State<MilestonesScreen> {
  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);

  void _shiftMonth(int delta) {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + delta, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final txList = context.watch<TransactionModelProxy>().getAll();
    final persona = context.watch<AiPersonaProvider>().persona;
    final streakService = context.watch<StreakGamificationService>();
    final stats = StreakGamificationService.computeFromTransactions(txList);

    final hoursLeft = stats.timeUntilReset.inHours;
    final minsLeft = stats.timeUntilReset.inMinutes.remainder(60);

    return Scaffold(
      backgroundColor: isDark ? AppPalette.darkBg : AppPalette.lightBg,
      appBar: AppBar(
        title: const Text('Những cột mốc'),
        centerTitle: true,
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const SavingsIslandScreen()),
              );
            },
            icon: const Text('🏝️', style: TextStyle(fontSize: 16)),
            label: const Text(
              'Đảo tiết kiệm',
              style: TextStyle(
                color: AppPalette.primaryDark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
        children: [
          // ── 1. HERO STREAK FLAME CARD (ref_34) ──
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: isDark
                  ? const LinearGradient(
                      colors: [Color(0xFF1F2937), Color(0xFF162332)],
                    )
                  : const LinearGradient(
                      colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AiMascotWidget(persona: persona, size: 76),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('🔥', style: TextStyle(fontSize: 32)),
                            const SizedBox(width: 6),
                            Text(
                              '${stats.currentStreak} ngày chuỗi',
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFD97706),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Kỷ lục cao nhất: ${stats.bestStreak} ngày • Tổng: ${stats.totalLoggedDays} ngày',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppPalette.textSecondaryDark
                                : const Color(0xFF92400E),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: isDark ? AppPalette.darkCard : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        stats.loggedToday
                            ? Icons.verified_rounded
                            : Icons.timer_outlined,
                        size: 18,
                        color: stats.loggedToday
                            ? AppPalette.income
                            : const Color(0xFFD97706),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          stats.loggedToday
                              ? 'Đã giữ chuỗi hôm nay! Đặt lại sau $hoursLeft giờ $minsLeft phút'
                              : 'Chuỗi sẽ đặt lại sau $hoursLeft giờ $minsLeft phút — ghi 1 khoản ngay!',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── 2. MONTHLY GOLD COIN CALENDAR (ref_34) ──
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: () => _shiftMonth(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Text(
                      'Tháng ${_focusedMonth.month} năm ${_focusedMonth.year}',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      onPressed: () => _shiftMonth(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _WeekdayLabel('T2'),
                    _WeekdayLabel('T3'),
                    _WeekdayLabel('T4'),
                    _WeekdayLabel('T5'),
                    _WeekdayLabel('T6'),
                    _WeekdayLabel('T7'),
                    _WeekdayLabel('CN'),
                  ],
                ),
                const SizedBox(height: 10),
                _buildCalendarGrid(stats.loggedDateKeys, isDark),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // ── 3. UNLOCKABLE ISLAND REWARDS ROADMAP ──
          const Text(
            'Phần thưởng cột mốc trên Đảo tiết kiệm',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          ...StreakGamificationService.islandCatalog.map((item) {
            final unlocked = streakService.isItemUnlocked(item, stats);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: isDark ? AppPalette.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: unlocked
                      ? AppPalette.mintBorder
                      : (isDark ? AppPalette.darkBorder : AppPalette.lightBorder),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: unlocked
                          ? AppPalette.primarySoft
                          : Colors.grey.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(
                        unlocked ? item.emoji : '🔒',
                        style: const TextStyle(fontSize: 22),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.description,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? AppPalette.textSecondaryDark
                                : AppPalette.textSecondaryLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: unlocked
                          ? AppPalette.income.withValues(alpha: 0.14)
                          : Colors.grey.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      unlocked
                          ? 'Đã mở'
                          : '${item.requiredStreakOrDays} ngày',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: unlocked ? AppPalette.income : Colors.grey,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildCalendarGrid(Set<String> loggedDateKeys, bool isDark) {
    final firstDay = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final daysInMonth =
        DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - 1; // Monday = 1 -> 0 blanks
    final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final cells = <Widget>[];
    for (int i = 0; i < leadingBlanks; i++) {
      cells.add(const SizedBox.shrink());
    }

    for (int day = 1; day <= daysInMonth; day++) {
      final dateObj = DateTime(_focusedMonth.year, _focusedMonth.month, day);
      final key = DateFormat('yyyy-MM-dd').format(dateObj);
      final hasCoin = loggedDateKeys.contains(key);
      final isToday = key == todayKey;

      cells.add(
        Center(
          child: hasCoin
              ? Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFBBF24), Color(0xFFF59E0B)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: isToday
                        ? Border.all(color: AppPalette.primary, width: 2)
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.32),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      '\$',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                )
              : Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: isToday
                        ? Border.all(color: AppPalette.primary, width: 1.8)
                        : null,
                  ),
                  child: Center(
                    child: Text(
                      '$day',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                        color: isToday ? AppPalette.primaryDark : null,
                      ),
                    ),
                  ),
                ),
        ),
      );
    }

    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 6,
      children: cells,
    );
  }
}

class _WeekdayLabel extends StatelessWidget {
  final String text;
  const _WeekdayLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      child: Center(
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.grey,
          ),
        ),
      ),
    );
  }
}
