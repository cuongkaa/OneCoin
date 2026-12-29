import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:onemorecoin/utils/money_input.dart';
import 'package:onemorecoin/pages/Onboarding/AiSetupWizardScreen.dart';
import 'package:onemorecoin/pages/Onboarding/WelcomeCarouselScreen.dart';
import 'package:onemorecoin/pages/Profile/ProfileSecurity.dart';
import 'package:onemorecoin/services/AppUpdateService.dart';
import 'package:onemorecoin/utils/Utils.dart';
import 'package:onemorecoin/utils/ai_persona_provider.dart';
import 'package:onemorecoin/widgets/AiMascotWidget.dart';
import 'package:onemorecoin/widgets/AppUpdateDialog.dart';
import 'package:onemorecoin/widgets/PinDialog.dart';
import 'package:onemorecoin/widgets/session_dialogs.dart';
import 'package:onemorecoin/services/sync_queue.dart';
import 'package:provider/provider.dart';

import '../Objects/AlertDiaLogItem.dart';
import '../model/AppNotificationModel.dart';
import '../model/BudgetModel.dart';
import '../model/GroupModel.dart';
import '../model/LoanModel.dart';
import '../model/ReminderModel.dart';
import '../model/StorageStage.dart';
import '../model/TransactionModel.dart';
import '../model/WalletModel.dart';
import '../utils/app_localizations.dart';
import '../utils/currency_provider.dart';
import '../utils/language_provider.dart';
import '../utils/theme_provider.dart';
import '../widgets/AlertDiaLog.dart';
import 'ExportBackupScreen.dart';
import 'LoginScreen.dart';
import 'Reminders/RemindersScreen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool islogin = false;
  Account? user;
  AppVersionInfo? _appVersion;

  @override
  void initState() {
    super.initState();
    AppUpdateService.getCurrentVersion().then((info) {
      if (mounted) {
        setState(() => _appVersion = info);
      }
    });
  }

  Future<void> _showPersonaSwitcherSheet(BuildContext context) async {
    final personaProv = context.read<AiPersonaProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    await showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return Consumer<AiPersonaProvider>(
          builder: (ctx, prov, _) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Chọn tính cách Trợ lý Mochi AI',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  ...AiPersona.values.map((p) {
                    final meta = AiPersonaProvider.catalog[p]!;
                    final selected = prov.persona == p;
                    return GestureDetector(
                      onTap: () async {
                        await personaProv.setPersona(p);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: selected
                              ? (isDark
                                  ? meta.primaryColor.withValues(alpha: 0.18)
                                  : meta.softBgColor)
                              : (isDark ? AppPalette.darkBg : Colors.white),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: selected
                                ? meta.primaryColor
                                : (isDark
                                    ? AppPalette.darkBorder
                                    : AppPalette.lightBorder),
                            width: selected ? 1.6 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(meta.badgeEmoji,
                                style: const TextStyle(fontSize: 26)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    meta.titleVi,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Text(
                                    meta.subtitleVi,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selected)
                              Icon(Icons.check_circle_rounded,
                                  color: meta.primaryColor),
                          ],
                        ),
                      ),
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

  Future<void> _showManageWalletsSheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return Consumer<WalletModelProxy>(
          builder: (ctx, walletProxy, _) {
            final wallets = walletProxy.getAll();
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Quản lý Ví của bạn',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: wallets.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (ctx, idx) {
                        final w = wallets[idx];
                        return ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: AppPalette.primarySoft,
                            child: Icon(Icons.account_balance_wallet_rounded,
                                color: AppPalette.primaryDark, size: 20),
                          ),
                          title: Text(
                            w.name ?? 'Ví',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(Utils.currencyFormat(w.balance ?? 0)),
                          trailing: wallets.length > 1
                              ? IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      color: AppPalette.expense),
                                  onPressed: () => walletProxy.delete(w),
                                )
                              : null,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final nameCtrl = TextEditingController();
                      final balCtrl = TextEditingController();
                      await showDialog(
                        context: ctx,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('Thêm ví mới'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextField(
                                controller: nameCtrl,
                                decoration: const InputDecoration(
                                    labelText: 'Tên ví mới'),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: balCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [amountFormatter()],
                                decoration: InputDecoration(
                                    labelText: 'Số dư ban đầu',
                                    suffixText:
                                        CurrencyProvider.currentCurrency),
                              ),
                            ],
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dCtx),
                              child: const Text('Hủy'),
                            ),
                            ElevatedButton(
                              onPressed: () async {
                                final n = nameCtrl.text.trim();
                                if (n.isNotEmpty) {
                                  final b = amountFromInput(balCtrl.text);
                                  await walletProxy.add(
                                    WalletModel(
                                      walletProxy.getId(),
                                      name: n,
                                      icon:
                                          'assets/images/icon_wallet_primary.png',
                                      balance: b,
                                      currency:
                                          CurrencyProvider.currentCurrency,
                                      isReport: true,
                                    ),
                                  );
                                }
                                if (dCtx.mounted) Navigator.pop(dCtx);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppPalette.primary,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text('Tạo'),
                            ),
                          ],
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Thêm ví mới'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showManageCategoriesSheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return Consumer<GroupModelProxy>(
          builder: (ctx, groupProxy, _) {
            final groups = groupProxy.getAll();
            final exp = groups.where((g) => g.type == 'expense').toList();
            final inc = groups.where((g) => g.type == 'income').toList();

            Future<void> addCat(String type) async {
              final ctrl = TextEditingController();
              await showDialog(
                context: ctx,
                builder: (dCtx) => AlertDialog(
                  title: Text(type == 'expense'
                      ? 'Thêm danh mục chi phí'
                      : 'Thêm danh mục thu nhập'),
                  content: TextField(
                    controller: ctrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                        hintText: 'Tên danh mục mới...'),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx),
                      child: const Text('Hủy'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        final n = ctrl.text.trim();
                        if (n.isNotEmpty) {
                          await groupProxy.add(
                            GroupModel(
                              groupProxy.getId(),
                              1,
                              name: n,
                              type: type,
                              icon: Icons.category_rounded.codePoint.toString(),
                            ),
                          );
                        }
                        if (dCtx.mounted) Navigator.pop(dCtx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppPalette.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Lưu'),
                    ),
                  ],
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Center(
                      child: Text(
                        'Danh mục Thu & Chi',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Chi phí',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...exp.map((g) => Chip(
                              backgroundColor: AppPalette.primarySoft,
                              label: Text(g.name ?? ''),
                              onDeleted: exp.length > 2
                                  ? () => groupProxy.delete(g)
                                  : null,
                            )),
                        ActionChip(
                          backgroundColor: AppPalette.fabSlate,
                          label: const Text('+ Thêm mới',
                              style: TextStyle(color: Colors.white)),
                          onPressed: () => addCat('expense'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text('Thu nhập',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...inc.map((g) => Chip(
                              backgroundColor: AppPalette.primarySoft,
                              label: Text(g.name ?? ''),
                              onDeleted: inc.length > 1
                                  ? () => groupProxy.delete(g)
                                  : null,
                            )),
                        ActionChip(
                          backgroundColor: AppPalette.fabSlate,
                          label: const Text('+ Thêm mới',
                              style: TextStyle(color: Colors.white)),
                          onPressed: () => addCat('income'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showEditProfileDialog(BuildContext context) async {
    if (user == null) return;
    final s = S.of(context);
    final nameController = TextEditingController(text: user!.name);
    final usernameController = TextEditingController(text: user!.username);
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(s.get('edit_profile') ?? 'Chỉnh sửa hồ sơ'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: s.get('name') ?? 'Tên hiển thị',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return s.get('please_enter_name') ?? 'Vui lòng nhập tên';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: usernameController,
                  decoration: InputDecoration(
                    labelText: s.get('username') ?? 'Tên đăng nhập',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return s.get('please_enter_username') ??
                          'Vui lòng nhập tên đăng nhập';
                    }
                    if (value.contains(' ')) {
                      return s.get('username_no_spaces') ??
                          'Tên đăng nhập không được có khoảng trắng';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.get('cancel') ?? 'Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  final newName = nameController.text.trim();
                  final newUsername = usernameController.text.trim();

                  final error =
                      await context.read<StorageStageProxy>().updateProfile(
                            oldUsername: user!.username ?? 'guest',
                            newUsername: newUsername,
                            newName: newName,
                          );

                  if (!context.mounted) return;
                  if (error != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(error),
                        backgroundColor: AppPalette.expense,
                      ),
                    );
                  } else {
                    if (ctx.mounted) Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                            s.get('profile_updated') ?? 'Đã cập nhật hồ sơ'),
                        backgroundColor: AppPalette.income,
                      ),
                    );
                  }
                }
              },
              child: Text(s.get('save') ?? 'Lưu'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _removeAllData(BuildContext context, [String? username]) async {
    final s = S.of(context);

    if (username != null) {
      final proxy = context.read<StorageStageProxy>();
      final hasPin = await proxy.hasPin(username);
      if (hasPin) {
        if (!context.mounted) return;
        final pin = await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PinDialog(title: s.get('enter_pin') ?? 'Nhập mã PIN'),
          ),
        );
        if (pin == null) return;

        final isValid = await proxy.verifyPin(username, pin);
        if (!isValid) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(s.get('incorrect_pin') ?? 'Mã PIN không chính xác'),
              backgroundColor: AppPalette.expense,
            ),
          );
          return;
        }
      } else {
        if (!context.mounted) return;
        final wantToCreate = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(s.get('pin_required_title') ?? 'Yêu cầu mã PIN'),
            content: Text(
              s.get('pin_required_desc') ??
                  'Bạn cần tạo mã PIN để thực hiện hành động nhạy cảm này. Tạo ngay?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.get('cancel') ?? 'Huỷ'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  s.get('create_pin_now') ?? 'Tạo mã PIN ngay',
                  style: const TextStyle(color: AppPalette.primaryDark),
                ),
              ),
            ],
          ),
        );

        if (wantToCreate == true && context.mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProfileSecurity()),
          );
        }
        return;
      }
    }

    if (!context.mounted) return;
    showAlertDialog(
      context: context,
      title: Text(
          s.get('delete_all_confirm') ?? 'Xác nhận xoá toàn bộ dữ liệu?'),
      optionItems: [
        AlertDiaLogItem(
          text: s.get('delete') ?? 'Xoá',
          textStyle: const TextStyle(
              color: AppPalette.expense, fontWeight: FontWeight.w700),
          okOnPressed: () async {
            final session = context.read<StorageStageProxy>();
            final messenger = ScaffoldMessenger.of(context);
            final doneText = s.get('delete_all_data') ?? 'Xoá toàn bộ dữ liệu';
            String? password;
            if (await session.hasCloudData()) {
              if (!context.mounted) return;
              password = await askPasswordToWipe(context);
              if (password == null) return;
            }
            final error = await session.deleteAllData(password: password);
            messenger.showSnackBar(
              SnackBar(
                content: Text(error ?? '$doneText: hoàn tất'),
                backgroundColor:
                    error == null ? AppPalette.income : AppPalette.expense,
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
        ),
      ],
      cancelItem: AlertDiaLogItem(
        text: s.get('cancel') ?? 'Huỷ',
        textStyle: const TextStyle(color: AppPalette.primaryDark),
        okOnPressed: () {},
      ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    // Phải chờ xoá xong dữ liệu người này rồi mới cho người khác đăng nhập.
    final session = context.read<StorageStageProxy>();
    if (!await confirmAndLogout(context, session)) return;
    navigator.pushNamedAndRemoveUntil('/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final currencyProvider = context.watch<CurrencyProvider>();
    final languageProvider = context.watch<LanguageProvider>();
    final personaProv = context.watch<AiPersonaProvider>();
    final s = S.of(context);
    final isDark = themeProvider.isDarkMode;

    islogin = context.watch<StorageStageProxy>().isLogin;
    final currentUser = context.watch<StorageStageProxy>().getCurrentUser();
    if (currentUser != null) {
      user = Account.fromString(jsonEncode(currentUser));
    } else {
      user = null;
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 100),
          children: [
            // ── 1. TOP HEADER + SUN/MOON QUICK TOGGLE CIRCLE (ref_31) ──
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  languageProvider.locale.languageCode == 'en'
                      ? 'Settings'
                      : 'Cài đặt',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                InkWell(
                  onTap: () => themeProvider.toggleTheme(!isDark),
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isDark ? AppPalette.darkCard : Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? AppPalette.darkBorder
                            : AppPalette.lightBorder,
                      ),
                    ),
                    child: Icon(
                      isDark
                          ? Icons.wb_sunny_rounded
                          : Icons.nightlight_round,
                      color: isDark
                          ? const Color(0xFFFBBF24)
                          : AppPalette.fabSlate,
                      size: 21,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ── 2. CENTER MOCHI AI MASCOT & PROFILE IDENTITY (ref_31) ──
            Center(
              child: Column(
                children: [
                  AiMascotWidget(
                    persona: personaProv.persona,
                    size: 108,
                    onTap: () => _showPersonaSwitcherSheet(context),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => _showPersonaSwitcherSheet(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppPalette.darkCard
                            : AppPalette.primarySoft,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppPalette.mintBorder),
                      ),
                      child: Text(
                        '${personaProv.meta.badgeEmoji} ${personaProv.meta.titleVi} • Đổi tính cách',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.primaryDark,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (islogin && user != null)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          user!.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.edit_outlined,
                              size: 18, color: AppPalette.primaryDark),
                          onPressed: () => _showEditProfileDialog(context),
                        ),
                      ],
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context, rootNavigator: true)
                              .popAndPushNamed('/login');
                        },
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Đăng nhập đồng bộ đám mây'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppPalette.primary,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── 3. CARD GROUP 1: CÀI ĐẶT VÍ VÀ DANH MỤC (ref_31) ──
            _buildSectionLabel('Cài đặt ví và danh mục'),
            _buildGroupCard(
              context: context,
              children: [
                _buildSettingTile(
                  icon: Icons.account_balance_wallet_rounded,
                  iconColor: AppPalette.primaryDark,
                  title: 'Quản lý danh sách ví',
                  subtitle:
                      '${context.watch<WalletModelProxy>().getAll().length} ví đang hoạt động',
                  onTap: () => _showManageWalletsSheet(context),
                ),
                _buildDivider(context),
                _buildSettingTile(
                  icon: Icons.category_rounded,
                  iconColor: const Color(0xFFF59E0B),
                  title: 'Danh mục Thu & Chi',
                  subtitle: 'Tùy chỉnh nhãn cho mô hình ML',
                  onTap: () => _showManageCategoriesSheet(context),
                ),
                _buildDivider(context),
                ListTile(
                  leading: _buildSettingIcon(
                      Icons.payments_rounded, AppPalette.income),
                  title: Text(
                    s.get('unit') ?? 'Đơn vị tiền tệ chính',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                  trailing: DropdownButton<String>(
                    value: currencyProvider.currency,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 'VND', child: Text('🇻🇳 VND (đ)')),
                      DropdownMenuItem(value: 'USD', child: Text('🇺🇸 USD (\$)')),
                    ],
                    onChanged: (val) {
                      if (val != null) currencyProvider.toggleCurrency(val);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ── 4. CARD GROUP 2: CÀI ĐẶT TÀI KHOẢN & BẢO MẬT (ref_31) ──
            _buildSectionLabel('Cài đặt tài khoản'),
            _buildGroupCard(
              context: context,
              children: [
                _buildSettingTile(
                  icon: Icons.smart_toy_rounded,
                  iconColor: personaProv.meta.primaryColor,
                  title: 'Tính cách Trợ lý Mochi AI',
                  subtitle: personaProv.meta.titleVi,
                  onTap: () => _showPersonaSwitcherSheet(context),
                ),
                _buildDivider(context),
                ListTile(
                  leading: _buildSettingIcon(
                      Icons.language_rounded, const Color(0xFF3B82F6)),
                  title: const Text(
                    'Ngôn ngữ ứng dụng',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                  trailing: DropdownButton<String>(
                    value: languageProvider.locale.languageCode,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 'vi', child: Text('Tiếng Việt')),
                      DropdownMenuItem(value: 'en', child: Text('English')),
                    ],
                    onChanged: (val) {
                      if (val != null) languageProvider.toggleLanguage(val);
                    },
                  ),
                ),
                _buildDivider(context),
                _buildSettingTile(
                  icon: Icons.shield_rounded,
                  iconColor: AppPalette.primaryDark,
                  title: s.get('security') ?? 'Bảo mật & Khóa mã PIN',
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(
                          builder: (_) => const ProfileSecurity()),
                    );
                  },
                ),
                _buildDivider(context),
                _buildSettingTile(
                  icon: Icons.alarm_rounded,
                  iconColor: const Color(0xFF8B5CF6),
                  title: s.get('payment_reminders') ?? 'Lịch nhắc thanh toán',
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(
                          builder: (_) => const RemindersScreen()),
                    );
                  },
                ),
                _buildDivider(context),
                _buildSettingTile(
                  icon: Icons.cloud_download_rounded,
                  iconColor: AppPalette.income,
                  title: s.get('export_backup') ?? 'Sao lưu & Xuất báo cáo CSV',
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(
                          builder: (_) => const ExportBackupScreen()),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ── 5. INDIVIDUAL SUPPORT & SYSTEM TILES (ref_31) ──
            _buildSectionLabel('Trợ giúp & Khác'),
            _buildGroupCard(
              context: context,
              children: [
                _buildSettingTile(
                  icon: Icons.flag_rounded,
                  iconColor: AppPalette.primary,
                  title: 'Thiết lập lại mục tiêu & Cam kết AI',
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            const AiSetupWizardScreen(standaloneReplay: true),
                      ),
                    );
                  },
                ),
                _buildDivider(context),
                _buildSettingTile(
                  icon: Icons.auto_stories_rounded,
                  iconColor: const Color(0xFF0EA5E9),
                  title: 'Xem lại giới thiệu tính năng',
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            const WelcomeCarouselScreen(replayMode: true),
                      ),
                    );
                  },
                ),
                _buildDivider(context),
                if (user != null) ...[
                  ValueListenableBuilder<SyncStatus>(
                    valueListenable: SyncQueue.instance.status,
                    builder: (context, status, _) => _buildSettingTile(
                      icon: status.failed > 0
                          ? Icons.sync_problem_rounded
                          : Icons.cloud_sync_rounded,
                      iconColor: status.failed > 0
                          ? AppPalette.expense
                          : AppPalette.primary,
                      title: 'Đồng bộ đám mây',
                      subtitle: status.failed > 0
                          ? '${status.failed} thay đổi bị lỗi, chạm để xử lý'
                          : status.pending > 0
                              ? '${status.pending} thay đổi đang chờ gửi'
                              : 'Đã đồng bộ, chạm để kiểm tra ngay',
                      onTap: () => syncFromProfile(context),
                    ),
                  ),
                  _buildDivider(context),
                ],
                _buildSettingTile(
                  icon: Icons.system_update_rounded,
                  iconColor: AppPalette.primaryDark,
                  title: 'Kiểm tra cập nhật ứng dụng',
                  subtitle: _appVersion != null
                      ? 'Phiên bản hiện tại: ${_appVersion!.displayLabel}'
                      : 'Tự động tải & cài bản mới từ GitHub',
                  onTap: () => AppUpdateDialog.checkManually(context),
                ),
                _buildDivider(context),
                _buildSettingTile(
                  icon: Icons.support_agent_rounded,
                  iconColor: AppPalette.fabSlate,
                  title: s.get('support') ?? 'Hỗ trợ & Hướng dẫn sử dụng',
                  onTap: () => Navigator.pushNamed(context, '/profile_support'),
                ),
                if (islogin) ...[
                  _buildDivider(context),
                  _buildSettingTile(
                    icon: Icons.logout_rounded,
                    iconColor: const Color(0xFFF59E0B),
                    title: s.get('logout') ?? 'Đăng xuất tài khoản',
                    onTap: () => _signOut(context),
                  ),
                ],
                _buildDivider(context),
                ListTile(
                  leading: _buildSettingIcon(
                      Icons.delete_forever_rounded, AppPalette.expense),
                  title: Text(
                    s.get('delete_all_data') ?? 'Xoá toàn bộ dữ liệu',
                    style: const TextStyle(
                      color: AppPalette.expense,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  onTap: () => _removeAllData(context, user?.username),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Center(
              child: Text(
                'OneMoreCoin • Mochi AI ${_appVersion != null ? _appVersion!.displayLabel : 'v1.0.0'} (ĐATN)',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: Colors.grey,
        ),
      ),
    );
  }

  Widget _buildGroupCard({
    required BuildContext context,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildDivider(BuildContext context) {
    return Divider(
      height: 1,
      indent: 58,
      color: Theme.of(context).dividerColor,
    );
  }

  Widget _buildSettingTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: _buildSettingIcon(icon, iconColor),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
      ),
      subtitle: subtitle != null
          ? Text(subtitle, style: const TextStyle(fontSize: 12))
          : null,
      trailing: const Icon(Icons.chevron_right_rounded, color: Colors.grey),
      onTap: onTap,
    );
  }

  Widget _buildSettingIcon(IconData icon, Color color) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}
