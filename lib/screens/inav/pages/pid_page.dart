import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/pid_tuning_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../widgets/inav_expo_chart.dart';
import '../widgets/inav_confirm_dialog.dart';
import '../widgets/inav_ez_tune_panel.dart';
import '../widgets/inav_pid_slider_block.dart';
import '../widgets/inav_settings_table.dart';
import '../widgets/inav_web_widgets.dart';
import '../widgets/inav_pid_mechanics_subtab.dart';
import '../widgets/inav_pid_other_subtab.dart';
import '../widgets/inav_pid_subtab_header.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

String _pidText(BuildContext context, {required String zh, required String en}) {
  final localizations = AppLocalizations.of(context);
  final localeName = localizations?.localeName.toLowerCase() ?? 'en';
  return localeName.startsWith('zh') ? zh : en;
}


class InavPidPage extends StatefulWidget {
  const InavPidPage({super.key});

  @override
  State<InavPidPage> createState() => _InavPidPageState();
}

class _InavPidPageState extends State<InavPidPage> {
  InavPidSubtab _tab = InavPidSubtab.pidMain;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.read<InavPidTuningProvider>().load());
  }

  @override
  Widget build(BuildContext context) {
    final cap = context.watch<InavCapabilitiesProvider>().stateOf('pid_tuning');
    final readOnly = cap.isReadOnly;

    return Consumer<InavPidTuningProvider>(
      builder: (context, p, _) {
        final busy = p.isLoading || p.isSaving;

        return InavWebPage(
          title: AppLocalizations.of(context)!.inavTabPidTuning,
          actions: [
            if (busy)
              const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: InavWebColors.accent)),
            const SizedBox(width: 10),
            Text(
              p.isDirty
                  ? AppLocalizations.of(context)!.inavUnsavedChanges
                  : AppLocalizations.of(context)!.inavSynchronized,
              style: TextStyle(
                  color: p.isDirty
                      ? InavWebColors.warningText
                      : InavWebColors.textSecondary,
                  fontSize: AgcType.bodySmall),
            ),
          ],
          scroll: false,
          contentPadding: EdgeInsets.zero,
          bottomBar: _PidFooterBar(
            saveEnabled: !readOnly && !busy,
            refreshEnabled: !busy,
            busy: busy,
            onSave: () => p.save(),
            onRefresh: () => p.load(),
          ),
          bottomBarInScroll: true,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (readOnly) ...[
                        InavWebWarning(
                            text:
                                '${AppLocalizations.of(context)!.inavReadOnlyPrefix}：${cap.reason}'),
                        const SizedBox(height: 6),
                      ],
                      if (p.error != null) ...[
                        InavWebWarning(text: p.error!),
                        const SizedBox(height: 6),
                      ],
                      if (p.softErrors.isNotEmpty && !p.isLoading) ...[
                        InavWebInfoStrip(
                          text: AppText.tr(
                            '有 ${p.softErrors.length} 项读取失败，相关字段留空；可点刷新重试。',
                            '${p.softErrors.length} item(s) failed to load; press Refresh to retry.',
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      InavPidSubtabHeader(
                        tab: _tab,
                        onSelect: (t) => setState(() => _tab = t),
                      ),
                      const SizedBox(height: 6),
                      _buildSubtab(
                        context,
                        p: p,
                        readOnly: readOnly,
                        // 官方 `pid_tuning.js:242-248` 用同一个开关同时控制
                        // 滤波器三段与机械特性 I/D 两段的显隐。
                        ezEnabled: p.isMultirotor &&
                            (p.ezTune?.enabled ?? false),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSubtab(BuildContext context,
      {required InavPidTuningProvider p,
      required bool readOnly,
      required bool ezEnabled}) {
    switch (_tab) {
      case InavPidSubtab.pidMain:
        return _PidMainSubtab(p: p, readOnly: readOnly);
      case InavPidSubtab.pidOther:
        return InavPidOtherSubtab(p: p, readOnly: readOnly);
      case InavPidSubtab.rates:
        return _RatesSubtab(p: p, readOnly: readOnly);
      case InavPidSubtab.filters:
        return _FiltersSubtab(
            p: p, readOnly: readOnly, ezEnabled: ezEnabled);
      case InavPidSubtab.mechanics:
        return InavPidMechanicsSubtab(
            p: p, readOnly: readOnly, ezEnabled: ezEnabled);
    }
  }
}

class _PidFooterBar extends StatelessWidget {
  final bool saveEnabled;
  final bool refreshEnabled;
  final bool busy;
  final VoidCallback onSave;
  final VoidCallback onRefresh;

  const _PidFooterBar({
    required this.saveEnabled,
    required this.refreshEnabled,
    required this.busy,
    required this.onSave,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: InavWebColors.panelHeaderBg,
        border: Border(
            top: BorderSide(
                color: InavWebColors.panelBorder.withValues(alpha: 0.9))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          InavWebPrimaryButton(
              label: busy
                  ? AppLocalizations.of(context)!.inavSaving
                  : AppLocalizations.of(context)!.inavSave,
              icon: Icons.save,
              onPressed: saveEnabled ? onSave : null),
          const SizedBox(width: 8),
          InavWebOutlinedButton(
              label: AppLocalizations.of(context)!.inavRefresh,
              icon: Icons.refresh,
              onPressed: refreshEnabled ? onRefresh : null),
          if (busy) ...[
            const SizedBox(width: 10),
            const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: InavWebColors.accent)),
          ],
        ],
      ),
    );
  }
}

class _PidMainSubtab extends StatelessWidget {
  final InavPidTuningProvider p;
  final bool readOnly;
  const _PidMainSubtab({required this.p, required this.readOnly});

  @override
  Widget build(BuildContext context) {
    final pid = p.pid;
    final ez = p.ezTune;
    final l10n = AppLocalizations.of(context)!;
    if (pid == null) {
      return Center(
          child: Text(l10n.inavPidNoData,
              style: const TextStyle(color: InavWebColors.textSecondary)));
    }

    final ezEnabled = p.isMultirotor && ez != null && ez.enabled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Spacer(),
            InavWebOutlinedButton(
              label: l10n.inavPidSelectDefaults,
              icon: Icons.tune,
              // 官方 `pid_tuning.js:307` 先弹 `confirm_select_defaults`：
              // 「现有的 PID 参数和其他设置可能会丢失！」—— 这一步会写
              // applied_defaults、写 EEPROM 并重启，误触即永久清空调参。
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
              // 官方 `pid_tuning.js:299` 先弹 `confirm_reset_pid`。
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
        if (p.isMultirotor && ez != null) ...[
          _EzEnableBar(
            enabled: ezEnabled,
            onChanged:
                readOnly ? null : (v) => p.setEzTune(ez.copyWith(enabled: v)),
          ),
          const SizedBox(height: 6),
        ],
        // 官方 `ezTuneNote`：EZ Tune 开启时 PID 子页顶部给出「本页设置由 EZ Tune 控制」
        // 的告示条（`tabs/pid_tuning.html:9` 的 `#subtab-pid` 前置提示位）。
        if (ezEnabled) ...[
          InavWebInfoStrip(
            text: _pidText(
              context,
              zh: '重要：EZ Tune 已启用。本页所有设置均由 EZ Tune 控制。要使用 PID 调参，请先取消勾选“启用”。',
              en: 'Important: Ez Tune is enabled. All settings on this tab are set and controlled by Ez Tune. To use PID tuning, uncheck Enabled first.',
            ),
          ),
          const SizedBox(height: 6),
        ],
        if (ezEnabled)
          _EzTuneContent(p: p, readOnly: readOnly)
        else
          _PidSliders(p: p, readOnly: readOnly),
      ],
    );
  }
}

/// 官方 `#subtab-pid` 顶部那个 `data-axis` 缺省的绿盒子（`tabs/pid_tuning.html:22-35`，
/// 底色 `#2a9d8f`）：先是一段 `ezTuneEnabledTips` 说明，再是 `pid-switch-row`
/// （150px 粗体 label + `.toggle` 复选框）。官方文字色沿用 body 的 `#303030`。
class _EzEnableBar extends StatelessWidget {
  final bool enabled;
  final ValueChanged<bool>? onChanged;
  const _EzEnableBar({required this.enabled, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    const dark = Color(0xFF303030);
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF2A9D8F),
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              children: inavStrongSpans(
                _pidText(
                  context,
                  zh: '启用后，<strong>Ez Tune</strong> 会覆盖多项 INAV 设置以简化调参流程。你不必再逐项设置 PID 与滤波，只需调整 7 个滑杆，Ez Tune 会自动同步其余设置。Ez Tune 适合新手入门，也适合快速调好一台新机；不建议在进阶机型上使用，因为它会覆盖你已有的全部设置，之后无法再做精细调参。启用 Ez Tune 时，<strong>PID 调参</strong>子页中的设置会被 Ez Tune 覆盖。',
                  en: 'When enabled, <strong>Ez Tune</strong> will override multiple INAV settings to simplify the tuning process. Instead of setting each PID and filtering setting independently, you only have to work with 7 sliders. Ez Tune will automatically adjust all other settings to match your needs. Ez Tune is a great starting point for new users and a great way to quickly tune a new UAV. It is not recommended to use Ez Tune on advanced builds, as it will override all your settings and you will not be able to fine tune your UAV. When Ez Tune is enabled, settings from the <strong>PID tuning</strong> tab will be overridden by EzTune.',
                ),
                base: const TextStyle(color: dark, fontSize: AgcType.bodySmall, height: 1.4),
                strong: const TextStyle(
                    color: dark,
                    fontSize: AgcType.bodySmall,
                    height: 1.4,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                    _pidText(context,
                        zh: AppText.tr('启用', 'Enable'), en: 'Enabled'),
                    style: const TextStyle(
                        color: dark,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
              ),
              Checkbox(
                value: enabled,
                onChanged:
                    onChanged == null ? null : (v) => onChanged!(v ?? false),
                side: const BorderSide(color: dark),
                checkColor: const Color(0xFF2A9D8F),
                activeColor: Colors.white,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EzTuneContent extends StatelessWidget {
  final InavPidTuningProvider p;
  final bool readOnly;
  const _EzTuneContent({required this.p, required this.readOnly});

  @override
  Widget build(BuildContext context) {
    final ez = p.ezTune!;
    return LayoutBuilder(
      builder: (context, c) {
        final isNarrow = !InavLayout.fitsTwoColumn(context, c.maxWidth);
        final left = InavEzTuneFields(
          ez: ez,
          enabled: !readOnly,
          onChanged: (v) => p.setEzTune(v),
        );
        final right = InavEzTunePreview(ez: ez);
        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              const SizedBox(height: 8),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 12),
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 260, maxWidth: 360),
                child: right,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 官方 `#pid-sliders`：三张轴卡 + 非线性滑杆（详见 `inav_pid_slider_block.dart`）。
class _PidSliders extends StatelessWidget {
  final InavPidTuningProvider p;
  final bool readOnly;
  const _PidSliders({required this.p, required this.readOnly});

  @override
  Widget build(BuildContext context) {
    return InavPidSliders(
      pid: p.pid!,
      enabled: !readOnly,
      onChanged: (i, r) =>
          p.setPidValue(i, p: r.p, i: r.i, d: r.d, ff: r.ff),
    );
  }
}

/// Rates & Expo 子页。
///
/// 官方结构（`tabs/pid_tuning.html:443-643`）：
/// - 三段 `tab_subtitle`：`pidTuning_RatesAndExpo` / `pidTuning_Limits` /
///   `pidTuning_RateDynamics`（样式 `src/css/main.css:1279-1287`：18px 高 25px、
///   底边 1px `#37a8db`）。
/// - 12 张 `pid-sliders-axis` 卡片，底色按轴取（`pid_tuning.css:444-464`：
///   roll `#8ecae6`、pitch `#00b4d8`、yaw `#e9c46a`、axis3 `#f4a261`）。
/// - 卡片内每行是 `pid-slider-row`（`pid_tuning.css:404-425`）：标签固定 150px +
///   白底数字框。**本子页只有 3 行带 range 滑杆** —— `pid_tuning.html:551`
///   的 `heading_hold_rate_limit` 与 `:564`/`:571` 的两个 `max_angle_inclination_*`
///   都写了 `data-presentation="range"`（R45 纠正：早期注释误记成「本子页没有
///   滑杆」，实际是这三行一直在漏插）；其余行官方只有数字框。
/// - 两张 `200x117` expo 图分别贴在「Stabilized Expo」（pitch 轴）与
///   「Manual Expo」（axis3）卡片右上角，roll/pitch 与 yaw 叠画在同一张 canvas
///   （`pid_tuning.js:60-100`，与 `drawExpoCanvas()` 同口径）。
/// - `manual*` 两组是 `not-for-multirotor`；`heading_hold_rate_limit` 单独一张
///   `only-for-multirotor` 的「Other」卡（`pid_tuning.html:546-553`）。
class _RatesSubtab extends StatelessWidget {
  final InavPidTuningProvider p;
  final bool readOnly;
  const _RatesSubtab({required this.p, required this.readOnly});

  @override
  Widget build(BuildContext context) {
    final rate = p.rate;
    final l10n = AppLocalizations.of(context)!;
    if (rate == null) {
      return Text(l10n.inavPidNoRates,
          style: const TextStyle(color: InavWebColors.textSecondary));
    }

    final isMulti = p.isMultirotor;
    // 官方 pid_tuning.js:243-250：仅按 FC.EZ_TUNE.enabled 隐藏 .not-for-ez-tune，
    // 与平台无关（平台只决定 ez-tune-switch 是否显示，:250-253）。
    final ezTuneEnabled = p.ezTune?.enabled == true;
    final rd = p.rateDynamics;
    final epoch = p.loadEpoch;

    Widget intRow(String key, String label, int value, ValueChanged<int> set,
        {int? min, int? max}) {
      return _PidSliderRow(
        label: label,
        child: _PidNumBox(
          fieldKey: '$key-$epoch',
          value: value,
          enabled: !readOnly,
          onChanged: (n) => set(
              (min != null || max != null) ? n.clamp(min ?? n, max ?? n) : n),
        ),
      );
    }

    Widget settingRow(String name, String label,
        {int? min, int? max, bool slider = false}) {
      return _PidSettingRow(
        p: p,
        name: name,
        label: label,
        readOnly: readOnly,
        min: min,
        max: max,
        slider: slider,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PidSubTitle(text: l10n.inavPidRatesTitle),
        // 官方 `.not-for-ez-tune`（pid_tuning.html:448/471）：EZ Tune 开启时不渲染。
        if (!ezTuneEnabled) ...[
          _PidAxisCard(
            axisIndex: 0,
            title: l10n.inavPidStabilizedRates,
            rows: [
              intRow(
                  'rate_roll_rate',
                  _pidText(context, zh: '横滚 (°/s)', en: 'Roll (°/s)'),
                  rate.stabilizedRollRateDps,
                  (v) => p.setRate(rate.copyWith(stabilizedRollRateDps: v)),
                  min: 40,
                  max: 1000),
              intRow(
                  'rate_pitch_rate',
                  _pidText(context, zh: '俯仰 (°/s)', en: 'Pitch (°/s)'),
                  rate.stabilizedPitchRateDps,
                  (v) => p.setRate(rate.copyWith(stabilizedPitchRateDps: v)),
                  min: 40,
                  max: 1000),
              intRow(
                  'rate_yaw_rate',
                  _pidText(context, zh: '偏航 (°/s)', en: 'Yaw (°/s)'),
                  rate.stabilizedYawRateDps,
                  (v) => p.setRate(rate.copyWith(stabilizedYawRateDps: v)),
                  min: 40,
                  max: 1000),
            ],
          ),
          _PidAxisCard(
            axisIndex: 1,
            title: l10n.inavPidStabilizedExpo,
            chart: InavExpoChart(curves: [
              InavExpoCurve.rollPitch(
                  (rate.stabilizedRollPitchExpoPercent.clamp(0, 100)) / 100),
              InavExpoCurve.yaw(
                  (rate.stabilizedYawExpoPercent.clamp(0, 100)) / 100),
            ]),
            rows: [
              intRow(
                  'rate_rollpitch_expo',
                  _pidText(context, zh: '横滚 & 俯仰 (%)', en: 'Roll & Pitch (%)'),
                  rate.stabilizedRollPitchExpoPercent,
                  (v) => p.setRate(
                      rate.copyWith(stabilizedRollPitchExpoPercent: v)),
                  min: 0,
                  max: 100),
              intRow(
                  'rate_yaw_expo',
                  _pidText(context, zh: '偏航 (%)', en: 'Yaw (%)'),
                  rate.stabilizedYawExpoPercent,
                  (v) => p.setRate(rate.copyWith(stabilizedYawExpoPercent: v)),
                  min: 0,
                  max: 100),
            ],
          ),
        ],
        if (!isMulti) ...[
          _PidAxisCard(
            axisIndex: 2,
            title: l10n.inavPidManualRates,
            rows: [
              intRow(
                  'manual_roll',
                  _pidText(context, zh: '横滚 (%)', en: 'Roll (%)'),
                  rate.manualRollRate,
                  (v) => p.setRate(rate.copyWith(manualRollRate: v)),
                  min: 0,
                  max: 100),
              intRow(
                  'manual_pitch',
                  _pidText(context, zh: '俯仰 (%)', en: 'Pitch (%)'),
                  rate.manualPitchRate,
                  (v) => p.setRate(rate.copyWith(manualPitchRate: v)),
                  min: 0,
                  max: 100),
              intRow(
                  'manual_yaw',
                  _pidText(context, zh: '偏航 (%)', en: 'Yaw (%)'),
                  rate.manualYawRate,
                  (v) => p.setRate(rate.copyWith(manualYawRate: v)),
                  min: 0,
                  max: 100),
            ],
          ),
          _PidAxisCard(
            axisIndex: 3,
            title: l10n.inavPidManualExpo,
            chart: InavExpoChart(curves: [
              InavExpoCurve.rollPitch(
                  (rate.manualRollPitchExpoPercent.clamp(0, 100)) / 100),
              InavExpoCurve.yaw(
                  (rate.manualYawExpoPercent.clamp(0, 100)) / 100),
            ]),
            rows: [
              intRow(
                  'manual_rollpitch_expo',
                  _pidText(context, zh: '横滚 & 俯仰 (%)', en: 'Roll & Pitch (%)'),
                  rate.manualRollPitchExpoPercent,
                  (v) => p.setRate(
                      rate.copyWith(manualRollPitchExpoPercent: v)),
                  min: 0,
                  max: 100),
              intRow(
                  'manual_yaw_expo',
                  _pidText(context, zh: '偏航 (%)', en: 'Yaw (%)'),
                  rate.manualYawExpoPercent,
                  (v) => p.setRate(rate.copyWith(manualYawExpoPercent: v)),
                  min: 0,
                  max: 100),
            ],
          ),
        ] else
          _PidAxisCard(
            axisIndex: 3,
            title: _pidText(context, zh: '其他', en: 'Other'),
            rows: [
              settingRow(
                  'heading_hold_rate_limit',
                  _pidText(
                      context, zh: '航向保持速率 (°/s)', en: 'Heading Hold Rate (°/s)'),
                  // 官方 `pid_tuning.html:551` 带 `data-presentation="range"`
                  slider: true),
            ],
          ),

        // 官方 `pidTuning_Limits` + 一张 roll 轴卡片（`pid_tuning.html:556-575`）。
        _PidSubTitle(text: l10n.inavPidLimits),
        _PidAxisCard(
          axisIndex: 0,
          title: _pidText(
              context, zh: '最大倾角', en: 'Max Inclination Angle'),
          rows: [
            settingRow(
                'max_angle_inclination_rll',
                _pidText(context, zh: '横滚 (°/10)', en: 'Roll (°/10)'),
                // 官方 `pid_tuning.html:564/571` 两个输入都有 range 滑杆
                slider: true),
            settingRow(
                'max_angle_inclination_pit',
                _pidText(context, zh: '俯仰 (°/10)', en: 'Pitch (°/10)'),
                slider: true),
          ],
        ),

        // 官方 `pidTuning_RateDynamics` + wiki 链接 + roll/pitch/yaw 三张卡
        // （`pid_tuning.html:578-641`）；`cf_doc_version_bt` 的链接位置在标题右侧。
        _PidSubTitle(
          text: l10n.inavPidRateDynamics,
          trailing: _PidDocLink(
            label: 'Rate Dynamics Documentation',
            url: 'https://github.com/iNavFlight/inav/wiki/Rate-Dynamics',
          ),
        ),
        if (rd == null)
          Text(l10n.inavPidNoRateDynamics,
              style: const TextStyle(
                  color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall))
        else ...[
          _PidAxisCard(
            axisIndex: 0,
            title: _pidText(context, zh: '灵敏度', en: 'Sensitivity'),
            rows: [
              intRow(
                  'rd_center_sens',
                  _pidText(context, zh: '中心', en: 'Center'),
                  rd.sensitivityCenter,
                  (v) => p.setRateDynamics(
                      rd.copyWith(sensitivityCenter: v)),
                  min: 25,
                  max: 175),
              intRow(
                  'rd_end_sens',
                  _pidText(context, zh: '末端', en: 'End'),
                  rd.sensitivityEnd,
                  (v) =>
                      p.setRateDynamics(rd.copyWith(sensitivityEnd: v)),
                  min: 25,
                  max: 175),
            ],
          ),
          _PidAxisCard(
            axisIndex: 1,
            title: _pidText(context, zh: '校正', en: 'Correction'),
            rows: [
              intRow(
                  'rd_center_corr',
                  _pidText(context, zh: '中心', en: 'Center'),
                  rd.correctionCenter,
                  (v) => p.setRateDynamics(
                      rd.copyWith(correctionCenter: v)),
                  min: 10,
                  max: 95),
              intRow(
                  'rd_end_corr',
                  _pidText(context, zh: '末端', en: 'End'),
                  rd.correctionEnd,
                  (v) => p.setRateDynamics(rd.copyWith(correctionEnd: v)),
                  min: 10,
                  max: 95),
            ],
          ),
          _PidAxisCard(
            axisIndex: 2,
            title: _pidText(context, zh: '权重', en: 'Weight'),
            rows: [
              intRow(
                  'rd_center_weight',
                  _pidText(context, zh: '中心', en: 'Center'),
                  rd.weightCenter,
                  (v) =>
                      p.setRateDynamics(rd.copyWith(weightCenter: v)),
                  min: 0,
                  max: 95),
              intRow(
                  'rd_end_weight',
                  _pidText(context, zh: '末端', en: 'End'),
                  rd.weightEnd,
                  (v) => p.setRateDynamics(rd.copyWith(weightEnd: v)),
                  min: 0,
                  max: 95),
            ],
          ),
        ],
      ],
    );
  }
}

/// 官方 `tab_subtitle`（`main.css:1279-1287`）—— 统一走公共组件 [InavTabSubTitle]。
class _PidSubTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const _PidSubTitle({required this.text, this.trailing});

  @override
  Widget build(BuildContext context) =>
      InavTabSubTitle(text: text, trailing: trailing);
}

/// 官方 `pid-sliders-axis` 卡片（`pid_tuning.css:435-464`）。
///
/// 轴色：roll `#8ecae6` / pitch `#00b4d8` / yaw `#e9c46a` / axis3 `#f4a261`。
/// 有曲线时官方让 canvas `float:right` 顶在卡片右上角，这里用 Row 复刻；
/// 卡片内宽低于 456 时改为「图在上、行在下」避免溢出。
///
/// 触发宽度：内容宽 448~453px。Row 分支的最小需求 =
/// 标签 150（[_PidSliderRow]）+ 数字框 96（[_PidNumBox]）+ 间距 8 +
/// 图表 200（[InavExpoChart]）= 454px；原阈值 448 会让 448~453 落入
/// Row 分支并溢出 1~6px。留 2px 余量取 456。
class _PidAxisCard extends StatelessWidget {
  final int axisIndex;
  final String title;
  final List<Widget> rows;
  final Widget? chart;

  const _PidAxisCard({
    required this.axisIndex,
    required this.title,
    required this.rows,
    this.chart,
  });

  static Color colorOf(int axis) {
    return switch (axis) {
      0 => InavWebColors.pidAxisRoll,
      1 => InavWebColors.pidAxisPitch,
      2 => InavWebColors.pidAxisYaw,
      _ => const Color(0xFFF4A261), // pid_tuning.css:461-464 axis 3
    };
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text(
            title,
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: InavWebColors.textPrimary),
          ),
        ),
        ...rows,
      ],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colorOf(axisIndex),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      child: chart == null
          ? body
          : LayoutBuilder(
              builder: (context, c) {
                // 见类注释：448~453px 时 Row 分支必溢出，阈值上调到 456。
                if (c.maxWidth < 456) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Align(alignment: Alignment.centerLeft, child: chart),
                      const SizedBox(height: 6),
                      body,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: body),
                    const SizedBox(width: 8),
                    chart!,
                  ],
                );
              },
            ),
    );
  }
}

