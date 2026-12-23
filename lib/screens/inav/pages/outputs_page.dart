import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_mixer_image_map.dart';
import '../../../models/inav/inav_mixer_models.dart';
import '../../../models/inav/inav_outputs_models.dart';
import '../../../providers/inav/outputs_provider.dart';
import '../../../providers/msp_provider.dart';
import '../../../services/inav/inav_page_activity.dart';
import '../widgets/inav_numeric_cell.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../config/app_theme.dart';
import '../../../theme/agc_tokens.dart';

class InavOutputsPage extends StatefulWidget {
  const InavOutputsPage({super.key, this.activity});

  /// 页面可见性：输出页有 100ms 加速度、150ms 实时、200ms 模拟量三条轮询，
  /// 页面保活后不可见时必须跳拍，否则会把单条 MSP 队列占满。
  final InavPageActivity? activity;

  @override
  State<InavOutputsPage> createState() => _InavOutputsPageState();
}

class _InavOutputsPageState extends State<InavOutputsPage> {
  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<InavOutputsProvider>(
      create: (_) {
        final p = InavOutputsProvider(
            mspProvider: context.read<MspProvider>(),
            activity: widget.activity);
        p.load().then((_) => p.startPolling());
        return p;
      },
      child: Consumer<InavOutputsProvider>(
        builder: (context, p, _) {
          final l10n = AppLocalizations.of(context)!;
          final misc = p.misc;
          final mincommand = misc?.mincommand ?? 1000;
          final maxthrottle = misc?.maxthrottle ?? 2000;
          final fullScale = (maxthrottle - mincommand).clamp(1, 100000);

          final motors = p.mixer?.numberOfMotors ?? p.motorOutputs.length;
          final motorCount = motors <= 0 ? p.motorOutputs.length : motors;

          final isMotorInverted = p.motorDirectionInverted;
          final platformType = p.mixer?.platformType;
          final isReversed = isMotorInverted &&
              (platformType == 0 || platformType == 3); // MULTIROTOR/TRICOPTER
          final previewAsset = _previewAssetPath(
              appliedMixerPreset: p.mixer?.appliedMixerPreset,
              reversed: isReversed);

          final pwmDisabled = !p.featurePwmOutputEnabled;
          final testToggleEnabled = p.allowTestMode && !p.armed;

          return InavWebPage(
            title: l10n.inavTabOutputs,
            actions: [
              InavWebOutlinedButton(
                label: l10n.inavRefresh,
                icon: Icons.refresh,
                onPressed: (p.isLoading || p.isSaving)
                    ? null
                    : () => p.load().then((_) => p.startPolling()),
              ),
              const SizedBox(width: 8),
              if (p.isLoading || p.isSaving)
                const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: InavWebColors.accent)),
            ],
            scroll: false,
            contentPadding: EdgeInsets.zero,
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (p.error != null) ...[
                          InavWebWarning(text: p.error!),
                          const SizedBox(height: 8),
                        ],
                        if (pwmDisabled) ...[
                          _RedBanner(
                              text: l10n.inavPwmOutputDisabledWarning),
                          const SizedBox(height: 8),
                        ],
                        _buildConfigSection(context, p),
                        const SizedBox(height: 8),
                        _buildMotorsSection(
                          context,
                          p,
                          motorCount: motorCount,
                          mincommand: mincommand,
                          maxthrottle: maxthrottle,
                          fullScale: fullScale,
                          previewAsset: previewAsset,
                          testToggleEnabled: testToggleEnabled,
                        ),
                        const SizedBox(height: 8),
                        _buildServosSection(context, p),
                        const SizedBox(height: 6),
                      ],
                    ),
                  ),
                ),
                _BottomToolbar(
                  saving: p.isSaving,
                  onUpdate: () => p.updateToFc(reboot: false),
                  onSave: () => p.updateToFc(reboot: true),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildConfigSection(BuildContext context, InavOutputsProvider p) {
    final l10n = AppLocalizations.of(context)!;
    final mixer = p.mixer;
    final platform = mixer?.platformType;
    final platformNeedsMotorStop =
        platform == 1 || platform == 4 || platform == 5; // AIRPLANE/ROVER/BOAT
    final motorStopEnabled = p.motorStopOnLowSetting ?? false;
    final showMotorStopWarning = platform != null &&
        ((platformNeedsMotorStop && !motorStopEnabled) ||
            (!platformNeedsMotorStop && motorStopEnabled));

    final escChoices = p.escProtocolChoices;
    final servoRateChoices = p.servoRateChoices;

    final show3d = p.feature3dEnabled;
    final cfg3d = p.cfg3d ??
        const Inav3dConfig(
            deadbandLow: 1425, deadbandHigh: 1575, neutral: 1500);

    bool isDigitalEsc(dynamic v) {
      if (v is num) return v.toInt() >= 5; // INAV reference heuristic
      if (v is String) {
        final parsed = int.tryParse(v.trim());
        if (parsed != null) return parsed >= 5;
        final u = v.toUpperCase();
        return u.contains('DSHOT') ||
            u.contains('PROSHOT') ||
            u.contains('DIGITAL');
      }
      return false;
    }

    final idle = p.throttleIdle;
    final digital = isDigitalEsc(p.escProtocolValue);
    final idleThreshold = digital ? 7.0 : 10.0;
    final showIdleInfo = (idle != null) && (idle > idleThreshold);

    return InavWebSection(
      title: l10n.inavConfiguration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _checkboxRow(
            title: l10n.inavPwmOutputEnableDetailed,
            value: p.featurePwmOutputEnabled,
            onChanged: (v) => p.setFeaturePwmOutputEnabled(v),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: (p.escProtocolValue is String)
                      ? p.escProtocolValue as String?
                      : null,
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  decoration: InavWebInputDecorations.outlined(
                      labelText: l10n.inavEscProtocol),
                  items: escChoices
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged:
                      escChoices.isEmpty ? null : (v) => p.setEscProtocol(v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  // servo_pwm_rate 是整数 setting，provider 侧存的是 num，
                  // 下拉需要 String 才能匹配候选表。
                  value: p.servoRateValue?.toString(),
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  decoration:
                      InavWebInputDecorations.outlined(
                          labelText: l10n.inavServoRate),
                  items: servoRateChoices
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: servoRateChoices.isEmpty
                      ? null
                      : (v) => p.setServoRate(v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (showMotorStopWarning)
            InavWebWarning(
                text: l10n.inavMotorStopConfigMismatchWarning),
          const SizedBox(height: 8),
          _checkboxRow(
            title: l10n.inavMotorStopDetailed,
            value: p.motorStopOnLowSetting ?? false,
            onChanged: (v) => p.setMotorStopOnLow(v),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _numberField(
                  label: l10n.inavIdleThrottleDetailed,
                  initial: p.throttleIdle?.toStringAsFixed(2) ?? '',
                  onChanged: (s) {
                    final v = double.tryParse(s.trim());
                    if (v != null) p.setThrottleIdle(v);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _numberField(
                  label: l10n.inavThrottleScaleDetailed,
                  initial: p.throttleScale?.toStringAsFixed(2) ?? '',
                  onChanged: (s) {
                    final v = double.tryParse(s.trim());
                    if (v != null) p.setThrottleScale(v);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _numberField(
                  label: l10n.inavMotorPolesDetailed,
                  initial: p.motorPoles?.toString() ?? '',
                  onChanged: (s) {
                    final v = int.tryParse(s.trim());
                    if (v != null) p.setMotorPoles(v);
                  },
                ),
              ),
            ],
          ),
          if (showIdleInfo) ...[
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFD9F6D8),
                border: Border.all(color: const Color(0xFF7ECF7B)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                digital
                    ? l10n.inavIdleThrottleDigitalTip(idle.toStringAsFixed(1))
                    : l10n.inavIdleThrottleAnalogTip(idle.toStringAsFixed(1)),
                style: const TextStyle(color: Colors.black, fontSize: AgcType.bodySmall),
              ),
            ),
          ],
          const SizedBox(height: 6),
          _checkboxRow(
            title: l10n.inavReversibleMotorsDetailed,
            value: p.feature3dEnabled,
            onChanged: (v) => p.setFeatureReversibleMotors(v),
          ),
          if (show3d) ...[
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF1F1F1),
                border: Border.all(color: InavWebColors.panelBorder),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                l10n.inavReversibleMotorsTip,
                style: TextStyle(
                    color: InavWebColors.textSecondary,
                    fontSize: AgcType.bodySmall,
                    height: 1.3),
              ),
            ),
          ],
          if (show3d) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _numberField(
                    label: l10n.inav3dDeadbandLow,
                    initial: cfg3d.deadbandLow.toString(),
                    onChanged: (s) {
                      final v = int.tryParse(s.trim());
                      if (v != null) p.update3dConfig(deadbandLow: v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _numberField(
                    label: l10n.inav3dDeadbandHigh,
                    initial: cfg3d.deadbandHigh.toString(),
                    onChanged: (s) {
                      final v = int.tryParse(s.trim());
                      if (v != null) p.update3dConfig(deadbandHigh: v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _numberField(
                    label: l10n.inav3dNeutral,
                    initial: cfg3d.neutral.toString(),
                    onChanged: (s) {
                      final v = int.tryParse(s.trim());
                      if (v != null) p.update3dConfig(neutral: v);
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMotorsSection(
    BuildContext context,
    InavOutputsProvider p, {
    required int motorCount,
    required int mincommand,
    required int maxthrottle,
    required int fullScale,
    required String? previewAsset,
    required bool testToggleEnabled,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final motors = p.motorOutputs;
    final cfg3d = p.cfg3d;

    int baseForDisable() =>
        p.feature3dEnabled ? (cfg3d?.neutral ?? 1500) : mincommand;

    String formatMotorValue(int v) {
      if (p.feature3dEnabled) return v.toString();
      final normalized = (v - mincommand).clamp(0, fullScale);
      final pct = (100.0 * normalized / fullScale).round();
      return '$pct%';
    }

    return InavWebSection(
      title: l10n.inavMotors,
      child: LayoutBuilder(
        builder: (context, c) {
          final isNarrow = !InavLayout.fitsTwoColumn(context, c.maxWidth);
          final left = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // titles + bars
              _MotorBars(
                motorCount: motorCount,
                values: motors,
                mincommand: mincommand,
                fullScale: fullScale,
                formatter: formatMotorValue,
              ),
              const SizedBox(height: 6),
              // sliders + values
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        for (var i = 0; i < motorCount; i++)
                          _MotorSliderRow(
                            enabled: p.testMode && !p.armed,
                            label: l10n.inavMotorIndexShort('${i + 1}'),
                            min: mincommand,
                            max: maxthrottle,
                            value: (i < motors.length
                                    ? motors[i]
                                    : baseForDisable())
                                .clamp(mincommand, maxthrottle),
                            onChanged: (v) => p.setMotorValue(i, v),
                          ),
                        _MotorSliderRow(
                          enabled: p.testMode && !p.armed,
                          label: l10n.inavMaster,
                          min: mincommand,
                          max: maxthrottle,
                          value: (motors.isNotEmpty
                                  ? motors.first
                                  : baseForDisable())
                              .clamp(mincommand, maxthrottle),
                          onChanged: (v) => p.setMotorMaster(v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 72,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < motorCount; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              formatMotorValue(i < motors.length
                                  ? motors[i]
                                  : baseForDisable()),
                              style: const TextStyle(
                                  color: InavWebColors.textPrimary,
                                  fontSize: AgcType.bodySmall),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          );

          final right = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MotorPreviewAndStats(
                previewAsset: previewAsset,
                motorMixRules: p.motorMixRules,
                appliedMixerPreset: p.mixer?.appliedMixerPreset,
                accRms: p.accRms,
                currentA: p.analog?.currentA,
                voltageV: p.analog?.voltageV,
              ),
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F7F7),
                  border: Border.all(color: InavWebColors.panelBorder),
                ),
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.inavMotorTestModeNotes,
                      style: TextStyle(
                          color: InavWebColors.textSecondary,
                          fontSize: AgcType.bodySmall,
                          height: 1.35),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Checkbox(
                          value: p.testMode,
                          onChanged: (!testToggleEnabled)
                              ? null
                              : (v) => p.setTestMode(v ?? false),
                        ),
                        Expanded(
                          child: Text(
                            p.armed
                                ? l10n.inavTestModeDisabledWhileArmed
                                : l10n.inavEnableMotorOutputControlTestMode,
                            style: TextStyle(
                                color: p.armed
                                    ? InavWebColors.textSecondary
                                    : InavWebColors.textPrimary,
                                fontSize: AgcType.bodySmall),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );

          if (isNarrow) {
            return Column(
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
              Expanded(flex: 3, child: left),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: right),
            ],
          );
        },
      ),
    );
  }

  Widget _buildServosSection(BuildContext context, InavOutputsProvider p) {
    final l10n = AppLocalizations.of(context)!;
    final values = p.servoOutputs;
    final cfg = p.servoEdit;
    final mapping = p.outputMapping;

    final bar = _ServoBars(values: values, configured: p.configuredServoIds);

    final columns = <String>[
      l10n.inavName,
      l10n.inavMiddle,
      l10n.inavMin,
      l10n.inavMax,
      l10n.inavRate,
      l10n.inavReverse,
      l10n.inavPidOutput
    ];
    final rows = <List<Widget>>[];

    // 官方 `process_servos()`（`tabs/outputs.js:270-320`）：
    // ① 逐个 servoIndex 渲染，但只有 `SERVO_RULES.isServoConfigured(i)` 的行才显示；
    // ② 输出位序号 `usedServoIndex` 只对已配置的行自增 —— 所以 S 号是「第几个被用到的
    //    舵机」，不是原始 servo 索引（中间有空号时两者不同）；
    // ③ 一个都没用上时整张表隐藏（`tabs/outputs.js:358-366`，官方容器
    //    `#servo-config-table-container` 直接 hide）。
    final configured = p.configuredServoIds;
    // 舵机混控读失败时 `configured` 会是空的：此时退回「全显示」，
    // 免得因为一次读取超时把整张表藏掉。
    final filterByRules = configured.isNotEmpty;
    var usedIndex = 0;

    for (var i = 0; i < cfg.length; i++) {
      if (filterByRules && !configured.contains(i)) continue;
      final e = cfg[i];
      final out = mapping?.getServoOutput(usedIndex);
      usedIndex++;
      rows.add([
        Text('${l10n.inavServo} $i'),
        InavNumericCell(
          key: ValueKey('servo-$i-middle'),
          value: e.middle.toDouble(),
          // 官方 mid/min/max 三个输入框都是 min=500 max=2500（`tabs/outputs.js:277-279`）。
          min: 500,
          max: 2500,
          width: 70,
          onChanged: (v) =>
              p.updateServoEntry(i, e.copyWith(middle: v.round())),
        ),
        InavNumericCell(
          key: ValueKey('servo-$i-min'),
          value: e.min.toDouble(),
          min: 500,
          max: 2500,
          width: 70,
          onChanged: (v) => p.updateServoEntry(i, e.copyWith(min: v.round())),
        ),
        InavNumericCell(
          key: ValueKey('servo-$i-max'),
          value: e.max.toDouble(),
          min: 500,
          max: 2500,
          width: 70,
          onChanged: (v) => p.updateServoEntry(i, e.copyWith(max: v.round())),
        ),
        InavNumericCell(
          key: ValueKey('servo-$i-rate'),
          // 官方 rate 输入框是 `Math.abs(rate)` + 单独的 reverse 勾选
          // （`tabs/outputs.js:286-291`），范围 `MIN_SERVO_RATE..MAX_SERVO_RATE`
          // = 0..125（`js/fc.js:93-94`）。
          value: e.absRate.toDouble(),
          min: 0,
          max: 125,
          width: 70,
          onChanged: (v) =>
              p.updateServoEntry(i, e.copyWith(rate: e.reversed ? -v.round() : v.round())),
        ),
        Center(
          child: Checkbox(
            value: e.reversed,
            onChanged: (v) => p.updateServoEntry(
                i, e.copyWith(rate: (v ?? false) ? -e.absRate : e.absRate)),
          ),
        ),
        Text(out == null ? '-' : 'S$out'),
      ]);
    }

    return InavWebSection(
      title: l10n.inavServos,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          bar,
          const SizedBox(height: 6),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                l10n.inavNoServoConfigured,
                style: const TextStyle(
                    fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary),
              ),
            )
          else
            InavWebTable(
              columns: columns,
              columnFlex: const [1.1, 0.8, 0.8, 0.8, 0.7, 0.6, 0.6],
              rows: rows,
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                    value: p.liveMode,
                    onChanged: (v) => p.setLiveMode(v ?? false)),
                Text(l10n.inavLiveMode,
                    style: TextStyle(
                        color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _checkboxRow(
      {required String title,
      required bool value,
      required ValueChanged<bool> onChanged}) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Row(
        children: [
          Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall))),
        ],
      ),
    );
  }

  static Widget _numberField(
      {required String label,
      required String initial,
      required ValueChanged<String> onChanged}) {
    return _SyncedNumberField(
        label: label, value: initial, onChanged: onChanged);
  }

  static String? _previewAssetPath(
      {required int? appliedMixerPreset, required bool reversed}) {
    if (appliedMixerPreset == null || appliedMixerPreset < 0)
      return 'assets/inav/motor_order/custom.svg';
    final entry = InavMixerImageMap.byPresetId[appliedMixerPreset];
    final image = entry?.image ?? 'custom';
    // INAV Configurator only ships `custom.svg` (no reverse variant). Keep it stable to avoid
    // trying to load a non-existent `custom_reverse.svg`.
    if (image == 'custom') return 'assets/inav/motor_order/custom.svg';
    final name = reversed ? '${image}_reverse' : image;
    return 'assets/inav/motor_order/$name.svg';
  }
}

/// 数字输入框：外部值变化时要能回填。
///
/// 之前直接用 `TextFormField(initialValue: ...)` —— `initialValue` 只在
/// State 首次创建时生效，而这三个值（throttle_idle / throttle_scale /
/// motor_poles）是 `load()` 异步读回来的：首帧 null → 空串，值回来之后
/// 父级 rebuild 传新 initialValue，输入框**仍然保持空**。
/// 用户看到的就是「官方有值、我方三个框全空」。
class _SyncedNumberField extends StatefulWidget {
  const _SyncedNumberField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_SyncedNumberField> createState() => _SyncedNumberFieldState();
}

class _SyncedNumberFieldState extends State<_SyncedNumberField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value);
  final FocusNode _focusNode = FocusNode();

  @override
  void didUpdateWidget(covariant _SyncedNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 正在输入时不要抢光标；失焦后（或本来就没焦点）跟随外部值。
    final busy = _focusNode.hasFocus;
    if (!busy &&
        widget.value != oldWidget.value &&
        _controller.text != widget.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      focusNode: _focusNode,
      onChanged: widget.onChanged,
      keyboardType:
          const TextInputType.numberWithOptions(decimal: true, signed: true),
      decoration: InavWebInputDecorations.outlined(labelText: widget.label),
    );
  }
}

class _RedBanner extends StatelessWidget {
  final String text;
  const _RedBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFB00020),
        border: Border.all(color: const Color(0xFF7A0016)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(text,
          style: const TextStyle(
              color: Colors.white, fontSize: AgcType.bodySmall, fontWeight: FontWeight.w600)),
    );
  }
}

class _BottomToolbar extends StatelessWidget {
  final bool saving;
  final VoidCallback onUpdate;
  final VoidCallback onSave;

  const _BottomToolbar({
    required this.saving,
    required this.onUpdate,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
          const Spacer(),
          InavWebOutlinedButton(
            label: l10n.inavUpdate,
            icon: Icons.upload,
            onPressed: saving ? null : onUpdate,
          ),
          const SizedBox(width: 10),
          InavWebPrimaryButton(
            // 官方 `outputs.html` 的保存按钮是 `configurationButtonSave`
            // （「保存并重启」）—— 电机/舵机配置确实要重启才生效。
            label: saving ? l10n.inavSaving : l10n.inavSaveAndReboot,
            icon: Icons.save,
            onPressed: saving ? null : onSave,
          ),
        ],
      ),
    );
  }
}

class _MotorPreviewAndStats extends StatelessWidget {
  final String? previewAsset;
  final List<InavMotorMixRule> motorMixRules;
  final int? appliedMixerPreset;
  final double accRms;
  final double? currentA;
  final double? voltageV;

  const _MotorPreviewAndStats({
    required this.previewAsset,
    required this.motorMixRules,
    required this.appliedMixerPreset,
    required this.accRms,
    required this.currentA,
    required this.voltageV,
  });

  bool get _showMotorNumbers {
    // INAV only labels numbers for quad_x image (preset id=3 typically).
    return (appliedMixerPreset == 3) && motorMixRules.length >= 4;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 160,
          height: 160,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF7F7F7),
              border: Border.all(color: InavWebColors.panelBorder),
            ),
            padding: const EdgeInsets.all(8),
            child: previewAsset == null
                ? Center(
                    child: Text(l10n.inavPreview,
                        style: TextStyle(
                            color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall)))
                : LayoutBuilder(
                    builder: (context, c) {
                      final w = c.maxWidth;
                      final h = c.maxHeight;
                      // INAV: numbers appear at ~28px/30px and right/bottom are (width-20)/(height-20).
                      double leftFor(InavMotorMixRule r) =>
                          (r.roll < -0.5) ? (w - 20) : 28;
                      double topFor(InavMotorMixRule r) =>
                          (r.pitch > 0.5) ? (h - 20) : 30;

                      return Stack(
                        children: [
                          Positioned.fill(
                              child: SvgPicture.asset(previewAsset!,
                                  fit: BoxFit.contain)),
                          if (_showMotorNumbers)
                            for (var i = 0; i < 4; i++)
                              Positioned(
                                left:
                                    leftFor(motorMixRules[i]).clamp(0, w - 14),
                                top: topFor(motorMixRules[i]).clamp(0, h - 14),
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.black),
                                ),
                              ),
                        ],
                      );
                    },
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatsTable(
            accRms: accRms,
            currentA: currentA,
            voltageV: voltageV,
          ),
        ),
      ],
    );
  }
}

