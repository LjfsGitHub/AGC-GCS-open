import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import 'frosted_glass.dart';
import 'cached_network_image.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 设置面板
class SettingsPanel extends StatelessWidget {
  final VoidCallback? onBack;
  final VoidCallback? onConnectionSettings;
  final VoidCallback? onMapSettings;
  final VoidCallback? onTelemetrySettings;
  final VoidCallback? onInterfaceSettings;
  final VoidCallback? onVirtualJoystickSettings;
  final VoidCallback? onPhysicalJoystickSettings;

  /// Android ELRS/CRSF 高频头；为 null 时不显示入口。
  final VoidCallback? onElrsTransmitterSettings;
  final VoidCallback? onVoiceSettings;
  final VoidCallback? onVoiceControl;
  final VoidCallback? onLanguageSettings;
  final VoidCallback? onAbout;
  final VoidCallback? onLogFile;
  final VoidCallback? onAISettings;

  /// Windows（[main_windows]）下由 [RtkPlatformBinding] 提供；移动端为 null 不显示。
  final VoidCallback? onRtkNtripInject;
  final VoidCallback? onLoginOrAccount;
  final String? connectionStatus;
  final String? mapSource;
  final String? logFilePath;
  final String? title; // 标题，默认为"设置"

  const SettingsPanel({
    super.key,
    this.onBack,
    this.onConnectionSettings,
    this.onMapSettings,
    this.onTelemetrySettings,
    this.onInterfaceSettings,
    this.onVirtualJoystickSettings,
    this.onPhysicalJoystickSettings,
    this.onElrsTransmitterSettings,
    this.onVoiceSettings,
    this.onVoiceControl,
    this.onLanguageSettings,
    this.onAbout,
    this.onLogFile,
    this.onAISettings,
    this.onRtkNtripInject,
    this.onLoginOrAccount,
    this.connectionStatus,
    this.mapSource,
    this.logFilePath,
    this.title,
  });

