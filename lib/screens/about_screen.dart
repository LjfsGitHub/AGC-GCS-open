import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'privacy_policy_screen.dart';
import 'terms_of_service_screen.dart';
import '../config/app_version.dart';
import '../services/crash_log_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../utils/app_text.dart';

/// 关于界面（AGC 扁平实色，嵌入式 300px 面板）。
class AboutScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const AboutScreen({super.key, this.onBack});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  PackageInfo? _packageInfo;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _packageInfo = info);
    });
  }

  String get _displayVersion => AppVersion.version;

  String get _displayBuild => AppVersion.buildNumber;

  String _normalizeVersion(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.isEmpty) return '';
    return normalized.replaceFirst(RegExp(r'^v'), '').split('+').first.trim();
  }

  String _normalizeBuildNumber(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) return '';
    final digits = RegExp(r'\d+').firstMatch(normalized)?.group(0);
    return (digits ?? normalized).trim();
  }

  bool get _showVersionMismatch {
    if (_packageInfo == null) return false;
    final pkgVersion = _normalizeVersion(_packageInfo!.version);
    final cfgVersion = _normalizeVersion(AppVersion.version);
    final pkgBuild = _normalizeBuildNumber(_packageInfo!.buildNumber);
    final cfgBuild = _normalizeBuildNumber(AppVersion.buildNumber);
    if (pkgVersion.isNotEmpty &&
        cfgVersion.isNotEmpty &&
        pkgVersion != cfgVersion) {
      return true;
    }
    if (pkgBuild.isNotEmpty && cfgBuild.isNotEmpty && pkgBuild != cfgBuild) {
      return true;
    }
    return false;
  }

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  Future<void> _openUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  Future<void> _exportCrashLog() async {
    final log = await CrashLogService.instance.readCrashLog();
    final dir = await CrashLogService.instance.logDirectoryPath();
    if (!mounted) return;
    if (log == null || log.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_t(zh: '暂无崩溃日志', en: 'No crash log yet')),
        ),
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: log));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _t(
            zh: '${AppText.ui('崩溃日志已复制到剪贴板')}${dir != null ? '（目录: $dir）' : ''}',
            en: 'Crash log copied to clipboard${dir != null ? ' (dir: $dir)' : ''}',
          ),
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return AgcPageScaffold(
      title: l10n.about,
      embedded: false,  // 整页：true 会渲染成 300px 的实色浮层（浅色即一块纯白）
      onBack: widget.onBack,
      accentColor: AgcPalette.secondary,
      body: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AgcSpacing.md,
          vertical: AgcSpacing.md,
        ),
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AgcRadius.md),
              child: Image.asset(
                'assets/images/logo.webp',
                width: 80,
                height: 80,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: AgcPalette.connection,
                    borderRadius: BorderRadius.circular(AgcRadius.md),
                  ),
                  child: Center(
                    child: Text('AGC',
                        style: TextStyle(
                            color: scheme.onPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AgcSpacing.sm),
          Center(
            child: Text(
              l10n.feidanGroundStation,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(color: scheme.onSurface),
            ),
          ),
          const SizedBox(height: AgcSpacing.md),
          AgcSettingsSection(
            title: l10n.versionInfo,
            accentColor: AgcPalette.secondary,
            children: [
              AgcSettingsTile(
                icon: Icons.info_outline,
                accentColor: AgcPalette.secondary,
                title: l10n.version,
                subtitle: _displayVersion,
              ),
              AgcSettingsTile(
                icon: Icons.layers,
                accentColor: AgcPalette.secondary,
                title: l10n.buildNumber,
                subtitle: _displayBuild,
              ),
              AgcSettingsTile(
                icon: Icons.copyright,
                accentColor: AgcPalette.secondary,
                title: l10n.copyright,
                subtitle: l10n.feidanTechnologyCompany,
              ),
            ],
          ),
          if (kDebugMode && _showVersionMismatch)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, AgcSpacing.sm),
              child: Text(
                _t(
                  zh: AppText.ui('提示：安装包版本与配置(AppVersion)不一致，请使用官方完整安装包或重新编译安装。'),
                  en: 'Note: Installed package version does not match AppVersion config. Please use official full package or rebuild and reinstall.',
                ),
                style: const TextStyle(
                    color: AgcStatus.warning, fontSize: 11, height: 1.3),
              ),
            ),
          AgcSettingsSection(
            title: _t(zh: '诊断', en: 'Diagnostics'),
            accentColor: AgcStatus.warning,
            children: [
              AgcSettingsTile(
                icon: Icons.bug_report_outlined,
                accentColor: AgcStatus.warning,
                title: _t(zh: '导出崩溃日志', en: 'Export crash log'),
                subtitle: _t(
                  zh: AppText.ui('复制到剪贴板，便于反馈闪退问题'),
                  en: 'Copy to clipboard for crash reports',
                ),
                trailing: const Icon(Icons.content_copy, size: 18),
                onTap: _exportCrashLog,
              ),
            ],
          ),
          AgcSettingsSection(
            title: l10n.contactUs,
            children: [
              AgcSettingsTile(
                icon: Icons.email,
                title: l10n.contactUs,
                subtitle: 'contact@example.com',
              ),
              AgcSettingsTile(
                icon: Icons.language,
                title: l10n.officialWebsite,
                subtitle: l10n.feidanTechnology,
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () async {
                  try {
                    final uri = Uri.parse('https://www.example.com/en/');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri,
                          mode: LaunchMode.externalApplication);
                    }
                  } catch (_) {}
                },
              ),
              AgcSettingsTile(
                icon: Icons.description_outlined,
                title: _t(zh: '用户协议', en: 'Terms of Service'),
                subtitle: l10n.view,
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const TermsOfServiceScreen(),
                    ),
                  );
                },
              ),
              AgcSettingsTile(
                icon: Icons.privacy_tip,
                title: l10n.privacyPolicy,
                subtitle: l10n.view,
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const PrivacyPolicyScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          AgcSettingsSection(
            title: _t(zh: '备案信息', en: 'Filings'),
            children: [
              AgcSettingsTile(
                icon: Icons.verified_outlined,
                title: _t(zh: 'ICP 备案', en: 'ICP filing'),
                subtitle: '苏ICP备2024117387号-4A',
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => _openUrl('https://beian.miit.gov.cn'),
              ),
              AgcSettingsTile(
                icon: Icons.shield_outlined,
                title: _t(zh: 'APP 公安备案', en: 'App public-security filing'),
                subtitle: _t(
                  zh: '已在工业园区网安大队完成备案',
                  en: 'Registered with the Industrial Park Cybersecurity Brigade',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