class _MotorBars extends StatelessWidget {
  final int motorCount;
  final List<int> values;
  final int mincommand;
  final int fullScale;
  final String Function(int v) formatter;

  const _MotorBars({
    required this.motorCount,
    required this.values,
    required this.mincommand,
    required this.fullScale,
    required this.formatter,
  });

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    for (var i = 0; i < motorCount; i++) {
      final v = (i < values.length) ? values[i] : mincommand;
      final normalized = (v - mincommand).clamp(0, fullScale);
      final ratio = normalized / fullScale;
      blocks.add(_BarBlock(label: formatter(v), ratio: ratio));
    }

    // 表头数字和柱子必须放进**同一个**横向滚动容器：
    // 10 路电机时一行需要 10×40=400px，窄窗（手机/半屏）会直接溢出
    // ——用户截图右侧那条 `OVERFLOWED BY 40 PIXELS` 就是这里。
    // 分开滚还会让数字与柱子错位。
    return InavHScroll(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < motorCount; i++)
                Padding(
                  // 与 _BarBlock 的 34 宽 + 右 6 边距对齐。
                  padding: const EdgeInsets.only(right: 6),
                  child: SizedBox(
                    width: 34,
                    child: Text(
                      '${i + 1}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: InavWebColors.textSecondary, fontSize: 11),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(mainAxisSize: MainAxisSize.min, children: blocks),
        ],
      ),
    );
  }
}

