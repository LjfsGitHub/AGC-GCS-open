import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../providers/auth_provider.dart';
import '../widgets/agc/agc.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'map_cache_management_screen.dart';
import 'language_settings_screen.dart';
import 'interface_settings_screen.dart';
import 'virtual_joystick_settings_screen.dart';
import 'physical_joystick_settings_screen.dart';
import 'voice_control_screen.dart';
import 'account_profile_screen.dart';
import '../utils/app_text.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final languageProvider = Provider.of<LanguageProvider>(context);
    String t({required String zh, required String en}) {
      final isZh = Localizations.localeOf(context)
          .languageCode
          .toLowerCase()
          .startsWith('zh');
      return isZh ? zh : en;
    }

    return AgcPageScaffold(
      title: localizations.settings,
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              localizations.generalSettings,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          // 主题/毛玻璃切换统一放在“界面设置”中，避免多处入口导致困惑
          ListTile(
            leading: const Icon(Icons.palette),
            title: Text(localizations.interfaceSettings),
            subtitle: Text(localizations.switchAppTheme),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              showDialog(
                context: context,
                barrierDismissible: true,
                builder: (dialogContext) {
                  return Dialog(
                    backgroundColor: Colors.transparent,
                    child: SizedBox(
                      width: 300,
                      child: InterfaceSettingsScreen(
                        onBack: () => Navigator.of(dialogContext).pop(),
                      ),
                    ),
                  );
                },
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.gamepad),
            title: Text(localizations.virtualJoystick),
            subtitle: Text(localizations.virtualJoystickSettings),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) =>
                      const VirtualJoystickSettingsScreen(embedded: false),
                ),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.sports_esports),
            title: Text(t(zh: AppText.tr('物理手柄', 'Physical joystick'), en: 'Physical gamepad')),
            subtitle: Text(t(
              zh: AppText.ui('USB/蓝牙手柄、飞行摇杆等多设备映射'),
              en: 'USB/BT gamepads & flight sticks',
            )),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => PhysicalJoystickSettingsScreen(
                    onBack: () => Navigator.of(context).pop(),
                  ),
                ),
              );
            },
          ),
          const Divider(),
          Consumer<AuthProvider>(
            builder: (context, auth, _) {
              if (auth.isLoggedIn) {
                final nickname = auth.userInfo?['nickname'] ??
                    auth.userInfo?['username'] ??
                    t(zh: AppText.ui('已登录'), en: 'Signed in');
                final points = auth.points;
                return ListTile(
                  leading: const Icon(Icons.person),
                  title: Text(nickname.toString()),
                  subtitle: Text(
                    t(
                      zh: '${AppText.ui('积分：')}${points}${AppText.ui(' · 点击退出登录')}',
                      en: 'Points: $points · Tap to sign out',
                    ),
                  ),
                  trailing: const Icon(Icons.logout),
                  onTap: () async {
                    await auth.logout();
                    if (!context.mounted) return;
                    context.read<AuthProvider>().markSkippedLogin();
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                );
              }
              return ListTile(
                leading: const Icon(Icons.login),
                title: Text(t(zh: AppText.tr('登录 / 账号', 'Sign in / Account'), en: 'Login / Account')),
                subtitle: Text(t(
                    zh: AppText.ui('登录后可使用云端配置、积分及相关功能'),
                    en:
                        'After login you can use cloud configurations, points, and related features')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const AccountProfileScreen(),
                    ),
                  );
                },
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.mic),
            title: Text(localizations.voiceControl),
            subtitle: Text(localizations.voiceControlShortSubtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (ctx) => Scaffold(
                    appBar: AppBar(
                      title: Text(AppLocalizations.of(ctx)!.voiceControl),
                    ),
                    body: const SafeArea(
                      child: VoiceControlScreen(),
                    ),
                  ),
                ),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(localizations.languageSettings),
            subtitle:
                Text(languageProvider.getLanguageName(languageProvider.locale)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  // 必须显式关掉 embedded：默认是 true（300px 浮层），
                  // 当作整页路由打开时会变成一条窄浮层，周围露出上一页。
                  builder: (context) =>
                      const LanguageSettingsScreen(embedded: false),
                ),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.notifications),
            title: Text(localizations.notificationSettings),
            subtitle: Text(localizations.manageNotificationPermissions),
            trailing: const Icon(Icons.chevron_right),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              localizations.storageSettings,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.storage),
            title: Text(localizations.mapCacheManagement),
            subtitle: Text(localizations.viewAndClearMapCache),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const MapCacheManagementScreen(),
                ),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.download),
            title: Text(localizations.downloadSettings),
            subtitle: Text(localizations.manageDownloadOptions),
            trailing: const Icon(Icons.chevron_right),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              localizations.about,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.info),
            title: Text(localizations.versionInfo),
            subtitle: const Text('1.0.1'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.description),
            title: Text(localizations.userAgreement),
            trailing: const Icon(Icons.chevron_right),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.privacy_tip),
            title: Text(localizations.privacyPolicy),
            trailing: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}
