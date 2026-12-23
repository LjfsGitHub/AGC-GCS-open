import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../utils/app_text.dart';
import '../widgets/inav_web_metrics.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// INAV 欢迎页（对应官方 `tabs/landing.html` + `landing.js`）。
///
/// 官方结构（`landing.html`，31 行，无 `gui_box_titlebar`，纯静态）：
/// 1. `content_top` 居中 Logo + `defaultWelcomeIntro`
/// 2. `community` 三个外链（Discord / Facebook；Telegram 在官方被注释掉，此处同样不放）
/// 3. `content_mid` 两栏：左「Firmware & drivers」+「INAV Friends」，
///    右「Contributing」
///
/// 本页无 MSP、无状态、无持久化 —— 官方 `landing.js` 26 行里也只有
/// `GUI.active_tab` 赋值与渲染，没有任何读写。因此这里做成纯展示页。
class InavLandingPage extends StatelessWidget {
  const InavLandingPage({super.key});

  static const _discordUrl = 'https://discord.gg/peg2hhbYwN';
  static const _facebookUrl = 'https://www.facebook.com/groups/INAVOfficial';
  static const _githubUrl = 'https://github.com/iNavFlight';

  @override
  Widget build(BuildContext context) {
    return InavWebPage(
      title: AppText.ui('欢迎'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _logoBlock(context),
          const SizedBox(height: InavWebMetrics.sectionGap),
          _communityRow(context),
          const SizedBox(height: InavWebMetrics.sectionGap),
          // 官方 content_mid 是两栏 float：窄屏堆叠，宽屏并排。
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 720;
              final left = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _head(AppText.tr('固件与驱动', 'Firmware & drivers')),
                  _body(
                    AppText.tr(
                      '固件源码与最新二进制固件都可以从 iNavFlight 的 GitHub 组织下载。'
                      '烧写前请先确认目标板型号与固件版本匹配。',
                      'Firmware source code and the latest binary releases are '
                          'available from the iNavFlight GitHub organisation. '
                          'Always confirm the target board matches the firmware '
                          'before flashing.',
                    ),
                  ),
                  const SizedBox(height: 14),
                  _head(AppText.tr('INAV 社区', 'INAV Friends')),
                  _body(
                    AppText.tr(
                      'INAV 由大量用户、开发者与厂商共同支持。遇到问题时，'
                      'Discord 与论坛通常是获得答复最快的地方。',
                      'INAV is supported by a large community of users, '
                          'developers and companies. Discord and the forums are '
                          'usually the fastest way to get an answer.',
                    ),
                  ),
                ],
              );
              final right = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _head(AppText.tr('参与贡献', 'Contributing')),
                  _body(
                    AppText.tr(
                      '想让 INAV 更好，可以从这些地方入手：',
                      'If you would like to help make INAV even better, you can '
                          'help in many ways, including:',
                    ),
                  ),
                  const SizedBox(height: 6),
                  _bullet(AppText.tr('在论坛与聊天频道回答其他用户的问题',
                      'Answering other users questions on the forums and chat')),
                  _bullet(AppText.tr('提交问题报告与改进建议',
                      'Reporting issues and suggesting improvements')),
                  _bullet(AppText.tr('改进文档与本地化翻译',
                      'Improving documentation and translations')),
                  _bullet(AppText.tr('提交代码补丁',
                      'Submitting code patches')),
                ],
              );

              if (!wide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    left,
                    const SizedBox(height: 16),
                    right,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: left),
                  const SizedBox(width: 20),
                  Expanded(child: right),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// 官方 `content_top`：Logo 居中 + 一句介绍。
  Widget _logoBlock(BuildContext context) {
    return InavWebSection(
      title: AppText.tr('INAV 地面站', 'INAV Configurator'),
      child: Column(
        children: [
          Container(
            width: 96,
            height: 96,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: InavWebColors.panelHeaderBg,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(color: InavWebColors.panelBorder),
            ),
            child: const Icon(Icons.flight_takeoff,
                size: 48, color: InavWebColors.accent),
          ),
          const SizedBox(height: 14),
          Text(
            'INAV',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              letterSpacing: 4,
              color: InavWebColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppText.tr(
              '用于更新、配置与调参飞控的配套工具。',
              'A utility designed to simplify updating, configuring and tuning '
                  'of your flight controller.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 官方 `community` 区块：两个外链（Telegram 在官方被注释，故不放）。
  Widget _communityRow(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _linkButton(context, Icons.forum_outlined,
            AppText.tr('Discord 服务器', 'Discord Server'), _discordUrl),
        _linkButton(context, Icons.groups_outlined,
            AppText.tr('Facebook 群组', 'Facebook Group'), _facebookUrl),
        _linkButton(context, Icons.code,
            AppText.tr('GitHub 仓库', 'GitHub'), _githubUrl),
      ],
    );
  }

  Widget _linkButton(
      BuildContext context, IconData icon, String label, String url) {
    return OutlinedButton.icon(
      onPressed: () => _open(context, url),
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: AgcType.bodySmall)),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        side: const BorderSide(color: InavWebColors.panelBorder),
        foregroundColor: InavWebColors.accent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      ),
    );
  }

  Widget _head(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: InavWebColors.textPrimary),
        ),
      );

  Widget _body(String text) => Text(
        text,
        style: const TextStyle(
            fontSize: AgcType.bodySmall, height: 1.6, color: InavWebColors.textSecondary),
      );

  Widget _bullet(String text) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 5, right: 6),
              child: Icon(Icons.circle,
                  size: 4, color: InavWebColors.textSecondary),
            ),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                    fontSize: AgcType.bodySmall,
                    height: 1.5,
                    color: InavWebColors.textSecondary),
              ),
            ),
          ],
        ),
      );

  Future<void> _open(BuildContext context, String url) async {
    try {
      final ok = await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        _toast(context, AppText.tr('无法打开链接：$url', 'Cannot open $url'));
      }
    } catch (_) {
      if (context.mounted) {
        _toast(context, AppText.tr('无法打开链接：$url', 'Cannot open $url'));
      }
    }
  }

  void _toast(BuildContext context, String msg) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }
}
