import 'dart:async';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../constants/country_codes.dart';
import '../providers/auth_provider.dart';
import '../services/storage_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/auth_api_message_localizer.dart';
import '../utils/app_text.dart';
import 'forgot_password_screen.dart';
import 'privacy_policy_screen.dart';
import 'terms_of_service_screen.dart';

/// 登录 / 注册页。
///
/// - [floating] = true 时以「我的」页内嵌卡片的形式呈现（无品牌头、无 Scaffold 背景）。
/// - 协议勾选栏位于表单滚动区内（不再贴页面底部），避免被 SnackBar 遮挡导致
///   「点了登录却没有任何请求」。
/// - 未勾选时弹出模态确认，确认后自动继续本次登录 / 注册。
class LoginScreen extends StatefulWidget {
  const LoginScreen(
      {super.key, this.floating = false, this.onSuccess, this.onSkip});

  final bool floating;
  final VoidCallback? onSuccess;
  final VoidCallback? onSkip;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  final _regEmailController = TextEditingController();
  final _regCodeController = TextEditingController();
  final _regPhoneController = TextEditingController();
  final _regNicknameController = TextEditingController();
  final _regPasswordController = TextEditingController();
  final _regConfirmController = TextEditingController();

  int _tabIndex = 0;

  int _regCooldownSeconds = 0;
  Timer? _regCooldownTimer;

  /// 协议同意状态（持久化，同意过一次就不再拦截）。
  /// App Store Guideline 1.2 要求 EULA 在登录注册前呈现。
  static const String _termsAgreedKey = 'auth_terms_agreed_v1';
  bool _agreedToTerms = false;

  bool _obscureLoginPassword = true;
  bool _obscureRegPassword = true;
  bool _obscureRegConfirm = true;

  CountryCode _loginCountryCode = kDefaultCountryCode;
  CountryCode _regCountryCode = kDefaultCountryCode;

  @override
  void initState() {
    super.initState();
    _agreedToTerms = StorageService().getBool(_termsAgreedKey, false);
    unawaited(_restoreAgreementState());
    // 清掉上一个页面遗留的提示条（如麦克风权限提示），避免遮挡登录页内容。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    });
  }

  /// StorageService 没有全局初始化入口，这里主动 init 后再读取，避免
  /// 「已同意过却每次都要重新勾」。
  Future<void> _restoreAgreementState() async {
    try {
      await StorageService().init();
      if (!mounted) return;
      final saved = StorageService().getBool(_termsAgreedKey, false);
      if (saved && !_agreedToTerms) {
        setState(() => _agreedToTerms = true);
      }
    } catch (_) {
      // 存储不可用时按「未同意」处理，不影响登录页可用性。
    }
  }

  Future<void> _persistAgreement(bool value) async {
    try {
      await StorageService().init();
      await StorageService().setBool(_termsAgreedKey, value);
    } catch (_) {
      // 忽略持久化失败：本次会话内仍以内存状态为准。
    }
  }