  String _ts(BuildContext context, {required String zh, required String en}) {
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
    return isZh ? zh : en;
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final localizations = AppLocalizations.of(context);
    if (localizations == null) {
      // 如果本地化未初始化，返回一个简单的错误提示
      return Center(
        child: Text(
          AppText.ui('本地化未初始化'),
          style: TextStyle(color: glass.textPrimary),
        ),
      );
    }

    return FrostedGlassPanel(
      radius: AgcRadius.md,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题栏
            Row(
              children: [
                if (onBack != null)
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: glass.iconColor),
                    onPressed: onBack,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                if (onBack != null) const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title ?? localizations.settings, // 使用传入的标题，默认为"设置"
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 个性化
            Text(
              localizations.personalization,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),

            Consumer<AuthProvider>(
              builder: (context, auth, _) {
                if (auth.isLoggedIn) {
                  final nickname = auth.userInfo?['nickname'] ??
                      auth.userInfo?['username'] ??
                      AppText.ui('已登录');
                  Widget? leading;
                  if (auth.avatarUrl != null && auth.avatarUrl!.isNotEmpty) {
                    leading = AppCachedNetworkAvatar(
                      avatarUrl: auth.avatarUrl,
                      baseUrl: AppConfig.baseUrl,
                      radius: 20,
                    );
                  }
                  return _buildMenuItem(
                    context: context,
                    icon: Icons.person,
                    leading: leading,
                    title: nickname.toString(),
                    subtitle: _ts(context,
                        zh: '${AppText.ui('积分: ')}${auth.points}${AppText.ui(' · 打开账号设置')}',
                        en: 'Points: ${auth.points} · Open account settings'),
                    onTap: onLoginOrAccount,
                  );
                }
                return _buildMenuItem(
                  context: context,
                  icon: Icons.login,
                  title: _ts(context, zh: AppText.ui('登录 / 账号'), en: 'Login / Account'),
                  subtitle: _ts(context,
                      zh: AppText.ui('登录后可使用云端配置、积分和相关功能'),
                      en: 'After login you can use cloud configurations, points, and related features'),
                  onTap: onLoginOrAccount,
                );
              },
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.map,
              title: localizations.mapSettings,
              subtitle: mapSource ?? localizations.vectorMap,
              onTap: onMapSettings,
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.sensors,
              title: localizations.telemetrySettings,
              subtitle: null, // 取消显示小字
              onTap: onTelemetrySettings,
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.palette,
              title: localizations.interfaceSettings,
              subtitle: null, // 取消显示小字
              onTap: onInterfaceSettings,
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.gamepad,
              title: localizations.virtualJoystick,
              subtitle: null,
              onTap: onVirtualJoystickSettings,
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.sports_esports,
              title: _ts(context, zh: AppText.ui('物理手柄'), en: 'Physical gamepad'),
              subtitle: _ts(context,
                  zh: AppText.ui('USB/蓝牙手柄、飞行摇杆等多设备映射'),
                  en: 'USB/BT gamepads & flight sticks'),
              onTap: onPhysicalJoystickSettings,
            ),
            if (onElrsTransmitterSettings != null) ...[
              const SizedBox(height: 8),
              _buildMenuItem(
                context: context,
                icon: Icons.settings_input_antenna,
                title: localizations.elrsTransmitterSettings,
                subtitle: null,
                onTap: onElrsTransmitterSettings,
              ),
            ],
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.volume_up,
              title: localizations.voiceSettings,
              subtitle: null,
              onTap: onVoiceSettings,
            ),
            const SizedBox(height: 8),
            _buildMenuItem(
              context: context,
              icon: Icons.mic,
              title: localizations.voiceControl,
              subtitle: null,
              onTap: onVoiceControl,
            ),
            const SizedBox(height: 8),
            Consumer<LanguageProvider>(
              builder: (context, languageProvider, child) {
                return _buildMenuItem(
                  context: context,
                  icon: Icons.language,
                  title: localizations.languageSettings,
                  subtitle:
                      languageProvider.getLanguageName(languageProvider.locale),
                  onTap: onLanguageSettings,
                );
              },
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.smart_toy,
              title: AppLocalizations.of(context)!.aiSettings,
              subtitle: null,
              onTap: onAISettings,
            ),
            if (onRtkNtripInject != null) ...[
              const SizedBox(height: 8),
              _buildMenuItem(
                context: context,
                icon: Icons.location_searching,
                title: localizations.rtkNtripMenu,
                subtitle: null,
                onTap: onRtkNtripInject,
              ),
            ],
            const SizedBox(height: 16),

            // 关于
            Text(
              localizations.about,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.info,
              title: localizations.about,
              subtitle: localizations.versionInfo,
              onTap: onAbout,
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.description,
              title: localizations.logFile,
              subtitle: logFilePath ?? localizations.notCreated,
              maxSubtitleLines: 2,
              onTap: onLogFile,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required BuildContext context,
    required IconData icon,
    Widget? leading,
    required String title,
    String? subtitle, // 改为可选参数
    int maxSubtitleLines = 1,
    VoidCallback? onTap,
  }) {
    final glass = FrostedGlassTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: glass.panelBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              // 图标或自定义 leading（如头像）放在浅灰色方块背景中
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: glass.iconBackground,
                  borderRadius: BorderRadius.circular(6),
                ),
                clipBehavior: Clip.antiAlias,
                child: leading ?? Icon(icon, size: 24, color: glass.iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min, // 根据内容调整高度
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: 16,
                      ),
                    ),
                    // 只有当subtitle不为null时才显示
                    if (subtitle != null)
                      Text(
                        subtitle,
                        maxLines: maxSubtitleLines,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: glass.textSecondary,
                          fontSize: maxSubtitleLines > 1 ? 11 : 12,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: glass.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
