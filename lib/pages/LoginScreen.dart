import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/pages/Onboarding/AiSetupWizardScreen.dart';
import 'package:onemorecoin/services/api_config.dart';
import 'package:onemorecoin/services/api_service.dart';
import 'package:onemorecoin/utils/ai_persona_provider.dart';
import 'package:onemorecoin/utils/app_localizations.dart';
import 'package:onemorecoin/utils/theme_provider.dart';
import 'package:onemorecoin/widgets/AiMascotWidget.dart';
import 'package:onemorecoin/widgets/session_dialogs.dart';
import 'package:provider/provider.dart';

class LoginScreen extends StatefulWidget {
  static const String routeName = '/login';
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  bool _cloudDbUnavailable = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    ApiConfig.ensureLoaded();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _navigateAfterAuth(StorageStageProxy storageStage) {
    final personaProv = context.read<AiPersonaProvider>();
    final userKey = storageStage.activePinKey;
    if (!personaProv.isWizardCompleted(userKey)) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const AiSetupWizardScreen()),
      );
    } else {
      Navigator.pushReplacementNamed(context, '/home');
    }
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _cloudDbUnavailable = false;
    });

    final storageStage = context.read<StorageStageProxy>();
    final error = await storageStage.loginUser(
      username: _usernameController.text.trim(),
      password: _passwordController.text,
      onLocalData: (summary) => askLocalDataChoice(context, summary),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (error == StorageStageProxy.loginCancelled) return;
    if (error == null) {
      _navigateAfterAuth(storageStage);
    } else if (error == 'CLOUD_DB_DOWN') {
      setState(() {
        _cloudDbUnavailable = true;
        _errorMessage =
            'Máy chủ đám mây (${ApiConfig.baseUrl}) hiện đang tạm ngưng CSDL và tài khoản "${_usernameController.text.trim()}" chưa có sẵn trên máy này.';
      });
    } else {
      setState(() => _errorMessage = error);
    }
  }

  Future<void> _provisionLocalAndEnter() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    final storageStage = context.read<StorageStageProxy>();
    final error = await storageStage.provisionLocalAccountAndLogin(
      username: _usernameController.text.trim(),
      password: _passwordController.text,
    );
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _errorMessage = error;
    });
    if (error != null) return;
    _navigateAfterAuth(storageStage);
  }

  Future<void> _skipLogin() async {
    if (_isSubmitting) return;
    final storageStage = context.read<StorageStageProxy>();
    await storageStage.enterAsGuest();
    if (!mounted) return;
    _navigateAfterAuth(storageStage);
  }

  void _goToRegister() {
    Navigator.pushNamed(context, '/register');
  }

  Future<void> _showServerConfigSheet() async {
    await ApiConfig.ensureLoaded();
    if (!mounted) return;

    final urlCtrl = TextEditingController(text: ApiConfig.baseUrl);
    bool offlineOnly = ApiConfig.isOfflineOnlyMode;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              18,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '⚙️ Cấu hình Máy chủ & Kết nối',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Khi chạy trên điện thoại thật cùng WiFi với Laptop, bạn có thể nhập IP LAN của máy tính (vd: http://192.168.1.10:3000) hoặc bật Chế độ Offline cục bộ.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: Colors.grey),
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Chế độ Offline cục bộ (SQLite 0ms)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Không gọi mạng — đăng ký/đăng nhập tức thì trên máy',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: offlineOnly,
                  activeColor: AppPalette.primary,
                  onChanged: (v) => setSheetState(() => offlineOnly = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  enabled: !offlineOnly,
                  decoration: const InputDecoration(
                    labelText: 'Địa chỉ API Backend',
                    hintText: 'http://192.168.1.10:3000',
                    prefixIcon: Icon(Icons.dns_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(
                      label: const Text('Cloud Render'),
                      onPressed: () => setSheetState(() {
                        offlineOnly = false;
                        urlCtrl.text = 'https://onecoin-backend.onrender.com';
                      }),
                    ),
                    ActionChip(
                      label: const Text('Android Emulator (10.0.2.2)'),
                      onPressed: () => setSheetState(() {
                        offlineOnly = false;
                        urlCtrl.text = 'http://10.0.2.2:3000';
                      }),
                    ),
                    ActionChip(
                      label: const Text('Localhost (Web/PC)'),
                      onPressed: () => setSheetState(() {
                        offlineOnly = false;
                        urlCtrl.text = 'http://localhost:3000';
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    await ApiConfig.setServerConfig(
                      customUrl: urlCtrl.text,
                      offlineOnly: offlineOnly,
                    );
                    ApiService.instance.resetReachabilityCache();
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      setState(() {
                        _errorMessage = null;
                        _cloudDbUnavailable = false;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AppPalette.income,
                          content: Text(
                            offlineOnly
                                ? 'Đã bật Chế độ Offline cục bộ!'
                                : 'Đã cập nhật máy chủ: ${ApiConfig.baseUrl}',
                          ),
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppPalette.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text(
                    'Lưu cấu hình kết nối',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final persona = context.watch<AiPersonaProvider>().persona;

    return Scaffold(
      backgroundColor: isDark ? AppPalette.darkBg : AppPalette.primarySoft,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Top Mascot Showcase + Server Settings Gear
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 16, 12),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      InkWell(
                        onTap: _showServerConfigSheet,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isDark ? AppPalette.darkCard : Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isDark
                                  ? AppPalette.darkBorder
                                  : AppPalette.mintBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                ApiConfig.isOfflineOnlyMode
                                    ? Icons.offline_bolt_rounded
                                    : Icons.cloud_sync_outlined,
                                size: 15,
                                color: AppPalette.primaryDark,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                ApiConfig.isOfflineOnlyMode
                                    ? 'Offline'
                                    : 'Máy chủ',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.primaryDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  AiMascotWidget(persona: persona, size: 102),
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? AppPalette.darkCard : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color:
                            isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
                      ),
                    ),
                    child: const Text(
                      'Mochi AI đã sẵn sàng đồng hành cùng ví của bạn ✨',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Rounded White Bottom Sheet Card (ref_06)
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: isDark ? AppPalette.darkCard : Colors.white,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(32)),
                  boxShadow: isDark
                      ? const []
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 24,
                            offset: const Offset(0, -4),
                          ),
                        ],
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 26, 24, 28),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          s.get('welcome_back') ?? 'Chào mừng trở lại!',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          s.get('login_to_manage') ??
                              'Đăng nhập để quản lý chi tiêu của bạn',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark
                                ? AppPalette.textSecondaryDark
                                : AppPalette.textSecondaryLight,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 20),

                        if (_errorMessage != null)
                          Container(
                            padding: const EdgeInsets.all(13),
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: (_cloudDbUnavailable
                                      ? AppPalette.warning
                                      : AppPalette.expense)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: (_cloudDbUnavailable
                                        ? AppPalette.warning
                                        : AppPalette.expense)
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      _cloudDbUnavailable
                                          ? Icons.cloud_off_rounded
                                          : Icons.error_outline_rounded,
                                      color: _cloudDbUnavailable
                                          ? const Color(0xFFD97706)
                                          : AppPalette.expense,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _errorMessage!,
                                        style: TextStyle(
                                          color: _cloudDbUnavailable
                                              ? (isDark
                                                  ? const Color(0xFFFBBF24)
                                                  : const Color(0xFFB45309))
                                              : AppPalette.expense,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (_cloudDbUnavailable) ...[
                                  const SizedBox(height: 10),
                                  ElevatedButton.icon(
                                    onPressed: _provisionLocalAndEnter,
                                    icon: const Icon(
                                        Icons.offline_bolt_rounded,
                                        size: 18),
                                    label: Text(
                                      'Khởi tạo "${_usernameController.text.trim()}" trên máy & Vào ngay',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppPalette.primaryDark,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: const StadiumBorder(),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),

                        TextFormField(
                          controller: _usernameController,
                          decoration: InputDecoration(
                            labelText: s.get('username_or_email') ??
                                'Tên đăng nhập hoặc Email',
                            prefixIcon: const Icon(Icons.person_outline_rounded),
                            filled: true,
                            fillColor: isDark
                                ? AppPalette.darkBg
                                : const Color(0xFFF7FAF9),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return s.get('please_enter_username_or_email') ??
                                  'Vui lòng nhập tên đăng nhập hoặc email';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),

                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          onFieldSubmitted: (_) => _login(),
                          decoration: InputDecoration(
                            labelText: s.get('password') ?? 'Mật khẩu',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                            ),
                            filled: true,
                            fillColor: isDark
                                ? AppPalette.darkBg
                                : const Color(0xFFF7FAF9),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return s.get('please_enter_password') ??
                                  'Vui lòng nhập mật khẩu';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 22),

                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isSubmitting ? null : _login,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppPalette.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(26),
                              ),
                            ),
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    s.get('login') ?? 'Đăng nhập',
                                    style: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        SizedBox(
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: _skipLogin,
                            icon: const Icon(Icons.bolt_rounded, size: 19),
                            label: Text(
                              s.get('skip_login') ?? 'Bỏ qua đăng nhập',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: isDark
                                  ? AppPalette.textPrimaryDark
                                  : AppPalette.fabSlate,
                              side: BorderSide(
                                color: isDark
                                    ? AppPalette.darkBorder
                                    : AppPalette.mintBorder,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(26),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              s.get('no_account') ?? 'Chưa có tài khoản? ',
                              style: TextStyle(
                                color: isDark
                                    ? AppPalette.textSecondaryDark
                                    : AppPalette.textSecondaryLight,
                                fontSize: 14.5,
                              ),
                            ),
                            GestureDetector(
                              onTap: _goToRegister,
                              child: Text(
                                s.get('register_now') ?? 'Đăng ký ngay',
                                style: const TextStyle(
                                  color: AppPalette.primaryDark,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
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
}

class Account {
  final String id;
  final String name;
  final String email;
  final String? username;

  Account({
    required this.id,
    required this.name,
    required this.email,
    this.username,
  });

  factory Account.fromJson(Map<String, dynamic> json) {
    return Account(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      username: json['username'],
    );
  }

  factory Account.fromString(String data) {
    var json = jsonDecode(data);
    return Account(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      username: json['username'],
    );
  }

  @override
  String toString() {
    return jsonEncode({
      'id': id,
      'name': name,
      'email': email,
      'username': username,
    });
  }
}