/// 官方 `pid-slider-row`：标签固定 150px（`pid_tuning.css:410-415`）+ 数字框。
class _PidSliderRow extends StatelessWidget {
  final String label;
  final Widget child;
  const _PidSliderRow({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 13, color: InavWebColors.textPrimary),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// 官方 `pid-slider-row input[type=number]`（`pid_tuning.css:417-425`）：
/// 白底、1px `#ccc` 边、圆角 3、内边距 0.3em。
class _PidNumBox extends StatelessWidget {
  final String fieldKey;
  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const _PidNumBox({
    required this.fieldKey,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      child: TextFormField(
        key: ValueKey(fieldKey),
        initialValue: '$value',
        enabled: enabled,
        style: const TextStyle(fontSize: 13),
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: enabled ? Colors.white : const Color(0xFFF0F0F0),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(3),
            borderSide: const BorderSide(color: Color(0xFFCCCCCC)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(3),
            borderSide: const BorderSide(color: Color(0xFFCCCCCC)),
          ),
        ),
        keyboardType:
            const TextInputType.numberWithOptions(decimal: false, signed: false),
        onChanged: (s) {
          final n = int.tryParse(s.trim());
          if (n != null) onChanged(n);
        },
      ),
    );
  }
}

/// settings 字典驱动的行（官方 `data-setting` 控件，读不到时留空）。
///
/// `slider: true` 用于官方带 `data-presentation="range"` 的行 —— 本子页只有
/// `pid_tuning.html:551/564/571` 三处（`heading_hold_rate_limit` 与
/// `max_angle_inclination_rll/pit`），这三个输入在官方 DOM 里被 `sliderize()`
/// 插了一根线性滑杆（无 `data-normal-max`，`js/gui.js:371-460`）。
class _PidSettingRow extends StatelessWidget {
  final InavPidTuningProvider p;
  final String name;
  final String label;
  final bool readOnly;
  final int? min;
  final int? max;
  final bool slider;

