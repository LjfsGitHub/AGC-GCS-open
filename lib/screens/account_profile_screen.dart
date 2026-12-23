import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_config.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/image_cache_service.dart';
import '../utils/api_error_localizer.dart';
import '../utils/auth_api_message_localizer.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../widgets/cached_network_image.dart';
import 'after_sales_screen.dart';
import 'blocked_users_screen.dart';
import 'login_screen.dart';
import 'points_redeem_screen.dart';
import '../utils/app_text.dart';

bool _isZhLocale(BuildContext context) =>
    Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

/// 登录与账号设置合成页：未登录显示登录/注册，Signed in显示紧凑信息（点击头像更换、右侧积分与说明）、修改密码/手机号入口、Sign out。
class AccountProfileScreen extends StatefulWidget {
  const AccountProfileScreen({super.key});

  @override
  State<AccountProfileScreen> createState() => _AccountProfileScreenState();
}

class _AccountProfileScreenState extends State<AccountProfileScreen> {
  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickAndUploadAvatar() async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) return;
    final source = await showAgcCenterSheet<ImageSource>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: Text(_t(ctx, zh: '从相册选择', en: 'Choose from Gallery')),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.camera_alt),
            title: Text(_t(ctx, zh: '拍照', en: 'Take Photo')),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
        ],
      ),
    );
    if (source == null || !mounted) return;
    final picker = ImagePicker();
    final xFile =
        await picker.pickImage(source: source, imageQuality: 85, maxWidth: 512);
    if (xFile == null || !mounted) return;
    final file = File(xFile.path);
    try {
      // Save旧头像URL用于后续清除缓存
      final oldAvatarUrl = auth.avatarUrl;

      final data = await ApiService().uploadAvatar(file);
      final url = data['avatar_url']?.toString();
      if (url != null) {
        await auth.updateAvatarUrl(url);

        // 清除旧头像缓存
        if (oldAvatarUrl != null && oldAvatarUrl.isNotEmpty) {
          await ImageCacheService().removeCache(oldAvatarUrl);
        }

        if (mounted) {
          _showSnack(_t(context, zh: '头像已更新', en: 'Avatar updated'));
        }
      }
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showSnack(localizeUserApiError(
          l10n,
          e,
          fallback: l10n.dtuSpeedUploadFailed,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ColorScheme glass = Theme.of(context).colorScheme;

    return AgcPageScaffold(
      title: _t(context, zh: '登录与账号设置', en: 'Login & Account Settings'),
      accentColor: AgcPalette.system,
      body: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          if (!auth.isLoggedIn) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final viewInsets = MediaQuery.viewInsetsOf(context);
                final availableHeight =
                    (constraints.maxHeight - viewInsets.bottom - 16)
                        .clamp(320.0, 620.0);
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 380,
                      maxHeight: availableHeight,
                    ),
                    child: AgcFlatPanel(
                      radius: AgcRadius.md,
                      padding: EdgeInsets.zero,
                      child: LoginScreen(
                        floating: true,
                        onSuccess: () {},
                        onSkip: () {
                          if (Navigator.of(context).canPop()) {
                            Navigator.of(context).pop();
                          }
                        },
                      ),
                    ),
                  ),
                );
              },
            );
          }
          // Signed in：紧凑布局，减少上下滑动
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 头像在左（点击更换），积分与说明在右
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tooltip(
                      message:
                          _t(context, zh: '点击更换头像', en: 'Tap to change avatar'),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: _pickAndUploadAvatar,
                          customBorder: const CircleBorder(),
                          child: auth.avatarUrl != null &&
                                  auth.avatarUrl!.isNotEmpty
                              ? AppCachedNetworkAvatar(
                                  avatarUrl: auth.avatarUrl,
                                  baseUrl: AppConfig.baseUrl,
                                  radius: 40,
                                  fallback: CircleAvatar(
                                    radius: 40,
                                    backgroundColor:
                                        glass.surfaceContainerHighest,
                                    child: Icon(Icons.person,
                                        size: 40, color: glass.onSurface),
                                  ),
                                )
                              : CircleAvatar(
                                  radius: 40,
                                  backgroundColor:
                                      glass.surfaceContainerHighest,
                                  child: Icon(Icons.person,
                                      size: 40, color: glass.onSurface),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            auth.nickname ??
                                auth.userInfo?['username']?.toString() ??
                                _t(context, zh: '已登录', en: 'Signed in'),
                            style: TextStyle(
                                color: glass.onSurface,
                                fontSize: 17,
                                fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _t(context,
                                zh: '${AppText.ui('积分: ')}${auth.points}',
                                en: 'Points: ${auth.points}'),
                            style: TextStyle(
                                color: glass.onSurfaceVariant, fontSize: 15),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _t(
                              context,
                              zh: AppText.ui('当他人下载你上传的配置时，你将获得 +1 积分（自己下载不计入）。'),
                              en: 'You get +1 point when others download your uploaded config (self-downloads do not count).',
                            ),
                            style: TextStyle(
                                color: glass.onSurfaceVariant, fontSize: 11),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _t(
                              context,
                              zh: AppText.ui('每 50 积分可兑换一次，你可以复制兑换码联系售后客服。'),
                              en: 'Every 50 points can be redeemed once. You can copy the redemption code for customer support.',
                            ),
                            style: TextStyle(
                                color: glass.onSurfaceVariant, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(height: 1),
                const SizedBox(height: 8),
                // 修改密码 → 独立界面
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.lock_outline,
                      color: glass.onSurface, size: 22),
                  title: Text(_t(context, zh: '修改密码', en: 'Change Password'),
                      style: TextStyle(color: glass.onSurface, fontSize: 15)),
                  trailing: Icon(Icons.chevron_right,
                      color: glass.onSurfaceVariant, size: 22),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => _ChangePasswordPage(
                          onSuccess: () => _showSnack(
                              _t(context, zh: '密码已更新', en: 'Password updated')),
                          onError: (msg) => _showSnack(msg),
                        ),
                      ),
                    );
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.phone_android,
                      color: glass.onSurface, size: 22),
                  title: Text(
                      _t(context, zh: '修改手机号', en: 'Change Phone Number'),
                      style: TextStyle(color: glass.onSurface, fontSize: 15)),
                  trailing: Icon(Icons.chevron_right,
                      color: glass.onSurfaceVariant, size: 22),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => _ChangePhonePage(
                          onSuccess: () => _showSnack(_t(context,
                              zh: AppText.ui('手机号已更新'), en: 'Phone number updated')),
                          onError: (msg) => _showSnack(msg),
                        ),
                      ),
                    );
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.card_giftcard,
                      color: glass.onSurface, size: 22),
                  title: Text(_t(context, zh: '积分兑换', en: 'Points Redemption'),
                      style: TextStyle(color: glass.onSurface, fontSize: 15)),
                  trailing: Icon(Icons.chevron_right,
                      color: glass.onSurfaceVariant, size: 22),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PointsRedeemScreen(),
                      ),
                    );
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.build_circle,
                      color: glass.onSurface, size: 22),
                  title: Text(AppLocalizations.of(context)!.afterSales,
                      style: TextStyle(color: glass.onSurface, fontSize: 15)),
                  trailing: Icon(Icons.chevron_right,
                      color: glass.onSurfaceVariant, size: 22),
                  onTap: () {
                    final ctx = context;
                    Navigator.of(ctx).push(
                      MaterialPageRoute(
                        builder: (_) {
                          return Scaffold(
                            // 深色下原来写死 #121212，比全站面板 #111A24 更黑，
                            // 一进售后页就像切到了另一个 App。统一走主题 surface。
                            backgroundColor: theme.colorScheme.surface,
                            body: SizedBox.expand(
                              child: AfterSalesScreen(
                                onBack: () => Navigator.of(ctx).pop(),
                                fullWidth: true,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                // Guideline 1.2：屏蔽必须可管理，入口与账号设置同屏。
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading:
                      Icon(Icons.block, color: glass.onSurface, size: 22),
                  title: Text(
                      _t(context, zh: '屏蔽用户', en: 'Blocked Users'),
                      style: TextStyle(color: glass.onSurface, fontSize: 15)),
                  subtitle: Text(
                    _t(context,
                        zh: '管理被屏蔽的用户与内容',
                        en: 'Manage blocked users and hidden content'),
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  ),
                  trailing: Icon(Icons.chevron_right,
                      color: glass.onSurfaceVariant, size: 22),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const BlockedUsersScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                // 账号删除入口：放在账号设置里，与退出登录同屏，审核员一眼能找到
                Text(
                  _t(context, zh: '危险操作', en: 'Danger zone'),
                  style: TextStyle(
                      color: theme.colorScheme.error,
                      fontSize: 13,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_forever_outlined,
                      color: theme.colorScheme.error, size: 22),
                  title: Text(
                    _t(context, zh: '删除账号', en: 'Delete Account'),
                    style: TextStyle(
                        color: theme.colorScheme.error, fontSize: 15),
                  ),
                  subtitle: Text(
                    _t(context,
                        zh: '永久删除账号及关联的个人数据',
                        en: 'Permanently delete your account and personal data'),
                    style: TextStyle(
                        color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  ),
                  trailing: Icon(Icons.chevron_right,
                      color: glass.onSurfaceVariant, size: 22),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const _DeleteAccountPage(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    await auth.logout();
                    if (!context.mounted) return;
                    context.read<AuthProvider>().markSkippedLogin();
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: glass.onSurface,
                    side: BorderSide(color: glass.outlineVariant),
                  ),
                  child: Text(_t(context, zh: '退出登录', en: 'Sign out')),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 修改密码独立页
class _ChangePasswordPage extends StatefulWidget {
  final VoidCallback onSuccess;
  final void Function(String msg) onError;

  const _ChangePasswordPage({required this.onSuccess, required this.onError});

  @override
  State<_ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<_ChangePasswordPage> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  InputDecoration _decoration(BuildContext context, String label,
      {String? hint}) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: glass.onSurfaceVariant),
      hintStyle: TextStyle(color: glass.onSurfaceVariant),
      filled: true,
      fillColor: glass.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        borderSide:
            BorderSide(color: glass.outlineVariant.withValues(alpha: 0.5)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        borderSide:
            BorderSide(color: glass.outlineVariant.withValues(alpha: 0.5)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  Future<void> _submit() async {
    final current = _currentController.text;
    final newP = _newController.text;
    final confirm = _confirmController.text;
    if (current.isEmpty) {
      widget.onError(
          _t(context, zh: '请输入当前密码', en: 'Please enter current password'));
      return;
    }
    if (newP.length < 6) {
      widget.onError(_t(context,
          zh: AppText.ui('新密码至少需要 6 个字符'),
          en: 'New password must be at least 6 characters'));
      return;
    }
    if (newP != confirm) {
      widget.onError(_t(context,
          zh: AppText.ui('两次输入的新密码不一致'), en: 'The two new passwords do not match'));
      return;
    }
    final auth = context.read<AuthProvider>();
    try {
      await auth.changePassword(current, newP);
      if (!mounted) return;
      widget.onSuccess();
      Navigator.of(context).pop();
    } catch (_) {
      widget.onError(localizedAuthApiSnack(
        AppLocalizations.of(context)!,
        auth.error,
        _t(context, zh: '更新失败', en: 'Update failed'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return AgcPageScaffold(
      title: _t(context, zh: '修改密码', en: 'Change Password'),
      accentColor: AgcPalette.system,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _currentController,
              style: TextStyle(color: glass.onSurface),
              decoration: _decoration(
                  context, _t(context, zh: '当前密码', en: 'Current password')),
              obscureText: true,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _newController,
              style: TextStyle(color: glass.onSurface),
              decoration: _decoration(
                context,
                _t(context, zh: '新密码', en: 'New password'),
                hint: _t(context, zh: '至少 6 个字符', en: 'At least 6 characters'),
              ),
              obscureText: true,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _confirmController,
              style: TextStyle(color: glass.onSurface),
              decoration: _decoration(context,
                  _t(context, zh: '确认新密码', en: 'Confirm new password')),
              obscureText: true,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                foregroundColor: glass.onSurface,
                backgroundColor: glass.surfaceContainerHigh,
                side: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Text(_t(context, zh: '确认更新', en: 'Confirm update')),
            ),
          ],
        ),
      ),
    );
  }
}

/// 修改手机号独立页
class _ChangePhonePage extends StatefulWidget {
  final VoidCallback onSuccess;
  final void Function(String msg) onError;

  const _ChangePhonePage({required this.onSuccess, required this.onError});

  @override
  State<_ChangePhonePage> createState() => _ChangePhonePageState();
}

class _ChangePhonePageState extends State<_ChangePhonePage> {
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  InputDecoration _decoration(BuildContext context, String label,
      {String? hint}) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: glass.onSurfaceVariant),
      hintStyle: TextStyle(color: glass.onSurfaceVariant),
      filled: true,
      fillColor: glass.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        borderSide:
            BorderSide(color: glass.outlineVariant.withValues(alpha: 0.5)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        borderSide:
            BorderSide(color: glass.outlineVariant.withValues(alpha: 0.5)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  Future<void> _submit() async {
    final password = _passwordController.text;
    final newPhone = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    if (password.isEmpty) {
      widget.onError(
          _t(context, zh: '请输入当前密码', en: 'Please enter current password'));
      return;
    }
    if (newPhone.length != 11) {
      widget.onError(_t(context,
          zh: AppText.ui('请输入 11 位新手机号'), en: 'Please enter an 11-digit new phone number'));
      return;
    }
    final auth = context.read<AuthProvider>();
    try {
      await auth.changePhone(password, newPhone);
      if (!mounted) return;
      widget.onSuccess();
      Navigator.of(context).pop();
    } catch (_) {
      widget.onError(localizedAuthApiSnack(
        AppLocalizations.of(context)!,
        auth.error,
        _t(context, zh: '更新失败', en: 'Update failed'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return AgcPageScaffold(
      title: _t(context, zh: '修改手机号', en: 'Change Phone Number'),
      accentColor: AgcPalette.system,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _passwordController,
              style: TextStyle(color: glass.onSurface),
              decoration: _decoration(context,
                  _t(context, zh: '当前密码（用于验证）', en: 'Current password')),
              obscureText: true,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _phoneController,
              style: TextStyle(color: glass.onSurface),
              decoration: _decoration(
                context,
                _t(context, zh: '新手机号', en: 'New phone number'),
                hint: _t(context, zh: '11 位数字', en: '11 digits'),
              ),
              keyboardType: TextInputType.phone,
              maxLength: 11,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                foregroundColor: glass.onSurface,
                backgroundColor: glass.surfaceContainerHigh,
                side: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Text(_t(context, zh: '确认更新', en: 'Confirm update')),
            ),
          ],
        ),
      ),
    );
  }
}

/// 删除账号独立页：数据说明 + 身份二次验证 + 一次确认 + 完成回执。
/// 入口在「登录与账号设置」的危险操作区，满足 5.1.1(v) 的「易于找到」与「保持知情」。
class _DeleteAccountPage extends StatefulWidget {
  const _DeleteAccountPage();

  @override
  State<_DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<_DeleteAccountPage> {
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  bool _acknowledged = false;
  bool _busy = false;
  bool _codeSent = false;
  String? _codeTarget;

  @override
  void dispose() {
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  InputDecoration _decoration(BuildContext context, String label,
      {String? hint}) {
    final glass = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: glass.onSurfaceVariant),
      hintStyle: TextStyle(color: glass.onSurfaceVariant),
      filled: true,
      fillColor: glass.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        borderSide:
            BorderSide(color: glass.outlineVariant.withValues(alpha: 0.5)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        borderSide:
            BorderSide(color: glass.outlineVariant.withValues(alpha: 0.5)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _sendCode() async {
    if (_busy) return;
    setState(() => _busy = true);
    final auth = context.read<AuthProvider>();
    try {
      final info = await auth.sendAccountDeletionCode();
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _codeTarget = info['target']?.toString();
      });
      _msg(_t(context, zh: '验证码已发送', en: 'Verification code sent'));
    } catch (_) {
      if (!mounted) return;
      _msg(auth.error ??
          _t(context, zh: '发送验证码失败', en: 'Failed to send code'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final password = _passwordController.text;
    final code = _codeController.text.trim();
    if (password.isEmpty && code.isEmpty) {
      _msg(_t(context,
          zh: '请输入当前密码或验证码',
          en: 'Enter your current password or verification code'));
      return;
    }
    if (!_acknowledged) {
      _msg(_t(context,
          zh: '请先确认你已了解删除不可恢复',
          en: 'Please confirm you understand deletion is permanent'));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
            _t(ctx, zh: '确认永久删除账号？', en: 'Permanently delete account?')),
        content: Text(_t(ctx,
            zh: '删除后无法恢复，账号将立即退出登录。',
            en: 'This cannot be undone. You will be signed out immediately.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_t(ctx, zh: '取消', en: 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_t(ctx, zh: '删除', en: 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final auth = context.read<AuthProvider>();
    try {
      await auth.deleteAccount(password: password, code: code);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(_t(ctx, zh: '账号已删除', en: 'Account deleted')),
          content: Text(_t(ctx,
              zh: '你的账号与关联个人数据已从服务器删除。',
              en: 'Your account and associated personal data have been deleted from our servers.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(_t(ctx, zh: '好的', en: 'OK')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      auth.markSkippedLogin();
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      if (!mounted) return;
      _msg(auth.error ?? _t(context, zh: '删除失败', en: 'Deletion failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final glass = Theme.of(context).colorScheme;
    return AgcPageScaffold(
      title: _t(context, zh: '删除账号', en: 'Delete Account'),
      accentColor: AgcPalette.system,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _t(context,
                  zh: '删除后，账号、登录凭证、昵称、头像、积分记录与论坛发布内容将被永久移除，无法恢复。',
                  en: 'Deleting your account permanently removes your sign-in credentials, nickname, avatar, points history and forum posts. This cannot be undone.'),
              style: TextStyle(
                  color: glass.onSurface, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 12),
            Text(
              _t(context,
                  zh: '按法律法规与财务审计要求，订单、售后工单、兑换码与收款凭证的记录会保留，但其中与你身份相关的姓名、手机号、邮箱、地址会被清除。删除立即生效，完成后自动退出登录。',
                  en: 'To comply with legal and financial record-keeping requirements, order, after-sales, redemption and payment records are retained, but your name, phone number, email and address are removed from them. Deletion takes effect immediately and you will be signed out.'),
              style: TextStyle(
                  color: glass.onSurfaceVariant, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _passwordController,
              style: TextStyle(color: glass.onSurface),
              decoration: _decoration(
                context,
                _t(context, zh: '当前密码', en: 'Current password'),
                hint: _t(context,
                    zh: '用手机验证码注册的账号可改用下方验证码',
                    en: 'Accounts created with an SMS code can use the code below'),
              ),
              obscureText: true,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _codeController,
                    style: TextStyle(color: glass.onSurface),
                    decoration: _decoration(context,
                        _t(context, zh: '验证码', en: 'Verification code')),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy ? null : _sendCode,
                  child: Text(_codeSent
                      ? _t(context, zh: '重新发送', en: 'Resend')
                      : _t(context, zh: '获取验证码', en: 'Send code')),
                ),
              ],
            ),
            if (_codeTarget != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _t(context,
                      zh: '验证码已发送至 $_codeTarget',
                      en: 'A code was sent to $_codeTarget'),
                  style:
                      TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                ),
              ),
            const SizedBox(height: 16),
            CheckboxListTile(
              value: _acknowledged,
              onChanged: (v) => setState(() => _acknowledged = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                _t(context,
                    zh: '我已了解此操作不可恢复',
                    en: 'I understand this cannot be undone'),
                style: TextStyle(color: glass.onSurface, fontSize: 14),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: glass.error,
                foregroundColor: glass.onError,
              ),
              child: Text(_busy
                  ? _t(context, zh: '正在删除…', en: 'Deleting…')
                  : _t(context,
                      zh: '永久删除账号', en: 'Permanently delete account')),
            ),
          ],
        ),
      ),
    );
  }
}
