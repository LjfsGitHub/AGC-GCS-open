import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_pid_tuning_models.dart';
import '../../../providers/inav/pid_tuning_provider.dart';
import '../../../utils/app_text.dart';
import 'inav_confirm_dialog.dart';
import 'inav_pid_bank_table.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

class InavPidOtherSubtab extends StatelessWidget {
  final InavPidTuningProvider p;
  final bool readOnly;
  const InavPidOtherSubtab({super.key, required this.p, required this.readOnly});

  /// 官方 `pid_tuning.html:285-441` 的结构：一个 `gui_box grey` 装
  /// Name/P/I/D/FF 五列表头 + Altitude / Mag / GPS 三组，另一个
  /// `gui_box grey topspacer` 单独装 Level 块（四列，列名不同）。
  ///
  /// Roll/Pitch/Yaw（bank 0~2）在 `pid_tuning.html:312-336` 上是 `is-hidden`，
  /// 由 PIDmain 子页负责，`pid_tuning.js:145` 保存时也直接跳过 —— 本子页不渲染。
  @override
  Widget build(BuildContext context) {
    final pid = p.pid;
    final l10n = AppLocalizations.of(context)!;
    if (pid == null) {
      return Text(l10n.inavPidNoData,
          style: const TextStyle(color: InavWebColors.textSecondary));
    }

    InavPidRow rowAt(int idx) => pid.banks.length > idx
        ? pid.banks[idx]
        : const InavPidRow(p: 0, i: 0, d: 0, ff: 0);

    final t = AppText.tr;

    Widget field(int bank, String keyName, int value, ValueChanged<int> set) {
      return TextFormField(
        key: ValueKey('pidOther-$bank-$keyName-${p.loadEpoch}'),
        initialValue: value.toString(),
        enabled: !readOnly,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: AgcType.bodySmall),
        decoration: InavWebInputDecorations.outlined(labelText: ''),
        keyboardType:
            const TextInputType.numberWithOptions(decimal: false, signed: false),
        onChanged: (s) {
          final n = int.tryParse(s.trim());
          if (n != null) set(n.clamp(0, 255));
        },
      );
    }