  const _PidSettingRow({
    required this.p,
    required this.name,
    required this.label,
    required this.readOnly,
    this.min,
    this.max,
    this.slider = false,
  });

  @override
  Widget build(BuildContext context) {
    final raw = p.settingValue(name);
    final num? value = raw is num ? raw : num.tryParse('${raw ?? ''}');
    if (!p.hasSetting(name) || value == null) {
      return _PidSliderRow(
        label: label,
        child: Text('N/A',
            style: const TextStyle(
                fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary)),
      );
    }
    // 官方 `settings.js:165` 把固件的 `s.setting.min/max` 原样交给 `sliderize()`，
    // 滑杆量程与数字框的 `min`/`max` 都取同一对数（这里允许调用点覆盖）。
    final info = p.settingInfo(name);
    final int lo = min ?? info?.min ?? value.round();
    final int hi = max ?? info?.max ?? value.round();

    if (slider && info != null && info.max > info.min) {
      return InavSettingRangeRow(
        label: label,
        settingName: name,
        value: value.round().clamp(lo, hi),
        spec: InavRangeSpec(min: lo, max: hi),
        enabled: !readOnly,
        onChanged: (n) => p.setSettingValueByName(name, n.clamp(lo, hi)),
      );
    }

    return _PidSliderRow(
      label: label,
      child: _PidNumBox(
        fieldKey: '$name-${p.loadEpoch}',
        value: value.round(),
        enabled: !readOnly,
        onChanged: (n) => p.setSettingValueByName(name, n.clamp(lo, hi)),
      ),
    );
  }
}

/// 官方 `cf_doc_version_bt` 的 wiki 链接（`pid_tuning.html:579-581`）。
class _PidDocLink extends StatelessWidget {
  final String label;
  final String url;
  const _PidDocLink({required this.label, required this.url});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          label,
          style: const TextStyle(
              fontSize: AgcType.bodySmall,
              color: InavWebColors.accent,
              decoration: TextDecoration.underline),
        ),
      ),
    );
  }
}