  @override
  void dispose() {
    _regCooldownTimer?.cancel();
    _accountController.dispose();
    _passwordController.dispose();
    _regEmailController.dispose();
    _regCodeController.dispose();
    _regPhoneController.dispose();
    _regNicknameController.dispose();
    _regPasswordController.dispose();
    _regConfirmController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- 基础交互

  void _switchTab(int index) {
    if (index == _tabIndex) return;
    FocusScope.of(context).unfocus();
    setState(() => _tabIndex = index);
  }

  void _startRegisterCooldown() {
    _regCooldownSeconds = 60;
    _regCooldownTimer?.cancel();
    _regCooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        if (_regCooldownSeconds <= 1) {
          _regCooldownSeconds = 0;
          t.cancel();
        } else {
          _regCooldownSeconds--;
        }
      });
    });
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AgcRadius.md)),
      duration: const Duration(seconds: 3),
    ));
  }

  void _toggleAgree() {
    final next = !_agreedToTerms;
    setState(() => _agreedToTerms = next);
    unawaited(_persistAgreement(next));
  }

  /// 未勾选时弹出模态确认；确认后视为已同意并继续登录 / 注册。
  Future<bool> _ensureAgreed() async {
    if (_agreedToTerms) return true;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        void open(Widget page) {
          Navigator.of(ctx).push<void>(
            MaterialPageRoute<void>(builder: (_) => page),
          );
        }

        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            AppText.tr('同意用户协议', 'Accept the Terms'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppText.tr(
                    '登录或注册前，请阅读并同意以下条款。继续即表示您已阅读并接受这些条款。',
                    'Before signing in or registering, please read and accept the following terms. Continuing means you have read and accepted them.',
                  ),
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => open(
                        const TermsOfServiceScreen(showAgreeAction: false),
                      ),
                      child: Text(AppText.tr('《用户协议》', 'Terms of Service')),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => open(const PrivacyPolicyScreen()),
                      child: Text(AppText.tr('《隐私政策》', 'Privacy Policy')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(AppText.tr('取消', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(AppText.tr('同意并继续', 'Agree and continue')),
            ),
          ],
        );
      },
    );
    if (agreed == true) {
      if (mounted) setState(() => _agreedToTerms = true);
      unawaited(_persistAgreement(true));
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------------- 业务动作

  Future<void> _login() async {
    final l10n = AppLocalizations.of(context)!;
    if (!await _ensureAgreed()) return;
    if (!mounted) return;
    final raw = _accountController.text.trim();
    final password = _passwordController.text;
    if (raw.isEmpty || password.isEmpty) {
      _showSnack(l10n.authSnackEnterEmailPhonePassword);
      return;
    }
    // 含 @ 视为邮箱，否则视为手机号（区号 + 输入框数字）
    final String account = raw.contains('@')
        ? raw
        : (_loginCountryCode.code + raw.replaceAll(RegExp(r'\D'), ''));
    final auth = context.read<AuthProvider>();
    // 不 await，让请求与 UI 分离：loading 由 Provider 驱动，界面保持可响应
    auth.login(account, password).then((_) {
      if (!mounted) return;
      if (widget.onSuccess != null) {
        widget.onSuccess!();
      } else {
        Navigator.of(context).pop(true);
      }
    }).catchError((_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      _showSnack(localizedAuthApiSnack(
        l10n,
        context.read<AuthProvider>().error,
        l10n.authLoginFailed,
      ));
    });
  }

  Future<void> _register() async {
    final l10n = AppLocalizations.of(context)!;
    if (!await _ensureAgreed()) return;
    if (!mounted) return;
    final email = _regEmailController.text.trim();
    final digits = _regPhoneController.text.replaceAll(RegExp(r'\D'), '');
    final fullPhone = _regCountryCode.code + digits;
    final nickname = _regNicknameController.text.trim();
    final password = _regPasswordController.text;
    final confirm = _regConfirmController.text;
    if (email.isEmpty) {
      _showSnack(l10n.authEnterEmail);
      return;
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      _showSnack(l10n.authInvalidEmailFormat);
      return;
    }
    if (digits.length < 10) {
      _showSnack(l10n.authEnterValidPhone);
      return;
    }
    if (nickname.isEmpty) {
      _showSnack(l10n.authEnterNickname);
      return;
    }
    if (password.length < 6) {
      _showSnack(l10n.authPasswordMinLength6);
      return;
    }
    if (password != confirm) {
      _showSnack(l10n.authPasswordMismatch);
      return;
    }
    final code = _regCodeController.text.trim();
    if (code.isEmpty || code.length < 4) {
      _showSnack(l10n.authEnterVerificationCode);
      return;
    }
    final auth = context.read<AuthProvider>();
    auth.register(email, code, fullPhone, nickname, password).then((_) {
      if (!mounted) return;
      if (widget.onSuccess != null) {
        widget.onSuccess!();
      } else {
        Navigator.of(context).pop(true);
      }
    }).catchError((_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      _showSnack(localizedAuthApiSnack(
        l10n,
        context.read<AuthProvider>().error,
        l10n.authRegisterFailed,
      ));
    });
  }

  Future<void> _sendRegisterCode() async {
    final l10n = AppLocalizations.of(context)!;
    final em = _regEmailController.text.trim();
    if (em.isEmpty) {
      _showSnack(l10n.authPleaseEnterEmailFirst);
      return;
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(em)) {
      _showSnack(l10n.authInvalidEmailFormat);
      return;
    }
    final regDigits = _regPhoneController.text.replaceAll(RegExp(r'\D'), '');
    final regFullPhone = _regCountryCode.code + regDigits;
    try {
      await context.read<AuthProvider>().sendRegisterEmailCode(
            em,
            registerPhone: regDigits.length >= 10 ? regFullPhone : null,
          );
      if (!mounted) return;
      _showSnack(l10n.authVerificationSentCheckEmail);
      _startRegisterCooldown();
    } catch (_) {
      if (!mounted) return;
      _showSnack(localizedAuthApiSnack(
        l10n,
        context.read<AuthProvider>().error,
        l10n.authSendFailed,
      ));
    }
  }

  void _ensureFocusedFieldVisible(BuildContext targetContext) {
    Future.delayed(const Duration(milliseconds: 260), () {
      if (!mounted || !targetContext.mounted) return;
      Scrollable.ensureVisible(
        targetContext,
        alignment: 0.45,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
      );
    });
  }

  // ---------------------------------------------------------------- 视觉组件

  Color _fieldFill(ColorScheme scheme, bool isDark) =>
      isDark ? AgcSpaceColors.panelElevated : scheme.surfaceContainerHighest;

  BorderRadius get _fieldRadius => BorderRadius.circular(14);

  InputDecoration _inputDecoration(
    String label, {
    String? hint,
    Widget? prefix,
    Widget? suffixIcon,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = scheme.outlineVariant.withValues(alpha: 0.55);
    OutlineInputBorder outline(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: _fieldRadius,
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
      floatingLabelStyle: TextStyle(color: scheme.primary, fontSize: 14),
      hintStyle:
          TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
      filled: true,
      fillColor: _fieldFill(scheme, isDark),
      isDense: false,
      counterText: '',
      prefixIcon: prefix,
      prefixIconConstraints: prefix == null
          ? null
          : const BoxConstraints(minWidth: 44, maxWidth: 112),
      suffixIcon: suffixIcon,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: outline(borderColor),
      enabledBorder: outline(borderColor),
      focusedBorder: outline(scheme.primary, 1.6),
      errorBorder: outline(scheme.error),
      focusedErrorBorder: outline(scheme.error, 1.6),
    );
  }

  Widget _fieldPrefixIcon(IconData data, ColorScheme scheme) => SizedBox(
        width: 44,
        height: 44,
        child: Icon(data, size: 20, color: scheme.onSurfaceVariant),
      );

  /// 国家码作为输入框内的前缀（与账号输入框同一外框），
  /// 避免「国家码独占一列、密码框缩进」造成的左右边缘不齐。
  Widget _countryPrefix(
      ColorScheme scheme, CountryCode value, ValueChanged<CountryCode> onChanged) {
    final screenHeight = MediaQuery.of(context).size.height;
    return Container(
      width: 96,
      height: 40,
      margin: const EdgeInsets.only(right: 4),
      decoration: BoxDecoration(
        border: Border(
          right: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      alignment: Alignment.center,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<CountryCode>(
          value: value,
          isDense: true,
          isExpanded: true,
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          borderRadius: BorderRadius.circular(14),
          style: TextStyle(color: scheme.onSurface, fontSize: 13),
          icon: Icon(Icons.keyboard_arrow_down_rounded,
              color: scheme.onSurfaceVariant, size: 18),
          menuMaxHeight: (screenHeight * 0.4).clamp(200.0, 320.0),
          padding: const EdgeInsets.only(left: 6, right: 2),
          items: kCountryCodes
              .map((c) => DropdownMenuItem<CountryCode>(
                    value: c,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(c.flag, style: const TextStyle(fontSize: 15)),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            c.dial,
                            style: const TextStyle(fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ))
              .toList(),
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
    );
  }

  /// 自定义分段切换器（替代裸 TabBar，视觉更统一）。
  Widget _buildTabSwitcher(ColorScheme scheme, AppLocalizations l10n) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget item(int index, String label) {
      final selected = _tabIndex == index;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _switchTab(index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? (isDark ? AgcSpaceColors.panel : scheme.surface)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      )
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.md),
      ),
      child: Row(
        children: [
          item(0, l10n.authLogin),
          item(1, l10n.authRegister),
        ],
      ),
    );
  }

  /// 协议勾选栏：位于表单滚动区内，永远不会被底部提示条遮挡。
  Widget _buildAgreementBar(ColorScheme scheme) {
    final linkStyle = TextStyle(
      color: scheme.primary,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: scheme.primary.withValues(alpha: 0.6),
    );
    final plainStyle = TextStyle(
      color: scheme.onSurfaceVariant,
      fontSize: 13,
      height: 1.45,
    );

    void openTerms() => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const TermsOfServiceScreen(showAgreeAction: false),
          ),
        );
    void openPrivacy() => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const PrivacyPolicyScreen()),
        );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleAgree,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: _agreedToTerms ? scheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _agreedToTerms
                        ? scheme.primary
                        : scheme.outlineVariant,
                    width: 1.5,
                  ),
                ),
                child: _agreedToTerms
                    ? Icon(Icons.check_rounded,
                        size: 14, color: scheme.onPrimary)
                    : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(AppText.tr('我已阅读并同意', 'I have read and agree to the '),
                        style: plainStyle),
                    GestureDetector(
                      onTap: openTerms,
                      child: Text(
                          AppText.tr('《用户协议》', 'Terms of Service'),
                          style: linkStyle),
                    ),
                    Text(AppText.tr('和', ' and '), style: plainStyle),
                    GestureDetector(
                      onTap: openPrivacy,
                      child: Text(AppText.tr('《隐私政策》', 'Privacy Policy'),
                          style: linkStyle),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _primaryButton({
    required String label,
    required bool loading,
    required VoidCallback onPressed,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          disabledBackgroundColor: scheme.primary.withValues(alpha: 0.45),
          disabledForegroundColor: scheme.onPrimary.withValues(alpha: 0.8),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
        child: loading
            ? SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  valueColor: AlwaysStoppedAnimation<Color>(scheme.onPrimary),
                ),
              )
            : Text(label),
      ),
    );
  }

  Widget _passwordSuffix(bool obscure, VoidCallback onToggle, ColorScheme scheme) {
    return IconButton(
      onPressed: onToggle,
      iconSize: 20,
      splashRadius: 20,
      tooltip: obscure
          ? AppText.tr('显示密码', 'Show password')
          : AppText.tr('隐藏密码', 'Hide password'),
      icon: Icon(
        obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        color: scheme.onSurfaceVariant,
      ),
    );
  }

  // ---------------------------------------------------------------- 表单

  Widget _buildLoginForm(ColorScheme scheme, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _accountController,
          style: TextStyle(color: scheme.onSurface, fontSize: 15),
          decoration: _inputDecoration(
            l10n.authLabelEmailOrPhone,
            hint: l10n.authHintPhoneDigitsOnly,
            prefix: _countryPrefix(scheme, _loginCountryCode,
                (v) => setState(() => _loginCountryCode = v)),
          ),
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 14),
        Builder(
          builder: (ctx) => Focus(
            onFocusChange: (hasFocus) {
              if (hasFocus) _ensureFocusedFieldVisible(ctx);
            },
            child: TextField(
              controller: _passwordController,
              style: TextStyle(color: scheme.onSurface, fontSize: 15),
              decoration: _inputDecoration(
                l10n.authLabelPassword,
                prefix: _fieldPrefixIcon(Icons.lock_outline_rounded, scheme),
                suffixIcon: _passwordSuffix(
                  _obscureLoginPassword,
                  () => setState(
                      () => _obscureLoginPassword = !_obscureLoginPassword),
                  scheme,
                ),
              ),
              obscureText: _obscureLoginPassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _login(),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () {
              Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
              );
            },
            child: Text(
              l10n.authForgotPasswordLink,
              style: TextStyle(
                color: scheme.primary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Consumer<AuthProvider>(
          builder: (_, auth, __) => _primaryButton(
            label: l10n.authLogin,
            loading: auth.loading,
            onPressed: () => _login(),
          ),
        ),
        _buildAgreementBar(scheme),
        const SizedBox(height: 6),
        Center(
          child: TextButton(
            onPressed: () => _switchTab(1),
            child: Text(
              l10n.authNoAccountGoRegister,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRegisterForm(ColorScheme scheme, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _regEmailController,
          style: TextStyle(color: scheme.onSurface, fontSize: 15),
          decoration: _inputDecoration(
            l10n.authLabelEmail,
            hint: l10n.authHintEmailForLogin,
            prefix: _fieldPrefixIcon(Icons.alternate_email_rounded, scheme),
          ),
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _regCodeController,
                style: TextStyle(color: scheme.onSurface, fontSize: 15),
                decoration: _inputDecoration(
                  l10n.authLabelVerificationCode,
                  hint: l10n.authHintVerificationCode6Digits,
                  prefix: _fieldPrefixIcon(Icons.verified_user_outlined, scheme),
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 6,
                textInputAction: TextInputAction.next,
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 58,
              child: OutlinedButton(
                onPressed:
                    _regCooldownSeconds > 0 ? null : _sendRegisterCode,
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.primary,
                  side: BorderSide(
                      color: scheme.primary.withValues(alpha: 0.55)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
                child: Text(
                  _regCooldownSeconds > 0
                      ? '${_regCooldownSeconds}s'
                      : l10n.authGetVerificationCode,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regPhoneController,
          style: TextStyle(color: scheme.onSurface, fontSize: 15),
          decoration: _inputDecoration(
            l10n.authLabelPhone,
            hint: l10n.authHintPhoneInputDigitsOnly,
            prefix: _countryPrefix(scheme, _regCountryCode,
                (v) => setState(() => _regCountryCode = v)),
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 15,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regNicknameController,
          style: TextStyle(color: scheme.onSurface, fontSize: 15),
          decoration: _inputDecoration(
            l10n.authLabelNickname,
            prefix: _fieldPrefixIcon(Icons.badge_outlined, scheme),
          ),
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regPasswordController,
          style: TextStyle(color: scheme.onSurface, fontSize: 15),
          decoration: _inputDecoration(
            l10n.authLabelPassword,
            hint: l10n.authHintPasswordAtLeast6,
            prefix: _fieldPrefixIcon(Icons.lock_outline_rounded, scheme),
            suffixIcon: _passwordSuffix(
              _obscureRegPassword,
              () => setState(() => _obscureRegPassword = !_obscureRegPassword),
              scheme,
            ),
          ),
          obscureText: _obscureRegPassword,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regConfirmController,
          style: TextStyle(color: scheme.onSurface, fontSize: 15),
          decoration: _inputDecoration(
            l10n.authLabelConfirmPassword,
            prefix: _fieldPrefixIcon(Icons.lock_reset_rounded, scheme),
            suffixIcon: _passwordSuffix(
              _obscureRegConfirm,
              () => setState(() => _obscureRegConfirm = !_obscureRegConfirm),
              scheme,
            ),
          ),
          obscureText: _obscureRegConfirm,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _register(),
        ),
        const SizedBox(height: 16),
        Consumer<AuthProvider>(
          builder: (_, auth, __) => _primaryButton(
            label: l10n.authRegister,
            loading: auth.loading,
            onPressed: () => _register(),
          ),
        ),
        _buildAgreementBar(scheme),
      ],
    );
  }

  Widget _buildBrandHeader(ColorScheme scheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Container(
          width: 74,
          height: 74,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AgcSpaceColors.electricBlue
                    .withValues(alpha: isDark ? 0.30 : 0.14),
                blurRadius: 26,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.asset(
              'assets/images/logo.webp',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: scheme.primary,
                child: Icon(Icons.flight_takeoff_rounded,
                    color: scheme.onPrimary, size: 36),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          AppConfig.appName,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          AppText.tr('专业无人机地面站', 'Professional Drone Ground Station'),
          style: TextStyle(
            fontSize: 13,
            letterSpacing: 0.3,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildCard(ColorScheme scheme, {required Widget child}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AgcSpaceColors.panelGlass : scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
              color: isDark
                  ? AgcSpaceColors.line.withValues(alpha: 0.9)
                  : scheme.outlineVariant.withValues(alpha: 0.95),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.07),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: child,
    );
  }

  Widget _buildForms(ColorScheme scheme, AppLocalizations l10n) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: KeyedSubtree(
        key: ValueKey<int>(_tabIndex),
        child: _tabIndex == 0
            ? _buildLoginForm(scheme, l10n)
            : _buildRegisterForm(scheme, l10n),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final isDark = theme.brightness == Brightness.dark;

    if (widget.floating) {
      // 内嵌到「我的 → 登录」时按内容自适应高度：
      // 内容短则卡片收紧（不留大片空白），内容长则由 Flexible 收缩并滚动。
      return Material(
        type: MaterialType.transparency,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AgcRadius.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AgcRadius.md),
                      child: Image.asset(
                        'assets/images/logo.webp',
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 40,
                          height: 40,
                          color: scheme.primary,
                          child: Icon(Icons.flight_takeoff_rounded,
                              color: scheme.onPrimary, size: 22),
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppConfig.appName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppText.tr(
                                '专业无人机地面站', 'Professional Drone Ground Station'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.onSkip != null)
                      TextButton(
                        onPressed: widget.onSkip,
                        child: Text(
                          l10n.authSkipLogin,
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: 13),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildTabSwitcher(scheme, l10n),
              ),
              Flexible(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: _buildForms(scheme, l10n),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor:
          isDark ? AgcSpaceColors.voidBlack : scheme.surface,
      body: Container(
        decoration: isDark
            ? const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AgcSpaceColors.deepSpace,
                    AgcSpaceColors.voidBlack,
                  ],
                ),
              )
            : null,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 44,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildBrandHeader(scheme),
                          const SizedBox(height: 26),
                          _buildCard(
                            scheme,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildTabSwitcher(scheme, l10n),
                                const SizedBox(height: 18),
                                _buildForms(scheme, l10n),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'v${AppConfig.appVersion}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
