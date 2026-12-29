import 'package:flutter/material.dart';
import 'package:onemorecoin/model/StorageStage.dart';
import 'package:onemorecoin/pages/Onboarding/AiSetupWizardScreen.dart';
import 'package:onemorecoin/utils/ai_persona_provider.dart';
import 'package:onemorecoin/utils/app_localizations.dart';
import 'package:onemorecoin/utils/theme_provider.dart';
import 'package:onemorecoin/widgets/AiMascotWidget.dart';
import 'package:onemorecoin/widgets/session_dialogs.dart';
import 'package:provider/provider.dart';

class RegisterScreen extends StatefulWidget {
  static const String routeName = '/register';
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _displayNameController.dispose();
    _emailController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;

    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() {
        _errorMessage =
            S.of(context).get('password_not_match') ?? 'Mật khẩu xác nhận không khớp';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final storageStage = context.read<StorageStageProxy>();
    final username = _usernameController.text.trim();
    final password = _passwordController.text;

    final error = await storageStage.registerUser(
      username: username,
      email: _emailController.text.trim(),
      password: password,
      displayName: _displayNameController.text.trim(),
    );

    if (!mounted) return;

    if (error != null) {
      setState(() {
        _isSubmitting = false;
        _errorMessage = error;
      });
      return;
    }

    // Tự động đăng nhập và mở ngay Trình Thiết Lập Mochi AI cho tài khoản mới
    final loginErr = await storageStage.loginUser(
      username: username,
      password: password,
      onLocalData: (summary) => askLocalDataChoice(context, summary),
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (loginErr == null) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AiSetupWizardScreen()),
        (route) => false,
      );
    } else {
      Navigator.pop(context);
    }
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
            // Top bar + Mascot (ref_06)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const Spacer(),
                  AiMascotWidget(persona: persona, size: 78),
                  const Spacer(),
                  const SizedBox(width: 40),
                ],
              ),
            ),

            // Rounded Bottom Auth Card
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
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          s.get('create_new_account') ?? 'Bắt đầu tài khoản mới',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          s.get('fill_info_to_register') ??
                              'Tạo tài khoản để cá nhân hóa Mochi AI của riêng bạn',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark
                                ? AppPalette.textSecondaryDark
                                : AppPalette.textSecondaryLight,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 20),

                        if (_errorMessage != null)
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: AppPalette.expense.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppPalette.expense.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline_rounded,
                                    color: AppPalette.expense, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(
                                      color: AppPalette.expense,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        TextFormField(
                          controller: _displayNameController,
                          decoration: InputDecoration(
                            labelText:
                                s.get('display_name') ?? 'Tên hiển thị (vd: Xuân Cường)',
                            prefixIcon: const Icon(Icons.badge_outlined),
                            filled: true,
                            fillColor: isDark
                                ? AppPalette.darkBg
                                : const Color(0xFFF7FAF9),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return s.get('please_enter_display_name') ??
                                  'Vui lòng nhập tên hiển thị';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            labelText: s.get('email') ?? 'Email',
                            prefixIcon: const Icon(Icons.email_outlined),
                            filled: true,
                            fillColor: isDark
                                ? AppPalette.darkBg
                                : const Color(0xFFF7FAF9),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return s.get('please_enter_email') ??
                                  'Vui lòng nhập email';
                            }
                            if (!value.contains('@') || !value.contains('.')) {
                              return s.get('invalid_email') ?? 'Email không hợp lệ';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: _usernameController,
                          decoration: InputDecoration(
                            labelText: s.get('username') ?? 'Tên đăng nhập',
                            prefixIcon: const Icon(Icons.person_outline_rounded),
                            filled: true,
                            fillColor: isDark
                                ? AppPalette.darkBg
                                : const Color(0xFFF7FAF9),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return s.get('please_enter_username') ??
                                  'Vui lòng nhập tên đăng nhập';
                            }
                            if (value.trim().length < 3) {
                              return s.get('username_min_length') ??
                                  'Tên đăng nhập phải có ít nhất 3 ký tự';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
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
                            if (value.length < 6) {
                              return s.get('password_min_length') ??
                                  'Mật khẩu phải có ít nhất 6 ký tự';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: _confirmPasswordController,
                          obscureText: _obscureConfirmPassword,
                          onFieldSubmitted: (_) => _register(),
                          decoration: InputDecoration(
                            labelText:
                                s.get('confirm_password') ?? 'Xác nhận mật khẩu',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureConfirmPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscureConfirmPassword =
                                      !_obscureConfirmPassword;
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
                              return s.get('please_confirm_password') ??
                                  'Vui lòng xác nhận mật khẩu';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 22),

                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isSubmitting ? null : _register,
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
                                    s.get('register') ?? 'Đăng ký & Thiết lập AI',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 18),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              s.get('already_have_account') ?? 'Đã có tài khoản? ',
                              style: TextStyle(
                                color: isDark
                                    ? AppPalette.textSecondaryDark
                                    : AppPalette.textSecondaryLight,
                                fontSize: 14.5,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Text(
                                s.get('login') ?? 'Đăng nhập',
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
