import 'package:flutter/material.dart';

import '../theme/agc_tokens.dart';
import '../utils/app_text.dart';
import '../widgets/agc/agc_page_scaffold.dart';

/// 用户协议（EULA / Terms of Service）。
///
/// App Store Guideline 1.2 要求「注册或登录前向用户展示 EULA 或使用条款」，
/// 并且条款中必须包含对用户生成内容的零容忍政策、举报与屏蔽机制的说明，
/// 以及可联系到的开发者信息。登录页的勾选项链到这里。
class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({
    super.key,
    this.showAgreeAction = false,
  });

  /// 从登录页进入时显示「同意并返回」，从设置页进入时不显示。
  final bool showAgreeAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AgcPageScaffold(
      title: AppText.tr('用户协议', 'Terms of Service'),
      accentColor: AgcPalette.system,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AgcSpacing.lg,
          AgcSpacing.lg,
          AgcSpacing.lg,
          AgcSpacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppText.tr(
                '生效日期：2026 年 1 月 1 日',
                'Effective date: January 1, 2026',
              ),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AgcSurface.textSecondary(context),
                  ),
            ),
            const SizedBox(height: AgcSpacing.lg),
            Text(
              AppText.tr(
                '欢迎使用 AGC 地面站。在使用本应用（含社区、配置分享等'
                '用户生成内容功能）前，请仔细阅读并同意以下条款。'
                '你勾选同意或实际使用本应用，即表示接受本协议。',
                'Welcome to AGC Ground Station. Before using this app '
                '(including community, configuration sharing and other '
                'user-generated content features), please read and agree to '
                'the following terms. By checking the box or using the app, '
                'you accept these terms.',
              ),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.65,
                    color: scheme.onSurface,
                  ),
            ),
            const SizedBox(height: AgcSpacing.lg),
            for (final section in _sections()) ...[
              Text(
                section.$1,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: AgcType.semibold,
                    ),
              ),
              const SizedBox(height: AgcSpacing.xs),
              Text(
                section.$2,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      height: 1.65,
                      color: scheme.onSurface,
                    ),
              ),
              const SizedBox(height: AgcSpacing.lg),
            ],
            Text(
              AppText.tr(
                '如对本协议有任何疑问，请联系 contact@example.com。',
                'If you have any questions about these terms, please contact '
                'contact@example.com.',
              ),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AgcSurface.textSecondary(context),
                    height: 1.6,
                  ),
            ),
          ],
        ),
      ),
      bottomBar: showAgreeAction
          ? Padding(
              padding: const EdgeInsets.all(AgcSpacing.lg),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(AppText.tr('我已阅读并同意', 'I have read and agree')),
                ),
              ),
            )
          : null,
    );
  }

  /// (标题, 正文) 列表。中英双语，繁体由 AppText 统一转换。
  List<(String, String)> _sections() => [
        (
          AppText.tr('一、服务说明', '1. About the service'),
          AppText.tr(
            'AGC 地面站为无人机用户提供飞行控制、参数调试、固件升级等工具，'
            '并提供社区论坛用于交流经验、分享配置。社区内容由用户自行发布，'
            '不代表我们的观点。',
            'AGC Ground Station provides flight control, parameter tuning and '
            'firmware upgrade tools for drone users, together with a community '
            'forum for sharing experience and configurations. Community content '
            'is posted by users and does not represent our views.',
          ),
        ),
        (
          AppText.tr('二、用户内容与行为规范', '2. User content and conduct'),
          AppText.tr(
            '你在社区发布的文字、图片、配置文件等内容由你负责。严禁发布以下内容：'
            '违反法律法规的信息；色情、暴力、血腥内容；侮辱、诽谤、仇恨、'
            '骚扰性言论；侵犯他人知识产权或隐私的内容；诈骗、虚假宣传、'
            '垃圾广告；危险飞行操作教程或其他可能危害他人安全的内容。',
            'You are responsible for the text, images and configuration files '
            'you post. The following is strictly prohibited: illegal content; '
            'pornographic, violent or gory material; insults, defamation, hate '
            'speech or harassment; content infringing intellectual property or '
            'privacy; fraud, false advertising or spam; instructions for '
            'dangerous flight operations or any content that may endanger '
            'others.',
          ),
        ),
        (
          AppText.tr('三、零容忍与内容审核', '3. Zero tolerance and moderation'),
          AppText.tr(
            '我们对违规用户生成内容实行零容忍政策。我们有权在不事先通知的情况下'
            '删除违规内容，并对发布者采取警告、限制功能或永久封禁账号等措施。'
            '用户也可以通过举报机制协助我们维护社区秩序。',
            'We have a zero-tolerance policy for objectionable user-generated '
            'content. We may remove violating content without prior notice and '
            'take action against the poster, including warnings, feature '
            'restrictions or permanent account bans. Users can also help us '
            'keep the community safe through the reporting mechanism.',
          ),
        ),
        (
          AppText.tr('四、举报与屏蔽', '4. Reporting and blocking'),
          AppText.tr(
            '每条帖子和评论都提供「举报」与「屏蔽该用户」入口（内容右上角的'
            '「更多操作」菜单）。举报会即时通知开发者，我们承诺在 24 小时内'
            '核实并处理；屏蔽会立即把该用户的内容从你的信息流中移除，'
            '并可随时在「账号设置 → 屏蔽用户」中解除。',
            'Every post and comment offers "Report" and "Block user" actions '
            'in the "More" menu at the top-right of the content. Reports '
            'notify the developer immediately and we aim to review them within '
            '24 hours. Blocking immediately removes that user\'s content from '
            'your feed and can be undone at any time in '
            'Account Settings → Blocked Users.',
          ),
        ),
        (
          AppText.tr('五、内容所有权', '5. Ownership of content'),
          AppText.tr(
            '你对自己发布的内容保留所有权。发布即表示你授予我们一项非独占、'
            '免费、可在全球范围内展示、存储和分发的许可，用于在应用内呈现'
            '和推广该内容。删除内容后，该许可即终止（已缓存或备份的除外）。',
            'You retain ownership of the content you post. By posting, you '
            'grant us a non-exclusive, royalty-free, worldwide license to '
            'display, store and distribute that content within the app. This '
            'license ends when you delete the content, except for cached or '
            'backed-up copies.',
          ),
        ),
        (
          AppText.tr('六、飞行安全与责任', '6. Flight safety and responsibility'),
          AppText.tr(
            '1. 本 App 是飞行辅助工具，不能替代飞手的判断与操作，飞行的全部安全'
            '责任由飞手承担。\n'
            '2. 参数写入、固件升级与舵机投放存在风险，可能导致'
            '飞行器失控或坠毁。请在空旷安全环境下谨慎操作，并在写入参数前做好备份。\n'
            '3. 请遵守所在国家或地区的无人机法规，包括实名登记、空域报备与限高'
            '要求。本 App 不提供法定禁飞区数据，飞行前请自行核实所在空域。\n'
            '4. 请勿在人群上方、机场净空区、禁飞区或视距外飞行。',
            '1. This app is a flight assistance tool. It does not replace the '
            "pilot's judgement and control; the pilot bears full "
            'responsibility for flight safety.\n'
            '2. Parameter writing, firmware updates and payload release carry risk '
            'and may cause loss of '
            'control or a crash. Operate cautiously in an open, safe area and '
            'back up parameters before writing.\n'
            '3. Follow the drone regulations of your country or region, '
            'including registration, airspace notification and altitude '
            'limits. This app does not provide legal no-fly-zone data; verify '
            'the airspace yourself before flight.\n'
            '4. Do not fly over people, in airport protection zones, in '
            'no-fly zones, or beyond visual line of sight.',
          ),
        ),
        (
          AppText.tr('七、社区内容免责', '7. Community content disclaimer'),
          AppText.tr(
            '社区中的飞行参数、调试建议等内容由用户分享，仅供参考。'
            '因采纳社区内容导致的任何损失，我们不承担责任。'
            '导入他人配置前请核对机型，罗盘、IMU、遥控行程等个体校准数据'
            '必须在本机重新校准。',
            'Flight parameters and tuning advice shared in the community are '
            'provided by users for reference only. We are not liable for any '
            'loss resulting from reliance on community content. Check the '
            'airframe type before importing someone else\'s configuration, and '
            'always recalibrate compass, IMU and RC travel on your own '
            'aircraft.',
          ),
        ),
        (
          AppText.tr('八、协议变更', '8. Changes to these terms'),
          AppText.tr(
            '我们可能不时更新本协议。更新后会在应用内公布，继续使用即视为接受'
            '更新后的条款。若你不同意，请停止使用相关功能。',
            'We may update these terms from time to time. Updates will be '
            'published in the app, and continued use constitutes acceptance. '
            'If you disagree, please stop using the relevant features.',
          ),
        ),
      ];
}
