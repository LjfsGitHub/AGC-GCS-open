import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../providers/forum_provider.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import 'about_screen.dart';
import 'account_profile_screen.dart';
import 'map_settings_screen.dart';
import 'my_uploads_screen.dart';
import 'voice_control_screen.dart';
import 'virtual_joystick_settings_screen.dart';
import 'physical_joystick_settings_screen.dart';
import 'map_cache_management_screen.dart';
import 'voice_settings_screen.dart';
import 'ai_settings_screen.dart';
import '../utils/app_text.dart';

bool _settingsIsZh(BuildContext context) =>
    Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

String _settingsLocalText(
  BuildContext context, {
  required String zh,
  required String en,
}) =>
    _settingsIsZh(context) ? zh : en;

/// 系统设置索引：统一入口，顶部个人信息头 + 分组扁平子页。
class SystemSettingsScreen extends StatelessWidget {
  const SystemSettingsScreen({super.key, this.showAppBar = true});

  final bool showAppBar;

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isLoggedIn =
        context.select<AuthProvider, bool>((auth) => auth.isLoggedIn);
    final hasForumUnread = isLoggedIn &&
        context.select<ForumProvider, bool>(
            (forum) => forum.hasUnreadNotifications);

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(
        AgcSpacing.md,
        AgcSpacing.sm,
        AgcSpacing.md,
        AgcSpacing.sm + 72,
      ),
      children: [
        const _ProfileHeader(),
        const SizedBox(height: AgcSpacing.md),
        AgcSettingsSection(
          title: _settingsLocalText(context, zh: AppText.tr('社区', 'Community'), en: 'Community'),
          children: [
            AgcSettingsTile(
              title: _settingsLocalText(
                context,
                zh: AppText.ui('我的上传配置/论坛'),
                en: 'My uploads & forum',
              ),
              subtitle: _settingsLocalText(
                context,
                zh: AppText.ui('查看、编辑或删除我发布的配置与帖子'),
                en: 'View, edit or delete your shared configs and posts',
              ),
              icon: Icons.cloud_upload_outlined,
              trailing: _SettingsUnreadTrailing(showBadge: hasForumUnread),
              onTap: () => _push(context, const MyUploadsScreen()),
            ),
          ],
        ),
        AgcSettingsSection(
          title: l10n.interfaceSettings,
          children: [
            AgcSettingsTile(
              title: l10n.interfaceSettings,
              subtitle: l10n.switchAppTheme,
              icon: Icons.display_settings,
              trailing: const _Chevron(),
              onTap: () => context.push('/settings/interface'),
            ),
            AgcSettingsTile(
              title: l10n.telemetrySettings,
              icon: Icons.speed,
              trailing: const _Chevron(),
              onTap: () => context.push('/settings/telemetry'),
            ),
            AgcSettingsTile(
              title: l10n.languageSettings,
              icon: Icons.language,
              accentColor: AgcPalette.secondary,
              trailing: const _Chevron(),
              onTap: () => context.push('/settings/language'),
            ),
          ],
        ),
        AgcSettingsSection(
          title: l10n.aiSettings,
          children: [
            AgcSettingsTile(
              title: l10n.aiSettings,
              subtitle: l10n.aiRequiresLoginDescription,
              icon: Icons.smart_toy_outlined,
              trailing: const _Chevron(),
              onTap: () => _push(
                context,
                AISettingsScreen(onBack: () => Navigator.of(context).pop()),
              ),
            ),
          ],
        ),
        AgcSettingsSection(
          title: l10n.mapCacheManagement,
          children: [
            AgcSettingsTile(
              title: l10n.mapCacheManagement,
              subtitle: l10n.viewAndClearMapCache,
              icon: Icons.storage,
              trailing: const _Chevron(),
              onTap: () => _push(context, const MapCacheManagementScreen()),
            ),
            AgcSettingsTile(
              title: l10n.settings,
              icon: Icons.map_outlined,
              trailing: const _Chevron(),
              onTap: () => _push(
                context,
                MapSettingsScreen(
                  embedded: false,
                  onBack: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
        AgcSettingsSection(
          title: l10n.virtualJoystick,
          children: [
            AgcSettingsTile(
              title: l10n.virtualJoystick,
              icon: Icons.gamepad_outlined,
              trailing: const _Chevron(),
              onTap: () =>
                  _push(context,
                      const VirtualJoystickSettingsScreen(embedded: false)),
            ),
            AgcSettingsTile(
              title: l10n.virtualJoystickSettings,
              icon: Icons.sports_esports_outlined,
              trailing: const _Chevron(),
              onTap: () => _push(
                context,
                PhysicalJoystickSettingsScreen(
                    onBack: () => Navigator.of(context).pop()),
              ),
            ),
            AgcSettingsTile(
              title: l10n.voiceSettings,
              subtitle: l10n.voiceSettingsMenuSubtitle,
              icon: Icons.volume_up_outlined,
              trailing: const _Chevron(),
              onTap: () => _push(
                context,
                VoiceSettingsScreen(
                  embedded: false,
                  onBack: () => Navigator.of(context).pop(),
                ),
              ),
            ),
            AgcSettingsTile(
              title: l10n.voiceControl,
              icon: Icons.mic_none,
              trailing: const _Chevron(),
              onTap: () => _push(
                context,
                Scaffold(
                  appBar: AppBar(title: Text(l10n.voiceControl)),
                  body: const SafeArea(child: VoiceControlScreen()),
                ),
              ),
            ),
          ],
        ),
        AgcSettingsSection(
          title: l10n.about,
          accentColor: AgcPalette.secondary,
          children: [
            AgcSettingsTile(
              title: l10n.about,
              icon: Icons.info_outline,
              accentColor: AgcPalette.secondary,
              trailing: const _Chevron(),
              onTap: () => _push(
                context,
                AboutScreen(onBack: () => Navigator.of(context).pop()),
              ),
            ),
          ],
        ),
      ],
    );

    if (!showAppBar) {
      // 和首页同一层背景：玻璃卡片需要有颜色的东西可采样
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            SafeArea(child: body),
          ],
        ),
      );
    }
    return AgcPageScaffold(
      title: l10n.systemSettings,
      body: body,
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron();
  @override
  Widget build(BuildContext context) {
    return Icon(Icons.chevron_right,
        color: Theme.of(context).colorScheme.onSurfaceVariant);
  }
}

class _SettingsUnreadTrailing extends StatelessWidget {
  const _SettingsUnreadTrailing({required this.showBadge});

  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showBadge)
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: scheme.error,
              shape: BoxShape.circle,
            ),
          ),
        if (showBadge) const SizedBox(width: 8),
        const _Chevron(),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        final loggedIn = auth.isLoggedIn;
        final name = loggedIn
            ? (auth.userInfo?['nickname'] ??
                    auth.userInfo?['username'] ??
                    l10n.connected)
                .toString()
            : l10n.login;
        final subtitle = loggedIn
            ? '${l10n.points}: ${auth.points}'
            : l10n.loginToUseCloudFeatures;
        final isLight = Theme.of(context).brightness == Brightness.light;
        return Material(
          // 账号卡也走玻璃：设置页里分区卡和这张卡必须是同一材质
          color: isLight
              ? const Color(0x8AFFFFFF)
              : Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AgcRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AgcRadius.md),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                  builder: (_) => const AccountProfileScreen()),
            ),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AgcRadius.md),
                border: Border.all(
                  color: isLight
                      ? Colors.white.withValues(alpha: 0.9)
                      : Colors.white.withValues(alpha: 0.13),
                ),
              ),
              padding: const EdgeInsets.all(AgcSpacing.md),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor:
                        AgcPalette.connection.withValues(alpha: 0.18),
                    child: Icon(
                      loggedIn ? Icons.person : Icons.person_outline,
                      color: AgcPalette.connection,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: AgcSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: scheme.onSurface),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
