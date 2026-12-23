import 'dart:async';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../utils/auth_api_message_localizer.dart';

/// 找回密码：输入邮箱 → 获取验证码 → 验证码 + 新密码 → 重置
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _startCooldown() {
    _cooldownSeconds = 60;
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        if (_cooldownSeconds <= 1) {
          _cooldownSeconds = 0;
          t.cancel();
        } else {
          _cooldownSeconds--;
        }
      });
    });
  }

  InputDecoration _inputDecoration(String label, {String? hint}) {
    // 依赖全局 inputDecorationTheme（扁平实色填充）。
    return InputDecoration(labelText: label, hintText: hint);
  }

  Future<void> _sendCode() async {
    final l10n = AppLocalizations.of(context)!;
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showSnack(l10n.authEnterEmail);
      return;
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      _showSnack(l10n.authInvalidEmailFormat);
      return;
    }
    try {
      await context.read<AuthProvider>().requestPasswordReset(email);
      if (!mounted) return;
      _showSnack(l10n.authVerificationSentCheckEmail);
      _startCooldown();
    } catch (_) {
      if (!mounted) return;
      _showSnack(localizedAuthApiSnack(
        l10n,
        context.read<AuthProvider>().error,
        l10n.authSendFailed,
      ));
    }
  }

  Future<void> _resetPassword() async {
    final l10n = AppLocalizations.of(context)!;
    final email = _emailController.text.trim();
    final code = _codeController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmController.text;
    if (email.isEmpty ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      _showSnack(l10n.authEnterValidEmail);
      return;
    }
    if (code.length < 4) {
      _showSnack(l10n.authEnterVerificationCode);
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
    try {
      await context.read<AuthProvider>().resetPassword(email, code, password);
      if (!mounted) return;
      _showSnack(l10n.authPasswordResetSuccess);
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      _showSnack(localizedAuthApiSnack(
        l10n,
        context.read<AuthProvider>().error,
        l10n.authResetFailed,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text(l10n.authRecoverPasswordTitle)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            Text(
              l10n.authRecoverPasswordIntro,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _emailController,
              decoration: _inputDecoration(l10n.authLabelEmail,
                  hint: l10n.authHintEmailReceiveCode),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _codeController,
                    decoration: _inputDecoration(l10n.authLabelVerificationCode,
                            hint: l10n.authHintVerificationCode6Digits)
                        .copyWith(counterText: ''),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 6,
                    textInputAction: TextInputAction.next,
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: _cooldownSeconds > 0 ? null : _sendCode,
                  child: Text(_cooldownSeconds > 0
                      ? '${_cooldownSeconds}s'
                      : l10n.authGetVerificationCode),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _passwordController,
              decoration: _inputDecoration(l10n.authLabelNewPassword,
                  hint: l10n.authHintPasswordAtLeast6),
              obscureText: true,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _confirmController,
              decoration: _inputDecoration(l10n.authLabelConfirmNewPassword),
              obscureText: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _resetPassword(),
            ),
            const SizedBox(height: 28),
            Consumer<AuthProvider>(
              builder: (_, auth, __) {
                return FilledButton(
                  onPressed: auth.loading ? null : _resetPassword,
                  child: auth.loading
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l10n.authButtonResetPassword),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
