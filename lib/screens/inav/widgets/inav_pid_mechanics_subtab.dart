import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/pid_tuning_provider.dart';
import 'inav_settings_table.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 页面语言选择：与 `pid_page.dart` 的 `_pidText` 同口径（跟随 AppLocalizations）。
String _t(BuildContext context, {required String zh, required String en}) {
  final localizations = AppLocalizations.of(context);
  final localeName = localizations?.localeName.toLowerCase() ?? 'en';
  return localeName.startsWith('zh') ? zh : en;
}

/// `pid_tuning` 的 `Mechanics` 子页。
///
/// 依据（官方镜像，只读）`tabs/pid_tuning.html:781-905`：
/// 4 段 `div.tab_subtitle`（`pidTuning_ITermMechanics` / `pidTuning_dTermMechanics` /
/// `pidTuning_tpaMechanics` / `pidTuning_fwLevelTrimMechanics`），段内是
/// `table.settings-table.settings-table--filtering`（TPA 段是 `--misc`，两者
/// `th`/`td` 规则相同，见 `src/css/tabs/pid_tuning.css:14-25`），共 11 行。
///
/// 11 行里只有 4 行带 `data-presentation="range"`（会由 `js/gui.js:371` 的
/// `sliderize()` 插滑杆），其余 7 行是纯数字框 —— 所以本页不把「数字框 + 滑杆」
/// 硬套到所有行，纯数字框走 [InavSettingNumberField]。
///
/// 单位按官方 `data-unit`（`percent` / `msec` / `deg`）显示，映射见
/// `js/settings.js:259-306` 的 `unitDisplayNames`：`percent→%`、`msec→ms`、`deg→°`。
/// 默认单位组（`conversionTable.default`，`js/settings.js:517-525`）对这三个单位
/// 的 multiplier 都是 1，即显示值就是固件值，不做换算。
class InavPidMechanicsSubtab extends StatelessWidget {
  final InavPidTuningProvider p;
  final bool readOnly;

  /// EZ Tune 开启时隐藏 I-term / D-term 两段。
  /// 官方这两段带 `not-for-ez-tune`（`pid_tuning.html:779-851`），
  /// `pid_tuning.js:242-248` 统一切换；TPA 与固定翼水平调整段保持显示。
  final bool ezEnabled;

  const InavPidMechanicsSubtab({
    super.key,
    required this.p,
    required this.readOnly,
    this.ezEnabled = false,
  });