class _ServoBars extends StatelessWidget {
  final List<int> values;

  /// 已配置（有非零 rate 混控规则指向）的舵机号（1-based）。
  final Set<int> configured;

  const _ServoBars({required this.values, this.configured = const {}});

  @override
  Widget build(BuildContext context) {
    // 官方 `outputs.js:496-516`：`servoCount` 根柱子，标题按
    // `servoCount - i` 从 16 排到 1；未配置的柱子 `opacity: 0.2`。
    // 之前是固定 16 根、标签 15..0、全亮，编号与官方差 1。
    const maxCount = 16;
    const min = 1000;
    const scale = 1000;

    final bars = <Widget>[];
    for (var idx = maxCount - 1; idx >= 0; idx--) {
      final v = idx < values.length ? values[idx] : min;
      final normalized = (v - min).clamp(0, scale);
      final servoNumber = maxCount - idx; // 16..1
      final dim = configured.isNotEmpty && !configured.contains(servoNumber);
      bars.add(Opacity(
        opacity: dim ? 0.2 : 1.0,
        child: _BarBlock(label: v.toString(), ratio: normalized / scale),
      ));
    }

    // 同样把刻度与柱子放进同一个滚动容器：16 格 × 22 = 352px，
    // 分开滚会出现「拖动柱子、刻度不动」的错位。
    return InavHScroll(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var idx = maxCount - 1; idx >= 0; idx--)
                SizedBox(
                  width: 22,
                  child: Text(
                    '${maxCount - idx}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: AgcType.micro),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final b in bars)
                SizedBox(
                  width: 22,
                  child: b,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarBlock extends StatelessWidget {
  final String label;
  final double ratio; // 0..1

  const _BarBlock({required this.label, required this.ratio});

  @override
  Widget build(BuildContext context) {
    final r = ratio.clamp(0.0, 1.0);
    return Container(
      width: 34,
      height: 120,
      margin: const EdgeInsets.only(right: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      child: Stack(
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: r,
              widthFactor: 1,
              child: Container(color: const Color(0xFF37A8DB)),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(label,
                  style: const TextStyle(
                      color: InavWebColors.textPrimary, fontSize: AgcType.micro)),
            ),
          ),
        ],
      ),
    );
  }
}

class _MotorSliderRow extends StatelessWidget {
  final bool enabled;
  final String label;
  final int min;
  final int max;
  final int value;
  final ValueChanged<int> onChanged;

  const _MotorSliderRow({
    required this.enabled,
    required this.label,
    required this.min,
    required this.max,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
            width: 54,
            child: Text(label,
                style: const TextStyle(
                    color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall))),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: InavWebColors.accent,
              inactiveTrackColor:
                  InavWebColors.panelBorder.withValues(alpha: 0.6),
              thumbColor: InavWebColors.accent,
              overlayColor: InavWebColors.accent.withValues(alpha: 0.12),
              trackHeight: 3,
            ),
            child: Slider(
              min: min.toDouble(),
              max: max.toDouble(),
              value: value.toDouble().clamp(min.toDouble(), max.toDouble()),
              onChanged: enabled ? (v) => onChanged(v.round()) : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatsTable extends StatelessWidget {
  final double accRms;
  final double? currentA;
  final double? voltageV;

  const _StatsTable(
      {required this.accRms, required this.currentA, required this.voltageV});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          _kv(l10n.inavAccelerationNoiseRms,
              accRms.toStringAsFixed(4)),
          _kv(l10n.inavCurrentA,
              currentA == null ? '-' : currentA!.toStringAsFixed(2)),
          _kv(l10n.inavVoltageV,
              voltageV == null ? '-' : voltageV!.toStringAsFixed(2)),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
              child: Text(k,
                  style: const TextStyle(
                      color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall))),
          Text(v,
              style: const TextStyle(
                  color: InavWebColors.textPrimary,
                  fontSize: AgcType.bodySmall,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