    Widget compactField(
        String label, int bank, String keyName, int value, ValueChanged<int> set) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: AgcType.micro, color: InavWebColors.textSecondary)),
          const SizedBox(height: 2),
          field(bank, keyName, value, set),
        ],
      );
    }

    /// 宽屏：一行 = 名称 + P/I/D/FF 四个数字框（官方五列表格）。
    Widget wideRow(_PidRowSpec r) {
      final v = rowAt(r.bankIndex);
      Widget cell(bool has, int value, String k, ValueChanged<int> set) {
        return Expanded(
          flex: 4,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            // 官方该列无输入框时留空单元格（`<td></td>`），不做占位提示。
            child: has
                ? field(r.bankIndex, k, value, set)
                : const SizedBox(height: 34),
          ),
        );
      }

      return Row(
        children: [
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.only(left: 5),
              child: Text(r.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: AgcType.bodySmall)),
            ),
          ),
          cell(r.hasP, v.p, 'p', (n) => p.setPidValue(r.bankIndex, p: n)),
          cell(r.hasI, v.i, 'i', (n) => p.setPidValue(r.bankIndex, i: n)),
          cell(r.hasD, v.d, 'd', (n) => p.setPidValue(r.bankIndex, d: n)),
          cell(r.hasFf, v.ff, 'ff', (n) => p.setPidValue(r.bankIndex, ff: n)),
        ],
      );
    }

    /// 窄屏（手机 390）：名称独占一行，数字框按实际存在的列平分。
    Widget compactRow(_PidRowSpec r) {
      final v = rowAt(r.bankIndex);
      final cells = <Widget>[
        if (r.hasP)
          compactField('P', r.bankIndex, 'p', v.p,
              (n) => p.setPidValue(r.bankIndex, p: n)),
        if (r.hasI)
          compactField('I', r.bankIndex, 'i', v.i,
              (n) => p.setPidValue(r.bankIndex, i: n)),
        if (r.hasD)
          compactField('D', r.bankIndex, 'd', v.d,
              (n) => p.setPidValue(r.bankIndex, d: n)),
        if (r.hasFf)
          compactField('FF', r.bankIndex, 'ff', v.ff,
              (n) => p.setPidValue(r.bankIndex, ff: n)),
      ];
      return Padding(
        padding: const EdgeInsets.fromLTRB(5, 5, 5, 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(r.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: AgcType.bodySmall, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final c in cells)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: c,
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    List<Widget> group(String title, List<_PidRowSpec> rows, bool compact) {
      return [
        InavPidGroupBar(title: title),
        for (final r in rows) compact ? compactRow(r) : wideRow(r),
      ];
    }

    final groups = <List<Widget> Function(bool)>[
      (compact) => group(
            t('气压计与声呐 / 高度', 'Barometer & Sonar/Altitude'),
            [
              _PidRowSpec(
                  bankIndex: 3,
                  name: t('Z 位置', 'Position Z'),
                  hasP: true,
                  hasI: true,
                  hasD: true,
                  hasFf: false),
              _PidRowSpec(
                  bankIndex: 9,
                  name: t('Z 速度', 'Velocity Z'),
                  hasP: true,
                  hasI: true,
                  hasD: true,
                  hasFf: false),
            ],
            compact,
          ),
      (compact) => group(
            t('磁力计 / 航向', 'Magnometer/Heading'),
            [
              _PidRowSpec(
                  bankIndex: 8,
                  name: t('航向保持', 'Heading Hold'),
                  hasP: true,
                  hasI: false,
                  hasD: false,
                  hasFf: false),
              _PidRowSpec(
                  bankIndex: 10,
                  name: t('导航航向', 'Nav Heading'),
                  hasP: true,
                  hasI: true,
                  hasD: true,
                  hasFf: false),
            ],
            compact,
          ),
      (compact) => group(
            t('GPS 导航', 'GPS Navigation'),
            [
              _PidRowSpec(
                  bankIndex: 4,
                  name: t('XY 位置', 'Position XY'),
                  hasP: true,
                  hasI: false,
                  hasD: false,
                  hasFf: false),
              _PidRowSpec(
                  bankIndex: 5,
                  name: t('XY 速度', 'Velocity XY'),
                  hasP: true,
                  hasI: true,
                  hasD: true,
                  hasFf: true),
              _PidRowSpec(
                  bankIndex: 6,
                  name: t('地面', 'Surface'),
                  hasP: true,
                  hasI: true,
                  hasD: true,
                  hasFf: false),
            ],
            compact,
          ),
    ];

    /// 官方 `pid_tuning.html:429-432` 的 Level 块表头：左格是
    /// 「Angle/Horizon + helpicon」，其后三列列名与上方 P/I/D/FF 完全不同
    /// （Strength / LPF cutoff (Hz) / Transition (Horizon)）。
    Widget levelBox(bool compact) {
      final v = rowAt(7);
      final levelTitle = t('角度 / 地平线', 'Angle/Horizon');
      final help = t(
        '这些数值改变 ANGLE 与 HORIZON 飞行模式的行为。不同 PID 控制器对 Level 值的处理方式不同，请查阅文档。',
        'The values below change the behaviour of the ANGLE and HORIZON flight modes. '
            'Different PID controllers handle the LEVEL values differently. '
            'Please check the documentation.',
      );
      final colLabels = [
        t('强度', 'Strength'),
        t('LPF 截止 (Hz)', 'LPF cutoff (Hz)'),
        t('过渡 (地平线)', 'Transition (Horizon)'),
      ];

      final helpIcon = Tooltip(
        message: help,
        child: const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Icon(Icons.help_outline,
              size: 13, color: InavWebColors.textSecondary),
        ),
      );

      final header = compact
          ? InavPidGroupBar(title: levelTitle, trailing: helpIcon)
          : InavPidTitleBar(
              labels: [levelTitle, ...colLabels],
              columnFlex: const [5, 4, 4, 4],
              firstCellTrailing: helpIcon,
            );

      final body = compact
          ? Padding(
              padding: const EdgeInsets.fromLTRB(5, 5, 5, 5),
              child: Row(
                children: [
                  for (var i = 0; i < colLabels.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: compactField(
                          colLabels[i],
                          7,
                          const ['p', 'i', 'd'][i],
                          [v.p, v.i, v.d][i],
                          (n) => p.setPidValue(7,
                              p: i == 0 ? n : null,
                              i: i == 1 ? n : null,
                              d: i == 2 ? n : null),
                        ),
                      ),
                    ),
                ],
              ),
            )
          : Row(
              children: [
                const Expanded(flex: 5, child: SizedBox(height: 34)),
                for (var i = 0; i < 3; i++)
                  Expanded(
                    flex: 4,
                    child: Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                      child: field(
                        7,
                        const ['p', 'i', 'd'][i],
                        [v.p, v.i, v.d][i],
                        (n) => p.setPidValue(7,
                            p: i == 0 ? n : null,
                            i: i == 1 ? n : null,
                            d: i == 2 ? n : null),
                      ),
                    ),
                  ),
              ],
            );

      return InavPidTableBox(header: header, children: [body]);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // 560 以下五列并排会把「Position XY」这类名称压成省略号，改卡片式。
        final compact = constraints.maxWidth < 560;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Spacer(),
                InavWebOutlinedButton(
                  label: l10n.inavPidSelectDefaults,
                  icon: Icons.tune,
                  onPressed: (readOnly || p.isSaving)
                      ? null
                      : () async {
                          final ok = await inavConfirm(
                            context,
                            title: l10n.inavPidSelectDefaults,
                            message: AppText.tr(
                              '这将允许为所有设置选择新的默认值。现有的 PID 参数和其他设置可能会丢失！要继续吗？',
                              'This will allow selecting new defaults for all settings. '
                                  'Existing PID parameters and other settings may be lost! '
                                  'Continue?',
                            ),
                            danger: true,
                          );
                          if (ok) await p.selectNewDefaults();
                        },
                ),
                const SizedBox(width: 8),
                InavWebOutlinedButton(
                  label: l10n.inavPidResetController,
                  icon: Icons.restart_alt,
                  onPressed: (readOnly || p.isSaving)
                      ? null
                      : () async {
                          final ok = await inavConfirm(
                            context,
                            title: l10n.inavPidResetController,
                            message: AppText.tr(
                              '这将重置所有 PID 设置为固件默认值并保存。要继续吗？',
                              'This will reset all PID settings to firmware defaults '
                                  'and save. Continue?',
                            ),
                            danger: true,
                          );
                          if (ok) await p.resetPids();
                        },
                ),
              ],
            ),
            const SizedBox(height: 6),
            InavPidTableBox(
              header: InavPidTitleBar(
                labels: compact
                    ? [
                        t('名称', 'Name'),
                        t('PID 增益', 'PID gains'),
                      ]
                    : [
                        t('名称', 'Name'),
                        t('比例 (P)', 'Proportional'),
                        t('积分 (I)', 'Integral'),
                        t('微分 (D)', 'Derivative'),
                        t('前馈 (FF)', 'FeedForward'),
                      ],
                columnFlex: compact ? const [5, 12] : const [5, 4, 4, 4, 4],
              ),
              children: [
                for (final g in groups) ...g(compact),
              ],
            ),
            // 官方 `.topspacer { margin-top: 15px }`：Level 块与上方表格分开。
            const SizedBox(height: inavPidBoxSpacer),
            levelBox(compact),
          ],
        );
      },
    );
  }
}

class _PidRowSpec {
  final int bankIndex;
  final String name;
  final bool hasP;
  final bool hasI;
  final bool hasD;
  final bool hasFf;
  const _PidRowSpec(
      {required this.bankIndex,
      required this.name,
      required this.hasP,
      required this.hasI,
      required this.hasD,
      required this.hasFf});
}