  Widget _missing(BuildContext context, String name) => Text(
        '${_t(context, zh: '不支持', en: 'not supported')} ($name)',
        style:
            const TextStyle(color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
      );

  /// 带 `data-presentation="range"` 的行：数字框 + 滑杆。
  Widget _range(BuildContext context, String name,
      {int? normalMax,
      int step = 1,
      String? unit,
      String? help,
      ValueChanged<int>? onChanged}) {
    final info = p.settingInfo(name);
    if (info == null) return _missing(context, name);
    final raw = p.settingValue(name);
    final int v =
        raw is num ? raw.toInt() : (int.tryParse('${raw ?? ''}') ?? info.min);
    return InavSettingRangeField(
      settingName: name,
      value: v,
      spec: InavRangeSpec(
          min: info.min, max: info.max, normalMax: normalMax, step: step),
      enabled: !readOnly,
      unitLabel: unit,
      helpText: help,
      onChanged: onChanged ?? (nv) => p.setSettingValueByName(name, nv),
    );
  }

  /// 没有 `data-presentation` 的行：只有数字框（`data-step="0.001"` → 3 位小数）。
  Widget _number(BuildContext context, String name,
      {int decimals = 0,
      String? unit,
      String? help,
      ValueChanged<num>? onChanged}) {
    final info = p.settingInfo(name);
    if (info == null) return _missing(context, name);
    final raw = p.settingValue(name);
    final num v = raw is num
        ? raw
        : (double.tryParse('${raw ?? ''}') ?? info.min.toDouble());
    return InavSettingNumberField(
      settingName: name,
      value: v,
      min: info.min,
      max: info.max,
      decimalPlaces: decimals,
      enabled: !readOnly,
      unitLabel: unit,
      helpText: help,
      onChanged: onChanged ?? (nv) => p.setSettingValueByName(name, nv),
    );
  }

  InavSettingTableRow _row(BuildContext context,
          {required String zh, required String en, required Widget control}) =>
      InavSettingTableRow(
        label: _t(context, zh: zh, en: en),
        control: control,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rate = p.rate;

    // `tpa_rate` / `tpa_breakpoint` 官方除了按 `data-setting` 写设置
    // （`js/settings.js:604-640` 的 `processInput`），
    // 保存时还会同步进 `FC.RC_tuning.dynamic_THR_PID/BREAKPOINT`
    // （`tabs/pid_tuning.js:164-165`）。我方对应为「设置 + RateProfile 双写」。
    void setTpaRate(int v) {
      p.setSettingValueByName('tpa_rate', v);
      if (rate != null) p.setRate(rate.copyWith(tpaRatePercent: v));
    }

    void setTpaBreakpoint(int v) {
      p.setSettingValueByName('tpa_breakpoint', v);
      if (rate != null) p.setRate(rate.copyWith(tpaBreakpoint: v));
    }

    return InavWebSection(
      title: l10n.inavPidMechanicsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // EZ Tune 开启时 I/D 两段被 EZ Tune 接管（官方 .not-for-ez-tune）。
          if (!ezEnabled) ...[
          // 段 1：I-term 机械特性（html:777-806）
          InavTabSubTitle(text: l10n.inavPidITermMechanics),
          InavSettingsTable(rows: [
            _row(context,
                zh: 'Iterm Relax 截止频率',
                en: 'I-term Relax Cutoff Frequency',
                control: _range(context, 'mc_iterm_relax_cutoff',
                    // html:787 无 data-normal-max → 线性滑杆
                    help:
                        '更低的值打开一个更长的时间窗口，使I-term Relax工作，同时增强I-term抑制。更高的值缩短时间窗口并减少抑制。')),
            _row(context,
                zh: '反重力增益',
                en: 'Antigravity Gain',
                control: _number(context, 'antigravity_gain',
                    decimals: 3, // html:790 data-step="0.001"
                    )),
            _row(context,
                zh: '反重力加速器',
                en: 'Antigravity Accelerator',
                control: _number(context, 'antigravity_accelerator',
                    decimals: 3, // html:797 data-step="0.001"
                    )),
            _row(context,
                zh: '反重力截止频率',
                en: 'Antigravity Cutoff Frequency',
                control: _number(context, 'antigravity_cutoff_lpf_hz')),
          ]),

          // 段 2：D-term 机械特性（html:808-839）
          InavTabSubTitle(text: l10n.inavPidDTermMechanics),
          InavSettingsTable(rows: [
            _row(context,
                zh: '最小D-Boost比例',
                en: 'D-Boost Min. Scale',
                control: _number(context, 'd_boost_min',
                    decimals: 3, // html:815 data-step="0.001"
                    help:
                        '定义杆子加速阶段允许的最大Dterm衰减。1.0表示Dterm不会衰减。0.5表示它允许缩小一半。较低的值在快速杆移动期间导致更快的响应。')),
            _row(context,
                zh: '最大D-Boost比例',
                en: 'D-Boost Max. Scale',
                control: _number(context, 'd_boost_max',
                    decimals: 3, // html:825 data-step="0.001"
                    help:
                        '定义到达最大角加速度时的最大Dterm增强。1.0表示D-Boost已禁用，2.0表示允许Dterm增长100％。 1.5到1.7之间的值通常是最佳选择。')),
            _row(context,
                zh: '加速度最大D-Boost值[dps^2]',
                en: 'Top D-Boost at acceleration [dps^2]',
                control: _number(context, 'd_boost_max_at_acceleration',
                    help:
                        '在角加速度（由陀螺仪或速率目标检测）达到给定加速度时，D-Boost完全活动。在0和此值之间，D-Boost因子按线性缩放。')),
            _row(context,
                zh: 'D-Boost陀螺仪LPF',
                en: 'D-Boost gyro LPF',
                control: _range(context, 'd_boost_gyro_delta_lpf_hz',
                    normalMax: 160, // html:831 data-normal-max="160"
                    help:
                        '应设置为螺旋桨清洗振荡的频率。5英寸四轴飞行器最好在80Hz左右工作，7英寸四轴飞行器最好在50Hz左右。')),
          ]),
          ],


          // 段 3：推力 PID 衰减（html:841-875，官方这一张是 settings-table--misc）
          InavTabSubTitle(text: l10n.inavPidTpaMechanics),
          InavSettingsTable(rows: [
            _row(context,
                zh: '推力PID衰减（TPA）',
                en: 'Thrust PID Attenuation (TPA)',
                control: _range(context, 'tpa_rate',
                    unit: '%', // html:852 data-unit="percent"
                    help:
                        '油门PID衰减系数。PID增益会从油门TPA断点处开始线性降低到最大油门时的TPA因子。',
                    onChanged: setTpaRate)),
            _row(context,
                zh: 'TPA 起始点',
                en: 'TPA Breakpoint',
                control: _range(context, 'tpa_breakpoint',
                    step: 5, // html:862 data-step="5"
                    help: '当油门位置超过该值时，油门PID减幅开始。',
                    onChanged: setTpaBreakpoint)),
            _row(context,
                zh: '固定翼TPA时间常数',
                en: 'Fixed Wing TPA Time Constant',
                control: _number(context, 'fw_tpa_time_constant',
                    unit: 'ms', // html:870 data-unit="msec"
                    help: 'TPA平滑和延迟时间常数反映飞机的非瞬时速度/油门响应。')),
          ]),

          // 段 4：固定翼水平调整（html:877-904）
          InavTabSubTitle(text: l10n.inavPidFwLevelTrim),
          InavSettingsTable(rows: [
            _row(context,
                zh: '水平调整 [deg]',
                en: 'Level Trim [deg]',
                control: _number(context, 'fw_level_pitch_trim',
                    decimals: 3, // html:891 data-step="0.001"
                    unit: '°', // html:891 data-unit="deg"
                    help: '自动水平飞行模式的俯仰调整。角度，+5表示机头应该抬高5度。')),
            _row(context,
                zh: 'Yaw I-term 冻结倾斜角度',
                en: 'Yaw Iterm freeze bank angle',
                control: _range(context, 'fw_yaw_iterm_freeze_bank_angle',
                    help:
                        '当飞机倾斜角度超过此值时，冻结偏航I-term。这有助于防止舵对转向的反作用。0表示禁用此功能。仅适用于固定翼飞行器。')),
          ]),
        ],
      ),
    );
  }
}
