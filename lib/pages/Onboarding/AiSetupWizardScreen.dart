import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../model/GroupModel.dart';
import '../../model/StorageStage.dart';
import '../../model/TransactionModel.dart';
import '../../model/WalletModel.dart';
import '../../services/GeminiService.dart';
import '../../utils/Utils.dart';
import '../../utils/ai_persona_provider.dart';
import '../../utils/currency_provider.dart';
import '../../utils/language_provider.dart';
import '../../utils/notification_helper.dart';
import '../../utils/theme_provider.dart';
import '../../widgets/AiMascotWidget.dart';

class AiSetupWizardScreen extends StatefulWidget {
  static const String routeName = '/setup-wizard';
  final bool standaloneReplay;

  const AiSetupWizardScreen({super.key, this.standaloneReplay = false});

  @override
  State<AiSetupWizardScreen> createState() => _AiSetupWizardScreenState();
}

class _AiSetupWizardScreenState extends State<AiSetupWizardScreen>
    with SingleTickerProviderStateMixin {
  static const int _totalSteps = 7;

  int _step = 0;
  late final TextEditingController _nameController;
  late final TextEditingController _walletNameController;
  late final TextEditingController _walletBalanceController;
  late final TextEditingController _trialExpenseController;

  String _selectedGoal = 'Tiết kiệm khoản dự phòng lớn';
  String _selectedCutback = 'Mua sắm trực tuyến';
  String _selectedCurrency = 'VND';
  AiPersona _selectedPersona = AiPersona.cheerleader;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 20, minute: 0);

  // Interactive trial state (Step 5)
  String? _trialAiReply;
  Map<String, dynamic>? _trialRecordedCard;
  bool _isParsingTrial = false;

  // Hold-to-commit animation (Step 6)
  late final AnimationController _holdController;
  bool _committed = false;

  static const List<Map<String, String>> _currencyCatalog = [
    {'code': 'VND', 'flag': '🇻🇳', 'name': 'Đồng Việt Nam (đ)'},
    {'code': 'USD', 'flag': '🇺🇸', 'name': 'Đô la Mỹ (\$)'},
  ];

  @override
  void initState() {
    super.initState();
    final storage = context.read<StorageStageProxy>();
    final personaProv = context.read<AiPersonaProvider>();
    final currentUser = storage.getCurrentUser();
    final initialName =
        (currentUser?['name'] ?? currentUser?['username'] ?? '').toString();

    _nameController = TextEditingController(
      text: initialName == '__guest__' ? '' : initialName,
    );
    _walletNameController = TextEditingController(text: 'Chi Tiêu Hàng Ngày');
    _walletBalanceController = TextEditingController(text: '');
    _trialExpenseController = TextEditingController(text: 'bữa tối 200k');

    _selectedPersona = personaProv.persona;
    _selectedCurrency = context.read<CurrencyProvider>().currency;
    _reminderTime = TimeOfDay(
      hour: personaProv.reminderHour,
      minute: personaProv.reminderMinute,
    );

    _holdController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_committed) {
          HapticFeedback.heavyImpact();
          setState(() => _committed = true);
          Future.delayed(const Duration(milliseconds: 450), _completeWizard);
        }
      });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _walletNameController.dispose();
    _walletBalanceController.dispose();
    _trialExpenseController.dispose();
    _holdController.dispose();
    super.dispose();
  }

  Future<void> _skipOrComplete({bool saveWallet = false}) async {
    final storage = context.read<StorageStageProxy>();
    final personaProv = context.read<AiPersonaProvider>();
    final currencyProv = context.read<CurrencyProvider>();
    final walletProxy = context.read<WalletModelProxy>();

    final enteredName = _nameController.text.trim();
    final currentUser = storage.getCurrentUser();
    if (enteredName.isNotEmpty) {
      if (currentUser != null && currentUser['username'] != null) {
        final uname = currentUser['username'].toString();
        await storage.updateProfile(
          oldUsername: uname,
          newUsername: uname,
          newName: enteredName,
        );
      } else {
        await storage.saveInfoUser(
          'user',
          '{"id":"guest","name":"$enteredName","email":"local@mochi.ai","username":"guest"}',
        );
      }
    }

    currencyProv.toggleCurrency(_selectedCurrency);
    await personaProv.setPersona(_selectedPersona);
    await personaProv.saveSurveyPreferences(
      goal: _selectedGoal,
      cutback: _selectedCutback,
      hour: _reminderTime.hour,
      minute: _reminderTime.minute,
    );

    if (saveWallet) {
      final walletName = _walletNameController.text.trim().isEmpty
          ? 'Chi Tiêu Hàng Ngày'
          : _walletNameController.text.trim();
      final initBalance = double.tryParse(
            _walletBalanceController.text.replaceAll(RegExp(r'[^0-9.]'), ''),
          ) ??
          0.0;
      final wallets = walletProxy.getAll();
      if (wallets.isNotEmpty &&
          (wallets.first.name == 'Ví chính' || wallets.length == 1)) {
        final first = wallets.first;
        first.name = walletName;
        first.currency = _selectedCurrency;
        if (initBalance > 0) {
          first.balance = initBalance;
        }
        await walletProxy.update(first);
      } else if (!wallets
          .any((w) => w.name?.toLowerCase() == walletName.toLowerCase())) {
        await walletProxy.add(
          WalletModel(
            walletProxy.getId(),
            name: walletName,
            icon: 'assets/images/icon_wallet_primary.png',
            balance: initBalance,
            currency: _selectedCurrency,
            isDefault: true,
            isReport: true,
          ),
        );
      }
    }

    // Schedule daily habit reminder safely
    try {
      final now = DateTime.now();
      var nextReminder = DateTime(
        now.year,
        now.month,
        now.day,
        _reminderTime.hour,
        _reminderTime.minute,
      );
      if (nextReminder.isBefore(now)) {
        nextReminder = nextReminder.add(const Duration(days: 1));
      }
      await NotificationHelper.instance.scheduleReminderNotification(
        id: 88001,
        title: 'Mochi nhắc nhẹ 👋',
        body: 'Dành 10 giây ghi lại chi tiêu hôm nay để giữ chuỗi lửa nhé!',
        scheduledDate: nextReminder,
      );
    } catch (_) {}

    await personaProv.markWizardCompleted(storage.activePinKey);
    if (!mounted) return;
    if (widget.standaloneReplay) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, '/home');
    }
  }

  Future<void> _completeWizard() => _skipOrComplete(saveWallet: true);

  Future<void> _runTrialExpense(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty) return;
    setState(() => _isParsingTrial = true);

    final groupProxy = context.read<GroupModelProxy>();
    final walletProxy = context.read<WalletModelProxy>();
    final txProxy = context.read<TransactionModelProxy>();
    final personaProv = context.read<AiPersonaProvider>();

    await personaProv.setPersona(_selectedPersona);
    var groups = groupProxy.getAll();
    if (groups.isEmpty) {
      await groupProxy.fetchAll();
      groups = groupProxy.getAll();
    }
    final wallets = walletProxy.getAll();

    final extracted = await GeminiService.parseTransactionText(
      text,
      groups,
      wallets,
      'vi',
      _selectedCurrency,
    );

    if (!mounted) return;
    if (extracted != null && extracted.amount > 0) {
      final matchedGroup = groups.firstWhere(
        (g) => g.id == extracted.groupId,
        orElse: () => groups.first,
      );
      final targetWalletId =
          wallets.isNotEmpty ? wallets.first.id : 1;

      final tx = TransactionModel(
        const Uuid().v4(),
        amount: extracted.amount,
        unit: _selectedCurrency,
        type: matchedGroup.type ?? 'expense',
        date: DateTime.now().toIso8601String(),
        note: extracted.note.isEmpty ? text : extracted.note,
        addToReport: true,
        walletId: targetWalletId,
        groupId: matchedGroup.id,
      );
      await txProxy.add(tx);
      if (wallets.isNotEmpty) {
        final w = wallets.first;
        final nextBal = (tx.type == 'expense')
            ? (w.balance ?? 0) - (tx.amount ?? 0)
            : (w.balance ?? 0) + (tx.amount ?? 0);
        await walletProxy.updateBalance(w, nextBal);
      }

      final reply = personaProv.buildTransactionReply(
        items: [
          {
            'amount': tx.amount,
            'type': tx.type,
            'groupName': matchedGroup.name ?? 'Ăn uống',
          }
        ],
        formatMoney: Utils.currencyFormat,
      );

      setState(() {
        _isParsingTrial = false;
        _trialAiReply = reply;
        _trialRecordedCard = {
          'groupName': matchedGroup.name ?? 'Ăn uống',
          'note': tx.note ?? text,
          'amount': tx.amount ?? 0.0,
          'type': tx.type ?? 'expense',
        };
      });
    } else {
      setState(() {
        _isParsingTrial = false;
        _trialAiReply =
            'Thử nhập kèm con số nhé, ví dụ: "bữa tối 200k" hoặc "trà sữa 45k"!';
      });
    }
  }

  void _showCurrencyPickerSheet() {
    String searchQuery = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filtered = _currencyCatalog.where((item) {
              final q = searchQuery.toLowerCase();
              return item['code']!.toLowerCase().contains(q) ||
                  item['name']!.toLowerCase().contains(q);
            }).toList();

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Chọn đơn vị tiền tệ',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (v) => setSheetState(() => searchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Tìm kiếm tiền tệ (VND, USD)...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: AppPalette.primarySoft,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...filtered.map((c) {
                    final selected = c['code'] == _selectedCurrency;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      tileColor: selected ? AppPalette.primarySoft : null,
                      leading: Text(
                        c['flag']!,
                        style: const TextStyle(fontSize: 24),
                      ),
                      title: Text(
                        '${c['code']} — ${c['name']}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      trailing: selected
                          ? const Icon(Icons.check_circle_rounded,
                              color: AppPalette.primary)
                          : null,
                      onTap: () {
                        setState(() => _selectedCurrency = c['code']!);
                        Navigator.pop(ctx);
                      },
                    );
                  }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showAddCategoryDialog(String type) async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          type == 'expense' ? 'Thêm danh mục chi phí' : 'Thêm danh mục thu nhập',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Ví dụ: Thú cưng, Đầu tư, Cafe...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppPalette.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isNotEmpty) {
                final groupProxy = context.read<GroupModelProxy>();
                await groupProxy.add(
                  GroupModel(
                    groupProxy.getId(),
                    1,
                    name: name,
                    type: type,
                    icon: Icons.auto_awesome_rounded.codePoint.toString(),
                    color: type == 'expense' ? '#E56B6F' : '#38A169',
                  ),
                );
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Thêm'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final progress = (_step + 1) / _totalSteps;

    return Scaffold(
      backgroundColor: isDark ? AppPalette.darkBg : Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // Top Progress Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
                    onPressed: () {
                      if (_step > 0) {
                        setState(() => _step--);
                      } else if (widget.standaloneReplay) {
                        Navigator.pop(context);
                      } else {
                        _skipOrComplete(saveWallet: false);
                      }
                    },
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        backgroundColor:
                            AppPalette.primary.withValues(alpha: 0.16),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppPalette.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => _skipOrComplete(saveWallet: false),
                    child: const Text(
                      'Bỏ qua',
                      style: TextStyle(
                        color: AppPalette.textSecondaryLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Step Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
                child: _buildStepContent(context, isDark),
              ),
            ),

            // Bottom CTA (except Step 6 Hold-to-Commit which has its own ritual button)
            if (_step < _totalSteps - 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 22),
                child: SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: () => setState(() => _step++),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    child: const Text(
                      'Tiếp tục',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepContent(BuildContext context, bool isDark) {
    switch (_step) {
      case 0:
        return _buildStepName(isDark);
      case 1:
        return _buildStepGoalsAndCurve(isDark);
      case 2:
        return _buildStepWalletSetup(isDark);
      case 3:
        return _buildStepCategoryChips(isDark);
      case 4:
        return _buildStepPersonaPicker(isDark);
      case 5:
        return _buildStepFirstExpenseTrial(isDark);
      default:
        return _buildStepReminderAndCommit(isDark);
    }
  }

  // ── STEP 0: DISPLAY NAME (ref_07) ──
  Widget _buildStepName(bool isDark) {
    final previewName =
        _nameController.text.trim().isEmpty ? 'bạn' : _nameController.text.trim();
    return Column(
      children: [
        const SizedBox(height: 8),
        AiMascotWidget(persona: _selectedPersona, size: 108),
        const SizedBox(height: 12),
        MascotSpeechBubble(
          greetingTitle: 'Xin chào $previewName! 👋',
          message:
              'Mình là Mochi — trợ lý tài chính AI của riêng bạn. Mình nên gọi bạn là gì nhỉ?',
        ),
        const SizedBox(height: 28),
        TextField(
          controller: _nameController,
          onChanged: (_) => setState(() {}),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            hintText: 'Nhập tên của bạn (vd: Xuân Cường)',
            filled: true,
            fillColor: isDark ? AppPalette.darkCard : AppPalette.primarySoft,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: const BorderSide(color: AppPalette.mintBorder),
            ),
          ),
        ),
      ],
    );
  }

  // ── STEP 1: GOALS, CUTBACK & 2.5X SAVINGS CURVE (ref_10..13) ──
  Widget _buildStepGoalsAndCurve(bool isDark) {
    const goals = [
      'Tiết kiệm khoản dự phòng lớn',
      'Cắt giảm chi tiêu bốc đồng',
      'Trả hết nợ & quản lý sổ vay',
      'Theo dõi thu chi tự động mỗi ngày',
    ];
    const cutbacks = [
      'Mua sắm trực tuyến',
      'Ăn ngoài & Trà sữa',
      'Giải trí & Đăng ký số',
      'Di chuyển & Đặt xe',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Mục tiêu ưu tiên của bạn là gì?',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        ...goals.map((g) => _buildSelectablePill(
              label: g,
              selected: _selectedGoal == g,
              onTap: () => setState(() => _selectedGoal = g),
              isDark: isDark,
            )),
        const SizedBox(height: 18),
        const Text(
          'Khoản bạn muốn tiết chế nhất:',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: cutbacks.map((c) {
            final sel = _selectedCutback == c;
            return ChoiceChip(
              label: Text(c),
              selected: sel,
              selectedColor: AppPalette.primary.withValues(alpha: 0.22),
              labelStyle: TextStyle(
                fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                color: sel ? AppPalette.primaryDark : null,
              ),
              onSelected: (_) => setState(() => _selectedCutback = c),
            );
          }).toList(),
        ),
        const SizedBox(height: 22),

        // 90-day 2.5x Savings Growth Chart Card (ref_13)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? AppPalette.darkCard : AppPalette.primarySoft,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppPalette.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Tiết kiệm gấp 2,5 lần',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Lộ trình 90 ngày cùng Mochi AI',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 110,
                width: double.infinity,
                child: CustomPaint(
                  painter: _SavingsGrowthCurvePainter(),
                ),
              ),
              const SizedBox(height: 6),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Hôm nay',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey)),
                  Text('30 ngày',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey)),
                  Text('90 ngày 🚀',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.primaryDark)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── STEP 2: FIRST WALLET & CURRENCY SHEET (ref_14..16) ──
  Widget _buildStepWalletSetup(bool isDark) {
    final currentCurMeta = _currencyCatalog.firstWhere(
      (c) => c['code'] == _selectedCurrency,
      orElse: () => _currencyCatalog.first,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(child: AiMascotWidget(persona: _selectedPersona, size: 96)),
        const SizedBox(height: 12),
        const Center(
          child: Text(
            'Thiết lập ví đầu tiên của bạn',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Bạn có thể tạo thêm không giới hạn ví bất cứ lúc nào.',
            style: TextStyle(
              fontSize: 13.5,
              color: isDark
                  ? AppPalette.textSecondaryDark
                  : AppPalette.textSecondaryLight,
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Text('Tên ví', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: _walletNameController,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.account_balance_wallet_rounded,
                color: AppPalette.primary),
            filled: true,
            fillColor: isDark ? AppPalette.darkCard : Colors.white,
          ),
        ),
        const SizedBox(height: 18),
        const Text('Đơn vị tiền tệ chính',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        InkWell(
          onTap: _showCurrencyPickerSheet,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : AppPalette.primarySoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppPalette.mintBorder),
            ),
            child: Row(
              children: [
                Text(currentCurMeta['flag']!,
                    style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${currentCurMeta['code']} — ${currentCurMeta['name']}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const Text('Số dư khởi đầu (không bắt buộc)',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: _walletBalanceController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: '0',
            suffixText: _selectedCurrency,
            prefixIcon:
                const Icon(Icons.savings_outlined, color: AppPalette.income),
            filled: true,
            fillColor: isDark ? AppPalette.darkCard : Colors.white,
          ),
        ),
      ],
    );
  }

  // ── STEP 3: CATEGORY CHIPS + ADD NEW (ref_17..18) ──
  Widget _buildStepCategoryChips(bool isDark) {
    final groups = context.watch<GroupModelProxy>().getAll();
    final expenseGroups = groups.where((g) => g.type == 'expense').toList();
    final incomeGroups = groups.where((g) => g.type == 'income').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Danh mục thu chi thông minh',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Mô hình ML 3 tầng sẽ tự động phân loại giao dịch vào các danh mục này.',
          style: TextStyle(
            fontSize: 13.5,
            color: isDark
                ? AppPalette.textSecondaryDark
                : AppPalette.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Đề xuất chi phí',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ...expenseGroups.map((g) => _buildCategoryChipItem(g, isDark)),
            ActionChip(
              backgroundColor: AppPalette.fabSlate,
              label: const Text(
                '+ Thêm mới',
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5),
              ),
              shape: const StadiumBorder(),
              onPressed: () => _showAddCategoryDialog('expense'),
            ),
          ],
        ),
        const SizedBox(height: 22),
        const Text(
          'Đề xuất thu nhập',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ...incomeGroups.map((g) => _buildCategoryChipItem(g, isDark)),
            ActionChip(
              backgroundColor: AppPalette.fabSlate,
              label: const Text(
                '+ Thêm mới',
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5),
              ),
              shape: const StadiumBorder(),
              onPressed: () => _showAddCategoryDialog('income'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCategoryChipItem(GroupModel g, bool isDark) {
    final code = int.tryParse(g.icon ?? '');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.darkCard : AppPalette.primarySoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            code != null
                ? IconData(code, fontFamily: 'MaterialIcons')
                : Icons.category_rounded,
            size: 16,
            color: g.type == 'expense' ? AppPalette.expense : AppPalette.income,
          ),
          const SizedBox(width: 6),
          Text(
            g.name ?? '',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ],
      ),
    );
  }

  // ── STEP 4: AI PERSONA & LANGUAGE PICKER (ref_19..20) ──
  Widget _buildStepPersonaPicker(bool isDark) {
    final langProv = context.watch<LanguageProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Center(
          child: Text(
            'Chọn tính cách cho Mochi AI',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Mochi sẽ trò chuyện và nhắc nhở bạn theo đúng phong cách bạn thích!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              color: isDark
                  ? AppPalette.textSecondaryDark
                  : AppPalette.textSecondaryLight,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Center(child: AiMascotWidget(persona: _selectedPersona, size: 112)),
        const SizedBox(height: 16),
        ...AiPersona.values.map((p) {
          final meta = AiPersonaProvider.catalog[p]!;
          final selected = _selectedPersona == p;
          return GestureDetector(
            onTap: () => setState(() => _selectedPersona = p),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: selected
                    ? (isDark
                        ? meta.primaryColor.withValues(alpha: 0.18)
                        : meta.softBgColor)
                    : (isDark ? AppPalette.darkCard : Colors.white),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? meta.primaryColor
                      : (isDark ? AppPalette.darkBorder : AppPalette.lightBorder),
                  width: selected ? 1.8 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Text(meta.badgeEmoji, style: const TextStyle(fontSize: 28)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          meta.titleVi,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          meta.subtitleVi,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark
                                ? AppPalette.textSecondaryDark
                                : AppPalette.textSecondaryLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_circle_rounded, color: meta.primaryColor),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Ngôn ngữ phản hồi AI:',
                style: TextStyle(fontWeight: FontWeight.w700)),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'vi', label: Text('🇻🇳 Tiếng Việt')),
                ButtonSegment(value: 'en', label: Text('🇺🇸 English')),
              ],
              selected: {langProv.locale.languageCode},
              onSelectionChanged: (s) => langProv.toggleLanguage(s.first),
            ),
          ],
        ),
      ],
    );
  }

  // ── STEP 5: INTERACTIVE FIRST EXPENSE TRIAL (ref_21..23) ──
  Widget _buildStepFirstExpenseTrial(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(child: AiMascotWidget(persona: _selectedPersona, size: 96)),
        const SizedBox(height: 10),
        const Center(
          child: Text(
            'Thử ghi khoản chi đầu tiên!',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Chạm vào gợi ý hoặc nhập tự nhiên để xem Mochi phản hồi ngay lập tức.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              color: isDark
                  ? AppPalette.textSecondaryDark
                  : AppPalette.textSecondaryLight,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ['bữa tối 200k', 'trà sữa 45k', 'mua áo mới 350k']
              .map((sample) => ActionChip(
                    backgroundColor: AppPalette.primarySoft,
                    label: Text(
                      sample,
                      style: const TextStyle(
                        color: AppPalette.primaryDark,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: () {
                      _trialExpenseController.text = sample;
                      _runTrialExpense(sample);
                    },
                  ))
              .toList(),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _trialExpenseController,
                onSubmitted: _runTrialExpense,
                decoration: InputDecoration(
                  hintText: 'Ví dụ: bữa tối 200k',
                  filled: true,
                  fillColor: isDark ? AppPalette.darkCard : Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _isParsingTrial
                  ? null
                  : () => _runTrialExpense(_trialExpenseController.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.fabSlate,
                foregroundColor: Colors.white,
                shape: const CircleBorder(),
                padding: const EdgeInsets.all(15),
              ),
              child: _isParsingTrial
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded, size: 20),
            ),
          ],
        ),
        if (_trialAiReply != null) ...[
          const SizedBox(height: 18),
          MascotSpeechBubble(
            greetingTitle: AiPersonaProvider.catalog[_selectedPersona]!.titleVi,
            message: _trialAiReply!,
          ),
        ],
        if (_trialRecordedCard != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppPalette.mintBorder),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppPalette.primarySoft,
                  child: Icon(Icons.check_rounded, color: AppPalette.primaryDark),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Đã ghi nhận: ${_trialRecordedCard!['groupName']}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        _trialRecordedCard!['note'].toString(),
                        style:
                            const TextStyle(fontSize: 12.5, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                Text(
                  Utils.currencyFormat(
                      (_trialRecordedCard!['amount'] as num).toDouble()),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppPalette.expense,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ── STEP 6: DAILY REMINDER & HOLD-TO-COMMIT RITUAL (ref_24..29) ──
  Widget _buildStepReminderAndCommit(bool isDark) {
    final userName = _nameController.text.trim().isEmpty
        ? 'Bạn'
        : _nameController.text.trim();
    final formattedTime =
        '${_reminderTime.hour.toString().padLeft(2, '0')}:${_reminderTime.minute.toString().padLeft(2, '0')}';

    return Column(
      children: [
        const Text(
          'Cam kết thói quen thịnh vượng',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),

        // Reminder Time Tile (ref_24)
        InkWell(
          onTap: () async {
            final picked = await showTimePicker(
              context: context,
              initialTime: _reminderTime,
            );
            if (picked != null) {
              setState(() => _reminderTime = picked);
            }
          },
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : AppPalette.primarySoft,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppPalette.mintBorder),
            ),
            child: Row(
              children: [
                const Icon(Icons.notifications_active_rounded,
                    color: AppPalette.primaryDark),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Giờ nhắc ghi chi tiêu mỗi ngày',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    formattedTime,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppPalette.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Pledge Card (ref_28)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: isDark ? AppPalette.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppPalette.mintBorder, width: 1.4),
          ),
          child: Text(
            '"Tôi, $userName, cam kết dành 30 giây mỗi ngày cùng Mochi ghi chép minh bạch, cắt giảm $_selectedCutback và chinh phục mục tiêu $_selectedGoal!"',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.5,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
        const SizedBox(height: 28),

        // Interactive Hold-to-Commit Ring around Mochi (ref_28..29)
        GestureDetector(
          onTapDown: (_) {
            HapticFeedback.lightImpact();
            _holdController.forward();
          },
          onTapUp: (_) {
            if (!_committed) _holdController.reverse();
          },
          onTapCancel: () {
            if (!_committed) _holdController.reverse();
          },
          child: AnimatedBuilder(
            animation: _holdController,
            builder: (context, _) {
              return Column(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 156,
                        height: 156,
                        child: CircularProgressIndicator(
                          value: _committed ? 1.0 : _holdController.value,
                          strokeWidth: 8,
                          backgroundColor:
                              AppPalette.primary.withValues(alpha: 0.16),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            _committed ? AppPalette.income : AppPalette.primary,
                          ),
                        ),
                      ),
                      Container(
                        width: 132,
                        height: 132,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _committed
                              ? AppPalette.income.withValues(alpha: 0.14)
                              : AppPalette.primarySoft,
                        ),
                        child: Center(
                          child: AiMascotWidget(
                            persona: _selectedPersona,
                            size: 98,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _committed
                        ? 'Tuyệt vời! Đang mở không gian của bạn... 🎉'
                        : 'Nhấn & giữ vào Mochi để ký cam kết',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color:
                          _committed ? AppPalette.income : AppPalette.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _completeWizard,
                    child: const Text('Hoặc chạm vào đây để vào thẳng Trang chủ'),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSelectablePill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? AppPalette.primary.withValues(alpha: 0.16)
              : (isDark ? AppPalette.darkCard : Colors.white),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? AppPalette.primary
                : (isDark ? AppPalette.darkBorder : AppPalette.lightBorder),
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 14.5,
                ),
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? AppPalette.primary : Colors.grey.shade400,
              size: 21,
            ),
          ],
        ),
      ),
    );
  }
}

class _SavingsGrowthCurvePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Baseline (without habit tracking)
    final basePaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    final basePath = Path()
      ..moveTo(0, h * 0.85)
      ..quadraticBezierTo(w * 0.5, h * 0.80, w, h * 0.68);
    canvas.drawPath(basePath, basePaint);

    // 2.5x Mochi AI Curve
    final growthPath = Path()
      ..moveTo(0, h * 0.85)
      ..cubicTo(w * 0.35, h * 0.78, w * 0.62, h * 0.38, w, h * 0.12);

    final fillPath = Path.from(growthPath)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          colors: [
            AppPalette.primary.withValues(alpha: 0.35),
            AppPalette.primary.withValues(alpha: 0.02),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    canvas.drawPath(
      growthPath,
      Paint()
        ..color = AppPalette.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawCircle(
      Offset(w, h * 0.12),
      5.5,
      Paint()..color = AppPalette.primaryDark,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
