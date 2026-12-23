import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../screens/login_screen.dart';
import '../../theme/agc_tokens.dart';
import '../agc/agc_empty_state.dart';
import '../../utils/app_text.dart';

/// 未登录时展示登录引导（浏览不拦，互动才拦）。
class ForumLoginGate extends StatelessWidget {
  const ForumLoginGate({
    super.key,
    required this.message,
    this.compact = false,
  });

  final String message;
  final bool compact;

  Future<void> _openLogin(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const LoginScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context).languageCode.startsWith('zh');
    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AgcSpacing.md,
          vertical: AgcSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AgcSurface.textSecondary(context),
                    ),
              ),
            ),
            TextButton(
              onPressed: () => _openLogin(context),
              child: Text(isZh ? AppText.tr('去登录', 'Sign in') : 'Sign in'),
            ),
          ],
        ),
      );
    }
    return AgcEmptyState(
      icon: Icons.login,
      title: message,
      actionLabel: isZh ? '登录' : 'Sign in',
      onAction: () => _openLogin(context),
    );
  }
}

void forumRequireLogin(
  BuildContext context, {
  required String message,
  required VoidCallback onLoggedIn,
}) {
  if (context.read<AuthProvider>().isLoggedIn) {
    onLoggedIn();
    return;
  }
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => const LoginScreen(),
    ),
  );
}