class _FiltersSubtab extends StatelessWidget {
  final InavPidTuningProvider p;
  final bool readOnly;

  /// EZ Tune 开启时隐藏前三段。
  /// 官方 `.not-for-ez-tune` 覆盖 `#mainFilters` / `#advancedFilters` /
  /// `#dtermFilters`（`pid_tuning.html:645-751`），由
  /// `pid_tuning.js:242-248` 统一切换 —— 这些值被 EZ Tune 接管，
  /// 继续显示只会让用户以为改了有效。RPM 段不在其中，保持显示。
  final bool ezEnabled;

  const _FiltersSubtab({
    required this.p,
    required this.readOnly,
    this.ezEnabled = false,
  });

  Widget _notSupported(BuildContext context, String name) => Text(
        '${_pidText(context, zh: '不支持', en: 'not supported')} ($name)',
        style:
            const TextStyle(color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
      );

  /// 官方 `input[data-presentation="range"]`（`js/gui.js:371-460` 的 `sliderize()`）：
  /// 数字框 + 右侧滑杆。`normalMax` 即官方 `data-normal-max`，决定是否走非线性映射。
  Widget _rangeField(BuildContext context, String name,
      {int? normalMax, int step = 1}) {
    final info = p.settingInfo(name);
    if (info == null) return _notSupported(context, name);
    final raw = p.settingValue(name);
    final int v =
        raw is num ? raw.toInt() : (int.tryParse('${raw ?? ''}') ?? info.min);
    return InavSettingRangeField(
      settingName: name,
      value: v,
      spec: InavRangeSpec(
          min: info.min, max: info.max, normalMax: normalMax, step: step),
      enabled: !readOnly,
      onChanged: (nv) => p.setSettingValueByName(name, nv),
    );
  }

  Widget _boolField(BuildContext context, String name) {
    final info = p.settingInfo(name);
    if (info == null) return _notSupported(context, name);
    final raw = p.settingValue(name);
    final bool on = raw is bool ? raw : (raw is num && raw != 0);
    return InavSettingCheckbox(
      settingName: name,
      value: on,
      enabled: !readOnly,
      onChanged: (v) => p.setSettingValueByName(name, v ? 1 : 0),
    );
  }

  Widget _selectField(BuildContext context, String name) {
    final info = p.settingInfo(name);
    if (info == null) return _notSupported(context, name);
    final values = info.lookupValues ?? const <String>[];
    if (values.isEmpty) return _notSupported(context, name);
    return InavSettingSelect(
      settingName: name,
      values: values,
      value: p.settingValue(name)?.toString(),
      enabled: !readOnly,
      onChanged: (v) => p.setSettingValueByName(name, v),
    );
  }

  InavSettingTableRow _row(BuildContext context, String name,
      {int? normalMax,
      int step = 1,
      required String zh,
      required String en,
      bool asBool = false,
      bool asSelect = false}) {
    return InavSettingTableRow(
      label: _pidText(context, zh: zh, en: en),
      control: asSelect
          ? _selectField(context, name)
          : asBool
              ? _boolField(context, name)
              : _rangeField(context, name, normalMax: normalMax, step: step),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InavWebSection(
      title: l10n.inavPidFiltersTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 官方 `#subtab-filters`（`pid_tuning.html:644-780`）：4 段 `tab_subtitle`，
          // 段内是 `settings-table--filtering` 两列表格；本页 `gui_box_titlebar` 计数为 0。
          // EZ Tune 开启时这三段由 EZ Tune 接管（官方 .not-for-ez-tune）。
          if (!ezEnabled) ...[
          _PidSubTitle(
              text: _pidText(context,
                  zh: '陀螺仪滤波器', en: 'Gyro filters')), // pidTuning_mainFilters
          InavSettingsTable(rows: [
            _row(context, 'gyro_main_lpf_hz',
                normalMax: 250, // html:653
                zh: '主陀螺仪滤波器截止频率',
                en: 'Main gyro filter cutoff frequency'),
            _row(context, 'gyro_dyn_lpf_min_hz',
                normalMax: 150, // html:664
                zh: '动态陀螺仪低通滤波最小截止频率',
                en: 'Dynamic gyro LPF min. cutoff'),
            _row(context, 'gyro_dyn_lpf_max_hz',
                normalMax: 500, // html:675
                zh: '动态陀螺仪低通滤波最大截止频率',
                en: 'Dynamic gyro LPF max. cutoff'),
            _row(context, 'gyro_dyn_lpf_curve_expo',
                // html:686 无 data-normal-max → 线性滑杆
                zh: '动态陀螺仪低通滤波曲线，指数部分',
                en: 'Dynamic gyro LPF curve expo'),
          ]),
          _PidSubTitle(
              text: _pidText(context,
                  zh: '高级陀螺仪滤波器',
                  en: 'Advanced gyro filters')), // pidTuning_advancedFilters
          InavSettingsTable(rows: [
            _row(context, 'dynamic_gyro_notch_mode',
                asSelect: true, // html:698 是 <select>，不是 range
                zh: '矩阵滤波器类型',
                en: 'Matrix Filter Type'),
            _row(context, 'dynamic_gyro_notch_min_hz',
                normalMax: 150, // html:711
                zh: '矩阵滤波器最小频率',
                en: 'Matrix Filter Min Frequency'),
            _row(context, 'dynamic_gyro_notch_q',
                normalMax: 300, // html:722
                zh: '矩阵滤波器Q因数',
                en: 'Matrix Filter Q Factor'),
            _row(context, 'setpoint_kalman_q',
                normalMax: 500, // html:731
                zh: 'Unicorn 滤波器Q因数',
                en: 'Unicorn Filter Q Factor'),
          ]),
          _PidSubTitle(
              text: _pidText(context,
                  zh: 'D-term 滤波器',
                  en: 'D-term filters')), // pidTuning_dtermFilters
          InavSettingsTable(rows: [
            _row(context, 'dterm_lpf_hz',
                normalMax: 200, // html:745
                zh: 'D-term LPF 低通滤波器截止频率',
                en: 'D-term LPF cutoff frequency'),
          ]),
          ],

          _PidSubTitle(
              text: _pidText(context,
                  zh: '陀螺仪RPM滤波器',
                  en: 'Gyro RPM filters')), // pidTuning_rpmFilters
          InavSettingsTable(rows: [
            // html:766 是 `input[type=checkbox].toggle`，不是 range
            _row(context, 'rpm_gyro_filter_enabled',
                asBool: true,
                zh: '陀螺仪RPM滤波器（需要ESC遥测）',
                en: 'Gyro RPM filter (requires ESC telemetry)'),
            _row(context, 'rpm_gyro_min_hz',
                // html:768 无 data-normal-max → 线性滑杆；该块官方无多旋翼门控
                zh: '陀螺仪RPM滤波器最小频率',
                en: 'Gyro RPM filter min. frequency'),
          ]),
        ],
      ),
    );
  }
}
