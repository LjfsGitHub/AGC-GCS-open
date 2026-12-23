import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_mixer_models.dart';
import '../../../models/inav/inav_mixer_presets.dart';
import '../../../models/inav/inav_output_mapping.dart';
import '../../../models/inav/inav_outputs_models.dart';
import '../../../providers/inav/mixer_provider.dart';
import '../../../providers/msp_provider.dart';
import '../widgets/inav_logic_condition_select.dart';
import '../widgets/inav_logic_condition_table.dart';
import '../widgets/inav_numeric_cell.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../config/app_theme.dart';
import '../../../services/inav/inav_page_activity.dart';
import '../../../theme/agc_tokens.dart';
import '../../../utils/app_text.dart';

class InavMixerPage extends StatefulWidget {
  const InavMixerPage({super.key, this.activity});

  /// 页面可见性（`InavPageActivity`）。页面在 `IndexedStack` 里常驻，
  /// 混控页的 LC 状态轮询（350ms）只在可见时发请求。
  final InavPageActivity? activity;

  @override
  State<InavMixerPage> createState() => _InavMixerPageState();
}

class _InavMixerPageState extends State<InavMixerPage> {
  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<InavMixerProvider>(
      create: (_) => InavMixerProvider(
        mspProvider: context.read<MspProvider>(),
        activity: widget.activity,
      )..load(),
      child: Consumer<InavMixerProvider>(
        builder: (context, p, _) {
          final mapping = p.outputMapping;
          final mixer = p.mixer;

          return InavWebPage(
            title: AppLocalizations.of(context)!.inavTabMixer,
            actions: [
              InavWebOutlinedButton(
                label: AppLocalizations.of(context)!.inavRefresh,
                icon: Icons.refresh,
                onPressed: (p.isLoading || p.isSaving) ? null : () => p.load(),
              ),
              const SizedBox(width: 8),
              if (p.isLoading || p.isSaving)
                const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: InavWebColors.accent)),
            ],
            scroll: true,
            contentPadding: EdgeInsets.zero,
            bottomBar: InavWebSaveBar(
              enabled: !p.isLoading && !p.isSaving,
              busy: p.isSaving,
              // 官方 `mixer.html:267-271` 用 `configurationButtonSave`。
              label: AppLocalizations.of(context)!.inavSaveAndReboot,
              onSave: () => p.saveAndReboot(),
            ),
            bottomBarInScroll: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (p.error != null) ...[
                  InavWebWarning(text: p.error!),
                  const SizedBox(height: 8),
                ],
                LayoutBuilder(
                  builder: (context, c) {
                    final isNarrow = !InavLayout.fitsTwoColumn(context, c.maxWidth);
                    final left = _PlatformAndTimers(p: p);
                    final right = _PresetAndWizard(p: p);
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
                        Expanded(child: left),
                        const SizedBox(width: 20),
                        Expanded(child: right),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                _OutputMappingTable(
                    mapping: mapping,
                    mixer: mixer,
                    motorRules: p.motorRules,
                    usedServos: p.usedServoIndexes,
                    isMultirotor: p.isMultirotorLike),
                const SizedBox(height: 8),
                _MotorMixerBox(p: p),
                const SizedBox(height: 8),
                _ServoMixerBox(p: p),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PlatformAndTimers extends StatelessWidget {
  final InavMixerProvider p;
  const _PlatformAndTimers({required this.p});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mapping = p.outputMapping;
    final usedTimers = mapping?.getUsedTimerIds() ?? const <int>[];
    // INAV 10.0 新增 PINIO(4)/BEEPER(5) 模式，官方 js/outputMapping.js 定义。
    // 用官方常量表构建，未知值在下面按 timer 逐个兜底。
    final items = [
      (InavOutputMapping.timerOutputModeAuto, l10n.inavTimerAuto),
      (InavOutputMapping.timerOutputModeMotors, l10n.inavTimerMotors),
      (InavOutputMapping.timerOutputModeServos, l10n.inavTimerServos),
      (InavOutputMapping.timerOutputModeLed, 'LED'),
      (InavOutputMapping.timerOutputModePinio, 'PINIO'),
      (InavOutputMapping.timerOutputModeBeeper, 'BEEPER'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InavWebSection(
          title: l10n.inavPlatformConfig,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<int>(
                value: p.selectedPlatformType,
                dropdownColor: AppTheme.dropdownMenuBackground(context),
                decoration: InavWebInputDecorations.outlined(
                    labelText: l10n.inavPlatformType),
                items: [
                  for (final (id, label) in InavMixerPlatforms.list)
                    DropdownMenuItem(value: id, child: Text(label)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  p.selectPlatformType(v);
                },
              ),
              const SizedBox(height: 6),
              if (p.isMultirotorLike) ...[
                Text(l10n.inavMotorDirection,
                    style: const TextStyle(
                        fontSize: AgcType.bodySmall, fontWeight: FontWeight.w600)),
                RadioListTile<bool>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: false,
                  groupValue: p.motorDirectionInverted,
                  title: Text(l10n.inavNormal,
                      style: const TextStyle(fontSize: AgcType.bodySmall)),
                  onChanged: (v) => p.setMotorDirectionInverted(v ?? false),
                ),
                RadioListTile<bool>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: true,
                  groupValue: p.motorDirectionInverted,
                  title: Text(l10n.inavReversed,
                      style: const TextStyle(fontSize: AgcType.bodySmall)),
                  onChanged: (v) => p.setMotorDirectionInverted(v ?? false),
                ),
                const SizedBox(height: 6),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(l10n.inavMixerControlProfileLinking,
                    style: const TextStyle(fontSize: AgcType.bodySmall)),
                value: p.mixerControlProfileLinking,
                activeColor: InavWebColors.accent,
                onChanged: p.setMixerControlProfileLinking,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InavWebSection(
          title: l10n.inavTimerOutputs,
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: usedTimers.isEmpty
                ? Text(l10n.inavTimerOutputsNotRead,
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall))
                : Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final timerId in usedTimers)
                        Container(
                          width: 240,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Color(
                                    mapping!.timerColorArgbForTimerId(timerId))
                                .withValues(alpha: 0.85),
                            border:
                                Border.all(color: InavWebColors.panelBorder),
                          ),
                          child: DropdownButtonFormField<int>(
                            value: p.overrideOf(timerId),
                            dropdownColor:
                                AppTheme.dropdownMenuBackground(context),
                            decoration: InavWebInputDecorations.outlined(
                                labelText:
                                    l10n.inavTimerLabel('${timerId + 1}')),
                            items: [
                              for (final (value, label) in items)
                                DropdownMenuItem(
                                    value: value, child: Text(label)),
                              // 固件回传了本版 App 不认识的模式（未来新版本）：
                              // 追加兜底项，否则 Debug 下 value 不在 items 中会断言崩溃，
                              // Release 下显示为空白且无法改回。
                              if (!InavOutputMapping.knownTimerOutputModes
                                  .contains(p.overrideOf(timerId)))
                                DropdownMenuItem(
                                    value: p.overrideOf(timerId),
                                    child: Text('模式 ${p.overrideOf(timerId)}')),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              p.setOverride(timerId, v);
                            },
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _PresetAndWizard extends StatelessWidget {
  final InavMixerProvider p;
  const _PresetAndWizard({required this.p});

  String _previewAsset(
      {required InavMixerPreset? preset,
      required bool reversed,
      required bool isMultirotor}) {
    final image = preset?.image ?? 'custom';
    if (image == 'custom') return 'assets/inav/motor_order/custom.svg';
    final suffix = reversed && isMultirotor ? '${image}_reverse' : image;
    return 'assets/inav/motor_order/$suffix.svg';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final preset = p.selectedPreset;
    final loaded = p.loadedPresetId == null
        ? null
        : InavMixerPresets.byId(p.loadedPresetId!);
    final showNeedUpdate =
        p.selectedPlatformType == InavMixerPlatforms.airplane &&
            p.loadedPresetId != null &&
            p.selectedPresetId != p.loadedPresetId;
    final showRefresh =
        loaded != null && loaded.platformType == InavMixerPlatforms.airplane;

    final preview = _previewAsset(
        preset: preset,
        reversed: p.motorDirectionInverted,
        isMultirotor: p.isMultirotorLike);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InavWebSection(
          title: l10n.inavMixerPreset,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 175,
                    height: 175,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEEEEE),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: InavWebColors.panelBorder),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: SvgPicture.asset(preview, fit: BoxFit.contain),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: p.selectedPresetId,
                      // 官方是 `<select id="mixer-preset">`：宽度跟着容器走、超出部分省略。
                      // 不开 isExpanded 时 Flutter 按最长选项的固有宽度排版，
                      // 手机 390 下（预览图占 175 + 间距）会横向溢出 47px。
                      isExpanded: true,
                      dropdownColor: AppTheme.dropdownMenuBackground(context),
                      decoration: InavWebInputDecorations.outlined(
                          labelText: l10n.inavPreset),
                      items: [
                        for (final m in p.availablePresets)
                          DropdownMenuItem(
                            value: m.id,
                            child: Text(m.name, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        p.selectPresetId(v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (showNeedUpdate)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(l10n.inavMixerNotLoaded,
                      style: const TextStyle(
                          color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall)),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _DangerButton(
                    label: l10n.inavLoadAndApply,
                    onPressed: p.isSaving
                        ? null
                        : () => _showApplyPresetModal(context, p),
                  ),
                  InavWebOutlinedButton(
                    label: l10n.inavLoad,
                    icon: Icons.download,
                    onPressed: p.isSaving ? null : () => p.loadPresetRules(),
                  ),
                  if (showRefresh)
                    InavWebOutlinedButton(
                      label: l10n.inavRefresh,
                      icon: Icons.refresh,
                      onPressed:
                          p.isSaving ? null : () => p.refreshCurrentRules(),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // 官方 `tabs/mixer.js:929-930`：向导显隐只由 preset.image 是否在
        // WIZARD_MOTOR_POSITIONS（9 机型）决定，不再是 Quad X 专属。
        if (p.isWizardSupported)
          InavWebSection(
            title: l10n.inavMixerWizard,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _GreenButton(
                label: l10n.inavMixerWizard,
                onPressed:
                    p.isSaving ? null : () => _showWizardModal(context, p),
              ),
            ),
          ),
      ],
    );
  }

  static Future<void> _showApplyPresetModal(
      BuildContext context, InavMixerProvider p) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: Text(l10n.inavApplyPresetTitle,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: Text(
            l10n.inavApplyPresetContent,
            style: const TextStyle(fontSize: 13, height: 1.35),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.inavCancel)),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.inavSaveAndReboot),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    p.loadPresetRules();
    await p.saveAndReboot();
  }

  static Future<void> _showWizardModal(
      BuildContext context, InavMixerProvider p) async {
    if (!p.isWizardSupported) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return _WizardDialog(p: p);
      },
    );
  }
}

class _OutputMappingTable extends StatelessWidget {
  final InavOutputMapping? mapping;
  final InavMixerConfigV2? mixer;
  final List<InavMotorMixRule> motorRules;

  /// 已被混控规则实际用到的舵机号（升序去重），来自
  /// `InavMixerProvider.usedServoIndexes`，口径见 `js/servoMixerRuleCollection.js:121-129`。
  final List<int> usedServos;
  final bool isMultirotor;

  const _OutputMappingTable({
    required this.mapping,
    required this.mixer,
    required this.motorRules,
    required this.usedServos,
    required this.isMultirotor,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final m = mapping;
    if (m == null) {
      return InavWebSection(
        title: l10n.inavMappingTable,
        child: Text(l10n.inavOutputMappingNotLoaded,
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall)),
      );
    }

    final motors = mixer?.numberOfMotors ?? motorRules.length;
    final outputMap = m.buildOutputTable(
        isMultirotor: isMultirotor,
        motors: motors <= 0 ? motorRules.length : motors,
        servos: usedServos);
    final outCount = m.outputCount;

    return InavWebSection(
      title: l10n.inavMappingTable,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(builder: (context, c) {
        // 官方是「输出号 + 每个输出一列」的横向表。8 路输出在手机宽度下每列
        // 只剩 30~40px，功能名（MOTOR 1 / SERVO 12）会被挤成竖排。
        // 窄屏改成一行一个输出：左边定时器色块，右边功能名。
        if (c.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < outCount; i++)
                Container(
                  decoration: const BoxDecoration(
                    border: Border(
                        bottom: BorderSide(color: Color(0xFFD7D7D7))),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 96,
                        height: 34,
                        color: Color(m.outputTimerColorArgb(i)),
                        alignment: Alignment.center,
                        child: Text(
                          l10n.inavOutputTimerLabel(
                            '${i + 1}',
                            m.isLedPin(i) ? '/LED' : '',
                            '${(m.timerIdForOutput(i) ?? 0) + 1}',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.black,
                              fontSize: AgcType.bodySmall,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                      Expanded(
                        child: Container(
                          height: 34,
                          color: const Color(0xFFEBE7E7),
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            i < outputMap.length ? outputMap[i] : '-',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.black, fontSize: AgcType.bodySmall),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        }
        return Table(
        // 官方 `renderOutputTable()` 把每个 td 宽度设成 `100 / (outputCount + 1) %`
        // （`tabs/mixer.js:102`），即首列与各输出列等宽。
        defaultColumnWidth: const FlexColumnWidth(),
        border: const TableBorder(
          horizontalInside: BorderSide(color: Color(0xFFD7D7D7)),
          verticalInside: BorderSide(color: Color(0xFFD7D7D7)),
          top: BorderSide(color: Color(0xFFD7D7D7)),
          bottom: BorderSide(color: Color(0xFFD7D7D7)),
          left: BorderSide(color: Color(0xFFD7D7D7)),
          right: BorderSide(color: Color(0xFFD7D7D7)),
        ),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              _mapHeaderCell(l10n.inavPidOutput),
              for (var i = 0; i < outCount; i++)
                _mapOutputCell(
                  bg: Color(m.outputTimerColorArgb(i)),
                  text: l10n.inavOutputTimerLabel(
                    '${i + 1}',
                    m.isLedPin(i) ? '/LED' : '',
                    '${(m.timerIdForOutput(i) ?? 0) + 1}',
                  ),
                ),
            ],
          ),
          TableRow(
            children: [
              _mapHeaderCell(l10n.inavFunction),
              for (var i = 0; i < outCount; i++)
                _mapFuncCell(i < outputMap.length ? outputMap[i] : '-'),
            ],
          ),
        ],
        );
      }),
    );
  }

  static Widget _mapHeaderCell(String text) {
    return Container(
      height: 36,
      color: const Color(0xFF828885),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Text(text,
          style: const TextStyle(
              color: Colors.white, fontSize: AgcType.bodySmall, fontWeight: FontWeight.w700)),
    );
  }

  static Widget _mapOutputCell({required Color bg, required String text}) {
    return Container(
      height: 36,
      color: bg,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(text,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              color: Colors.black, fontSize: AgcType.bodySmall, fontWeight: FontWeight.w700)),
    );
  }

  static Widget _mapFuncCell(String text) {
    return Container(
      height: 36,
      color: const Color(0xFFEBE7E7),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(text,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.black, fontSize: AgcType.bodySmall)),
    );
  }
}

class _MotorMixerBox extends StatelessWidget {
  final InavMixerProvider p;
  const _MotorMixerBox({required this.p});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rules = p.motorRules;
    return InavWebSection(
      title: l10n.inavMotorMixer,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _MixerTable(
            header: [
              l10n.inavMotor,
              l10n.inavThrottle,
              l10n.inavRoll,
              l10n.inavPitch,
              l10n.inavYaw,
              ''
            ],
            rows: [
              for (var i = 0; i < rules.length; i++)
                _MixerRow(
                  cells: [
                    _tableCenterText('${i + 1}'),
                    // 官方 `tabs/mixer.js:512-546`：throttle `step=0.001 min=-2 max=2`，
                    // >1 或 <0 时输入框底色涂成 orange 并在下方显示警告。
                    InavNumericCell(
                      value: rules[i].throttle,
                      min: -2,
                      max: 2,
                      decimals: 3,
                      background: rules[i].throttle > 1.0 || rules[i].throttle < 0.0
                          ? const Color(0xFFFFA500)
                          : null,
                      onChanged: (v) =>
                          p.updateMotorRule(i, rules[i].copyWith(throttle: v)),
                    ),
                    InavNumericCell(
                        value: rules[i].roll,
                        min: -2,
                        max: 2,
                        decimals: 3,
                        onChanged: (v) =>
                            p.updateMotorRule(i, rules[i].copyWith(roll: v))),
                    InavNumericCell(
                        value: rules[i].pitch,
                        min: -2,
                        max: 2,
                        decimals: 3,
                        onChanged: (v) =>
                            p.updateMotorRule(i, rules[i].copyWith(pitch: v))),
                    InavNumericCell(
                        value: rules[i].yaw,
                        min: -2,
                        max: 2,
                        decimals: 3,
                        onChanged: (v) =>
                            p.updateMotorRule(i, rules[i].copyWith(yaw: v))),
                    _IconAction(
                      icon: Icons.delete,
                      onPressed: () => p.deleteMotorRule(i),
                    ),
                  ],
                  warningCellIndex: 1,
                  warningText:
                      (rules[i].throttle > 1.0 || rules[i].throttle < 0.0)
                          ? l10n.inavThrottleRangeWarning
                          : null,
                ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: _GreenButton(
                label: l10n.inavAdd,
                onPressed: p.canAddMotorRule ? () => p.addMotorRule() : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServoMixerBox extends StatelessWidget {
  final InavMixerProvider p;
  const _ServoMixerBox({required this.p});

  static int _fixedValueFromWeight(int weight) {
    // INAV: (weight + 100) * 1000 / 200 + 1000
    return ((weight + 100) * 1000 / 200 + 1000).round();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rules = p.servoRules;
    final showFixed = rules.any((r) => r.input == 29);

    final header = <String>[
      l10n.inavServo,
      l10n.inavInput,
      if (showFixed) l10n.inavFixedValue,
      l10n.inavWeight,
      l10n.inavSpeed,
      l10n.inavActive,
      ''
    ];

    return InavWebSection(
      title: l10n.inavServoMixer,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _MixerTable(
            header: header,
            rows: [
              for (var i = 0; i < rules.length; i++)
                _MixerRow(
                  cells: [
                    InavNumericCell(
                      value: rules[i].target.toDouble(),
                      min: 0,
                      max: 15,
                      onChanged: (v) => p.updateServoRule(
                          i, rules[i].copyWith(target: v.round())),
                    ),
                    _ServoInputSelect(
                      hasFlaps: (p.selectedPreset?.hasFlaps ?? false),
                      value: rules[i].input,
                      onChanged: (v) =>
                          p.updateServoRule(i, rules[i].copyWith(input: v)),
                    ),
                    if (showFixed)
                      _FixedValueField(
                        visible: rules[i].input == 29,
                        value: _fixedValueFromWeight(rules[i].rate),
                      ),
                    InavNumericCell(
                      value: rules[i].rate.toDouble(),
                      // 官方先把 min/max 写成 -125/125，渲染完又统一改成 -1000/1000
                      // （`tabs/mixer.js:344-352` + `:400-403`）。
                      min: -1000,
                      max: 1000,
                      onChanged: (v) => p.updateServoRule(
                          i, rules[i].copyWith(rate: v.round())),
                    ),
                    InavNumericCell(
                      value: rules[i].speed.toDouble(),
                      min: 0,
                      max: 255,
                      onChanged: (v) => p.updateServoRule(
                          i, rules[i].copyWith(speed: v.round())),
                    ),
                    // 官方这一列是逻辑条件下拉（`GUI.renderLogicConditionSelect`，
                    // `js/gui.js:345-373`）：Always(-1) + 已启用的 LC，
                    // 且当前值即使未启用也要出现（选项文字置灰 `#AAA`，`main.css:2226`）。
                    InavLogicConditionSelect(
                      value: rules[i].conditionId,
                      conditions: p.logicConditions,
                      onChanged: (v) => p.updateServoRule(
                          i, rules[i].copyWith(conditionId: v)),
                    ),
                    _IconAction(
                      icon: Icons.delete,
                      onPressed: () => p.deleteServoRule(i),
                    ),
                  ],
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                InavWebOutlinedButton(
                  label: AppLocalizations.of(context)!.inavLogicConditions,
                  icon: Icons.rule,
                  onPressed: () async {
                    await showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (context) => _LogicConditionsDialog(p: p),
                    );
                  },
                ),
                const Spacer(),
                _GreenButton(
                  label: l10n.inavAdd,
                  onPressed: p.canAddServoRule ? () => p.addServoRule() : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MixerTable extends StatelessWidget {
  final List<String> header;
  final List<_MixerRow> rows;

  const _MixerTable({required this.header, required this.rows});

  /// 表格最小可用宽度：舵机表 7 列（含 `_ServoInputSelect` 150 + `_LogicConditionSelect`
  /// 150）在手机 390 宽下必须横向滚动，否则列宽被挤成几十像素、数字框里的值看不见。
  static const double _minWidth = 660;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth.isFinite && c.maxWidth > _minWidth
            ? c.maxWidth
            : _minWidth;
        return InavHScroll(
          child: SizedBox(width: w, child: _buildTable()),
        );
      },
    );
  }

  Widget _buildTable() {
    return Table(
      border: const TableBorder(
        horizontalInside: BorderSide(color: Color(0xFFE4E4E4)),
        verticalInside: BorderSide(color: Color(0xFFE4E4E4)),
        top: BorderSide(color: Color(0xFFE4E4E4)),
        bottom: BorderSide(color: Color(0xFFE4E4E4)),
        left: BorderSide(color: Color(0xFFE4E4E4)),
        right: BorderSide(color: Color(0xFFE4E4E4)),
      ),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            for (final h in header)
              Container(
                height: 36,
                color: const Color(0xFF828885),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(h,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w600)),
              ),
          ],
        ),
        for (var r = 0; r < rows.length; r++)
          rows[r].toTableRow(even: r.isEven),
      ],
    );
  }
}

class _MixerRow {
  final List<Widget> cells;
  final String? warningText;

  /// 警告文字挂在第几列的输入框下方（官方油门警告就在 throttle 单元格里，
  /// `tabs/mixer.js:512-520`）。
  final int warningCellIndex;

  _MixerRow(
      {required this.cells, this.warningText, this.warningCellIndex = 0});

  TableRow toTableRow({required bool even}) {
    final bg = even ? const Color(0xFFFFFFFF) : const Color(0xFFEBE7E7);
    return TableRow(
      children: [
        for (var i = 0; i < cells.length; i++)
          Container(
            color: bg,
            constraints:
                BoxConstraints(minHeight: warningText == null ? 48 : 56),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                cells[i],
                if (warningText != null && i == warningCellIndex)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(warningText!,
                        style: const TextStyle(
                            color: Colors.deepOrange, fontSize: AgcType.micro)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

Widget _tableCenterText(String text) => Text(text,
    textAlign: TextAlign.center, style: const TextStyle(fontSize: AgcType.bodySmall));

class _FixedValueField extends StatelessWidget {
  final bool visible;
  final int value;
  const _FixedValueField({required this.visible, required this.value});

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox(width: 80);
    return SizedBox(
      width: 80,
      child: TextFormField(
        // 官方 `mapServoWeightToFixedValue()`（`tabs/mixer.js:435-437`）会随着
        // weight 改动同步刷新这一格的显示值；`initialValue` 只在首次建树时生效，
        // 所以 key 必须跟着值走，否则改 weight 后这里显示的还是旧值。
        key: ValueKey('servo-fixed-$value'),
        enabled: false,
        initialValue: value.toString(),
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.zero,
              borderSide: BorderSide(color: InavWebColors.panelBorder)),
        ),
      ),
    );
  }
}

class _ServoInputSelect extends StatelessWidget {
  final bool hasFlaps;
  final int value;
  final ValueChanged<int> onChanged;

  const _ServoInputSelect(
      {required this.hasFlaps, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final items = <int, String>{};
    for (var i = 0; i < inavServoMixInputNames.length; i++) {
      if (!hasFlaps && i == 14) continue; // hide Flaperon Mode when no flaps
      items[i] = inavServoMixInputNames[i];
    }
    return SizedBox(
      width: 160,
      child: DropdownButtonFormField<int>(
        value: items.containsKey(value) ? value : 0,
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        isExpanded: true,
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.zero,
              borderSide: BorderSide(color: InavWebColors.panelBorder)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.zero,
              borderSide: BorderSide(color: InavWebColors.panelBorder)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.zero,
              borderSide: BorderSide(color: InavWebColors.accent)),
        ),
        items: [
          for (final e in items.entries)
            DropdownMenuItem(
                value: e.key,
                child: Text(e.value, overflow: TextOverflow.ellipsis)),
        ],
        selectedItemBuilder: (context) => [
          for (final e in items.entries)
            Text(e.value, overflow: TextOverflow.ellipsis),
        ],
        onChanged: (v) => onChanged(v ?? 0),
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  const _IconAction({required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 18, color: const Color(0xFFE60000)),
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    );
  }
}

class _DangerButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _DangerButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: onPressed == null
              ? const Color(0xFFE60000).withValues(alpha: 0.5)
              : const Color(0xFFE60000),
          border: Border.all(color: InavWebColors.panelBorder),
        ),
        alignment: Alignment.center,
        child: Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _GreenButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _GreenButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: onPressed == null
              ? const Color(0xFF2E7D32).withValues(alpha: 0.5)
              : const Color(0xFF2E7D32),
          border: Border.all(color: InavWebColors.panelBorder),
        ),
        alignment: Alignment.center,
        child: Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _WizardDialog extends StatefulWidget {
  final InavMixerProvider p;
  const _WizardDialog({required this.p});

  @override
  State<_WizardDialog> createState() => _WizardDialogState();
}

class _WizardDialogState extends State<_WizardDialog> {
  /// `mapping[motorIndex] = positionIndex`，官方 `wizardState.motorPositions`
  /// （`tabs/mixer.js:635`）。长度随 preset 机型变化：3/4/6/8。
  late final int _motorCount;
  late final List<int?> _positions;
  int _currentMotor = 0;
  bool _active = false;
  bool _complete = false;
  bool _applying = false;

  @override
  void initState() {
    super.initState();
    _motorCount =
        InavMixerWizard.positionsFor(widget.p.selectedPreset?.image).length;
    _positions = List<int?>.filled(_motorCount, null);
    // 官方 `mixer.js:800-812`：向导开始前关掉 DShot 蜂鸣，退出时恢复，
    // 否则每帧 `MSP_SET_MOTOR` 都会让电调叫，干扰听电机转向。
    unawaited(widget.p.enterWizardMode());
  }

  @override
  void dispose() {
    // 弹窗被任何方式关闭都要停电机，不能让 MSP_SET_MOTOR 脉冲漏在飞控上。
    widget.p.cancelWizardPulse();
    unawaited(widget.p.exitWizardMode());
    super.dispose();
  }

  Future<void> _start() async {
    if (_active || _motorCount == 0) return;
    setState(() {
      _active = true;
      _complete = false;
      _currentMotor = 0;
      _positions.fillRange(0, _positions.length, null);
    });
    await widget.p.startWizardPulse(0);
  }

  Future<void> _onPositionTapped(int positionIndex) async {
    if (!_active || _positions.contains(positionIndex)) return;
    widget.p.cancelWizardPulse();
    setState(() {
      _positions[_currentMotor] = positionIndex;
      if (_currentMotor + 1 >= _motorCount) {
        _active = false;
        _complete = true;
      } else {
        _currentMotor++;
      }
    });
    if (_active) await widget.p.startWizardPulse(_currentMotor);
  }

  void _stop() {
    widget.p.cancelWizardPulse();
    if (mounted) setState(() => _active = false);
  }

  void _close() {
    widget.p.cancelWizardPulse();
    Navigator.of(context).pop();
  }

  Future<void> _apply() async {
    if (!_complete || _applying) return;
    setState(() => _applying = true);
    widget.p
        .applyWizardMapping(List<int>.from(_positions.whereType<int>()));
    // 官方 `tabs/mixer.js:831-843`：应用映射后直接 saveAndReboot()。
    Navigator.of(context).pop();
    await widget.p.saveAndReboot();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final preset = widget.p.selectedPreset;
    final positions = InavMixerWizard.positionsFor(preset?.image);
    final image = preset?.image ?? 'custom';
    final suffix = widget.p.motorDirectionInverted && widget.p.isMultirotorLike
        ? '${image}_reverse'
        : image;
    final preview = 'assets/inav/motor_order/$suffix.svg';

    String statusText() {
      if (_complete) return AppText.tr('电机定位完成，可应用并保存重启。', 'Motors identified. Apply and save/reboot.');
      if (_active) {
        return AppText.tr('正在定位第 ${_currentMotor + 1} 个电机，点击它对应的位置。',
            'Locating motor ${_currentMotor + 1}. Tap the position it spins at.');
      }
      return AppText.tr('先取下桨叶并固定机体，再开始定位；点击「开始」后电机会短暂转动。',
          'Remove propellers and secure the craft first. Motors will spin briefly after you tap Start.');
    }

    return AlertDialog(
      title: Text(l10n.inavMixerWizard,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(statusText(),
                  style: TextStyle(
                      fontSize: AgcType.bodySmall,
                      height: 1.35,
                      color: _active ? AgcStatus.danger : null)),
              const SizedBox(height: 8),
              if (_motorCount == 0)
                Text(AppText.tr('当前机型不支持电机定位向导。',
                    'Motor wizard is not available for this preset.'),
                    style: const TextStyle(
                        fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary))
              else ...[
                Center(
                  child: SizedBox(
                    width: 200,
                    height: 200,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: SvgPicture.asset(preview, fit: BoxFit.contain),
                        ),
                        for (var i = 0; i < positions.length; i++)
                          Positioned(
                            key: ValueKey('wizard-pos-$i'),
                            left: positions[i].x - 18,
                            top: positions[i].y - 18,
                            child: _wizardPositionButton(i),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (var m = 0; m < _motorCount; m++)
                      Text(
                        '${AppText.tr('电机', 'Motor')} ${m + 1}: '
                        '${_positions[m] == null ? AppText.tr('待定位', 'pending') : '${AppText.tr('位置', 'Pos')} ${_positions[m]! + 1}'}',
                        style: const TextStyle(
                            fontSize: 11, color: InavWebColors.textSecondary),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _close, child: Text(l10n.inavClose)),
        if (_active)
          TextButton(
            onPressed: _stop,
            child: Text(AppText.tr('停止并复位电机', 'Stop & reset motors')),
          ),
        if (!_active && !_complete && _motorCount > 0)
          TextButton(
            onPressed: _applying ? null : _start,
            child: Text(AppText.tr('开始定位（会转动电机）', 'Start (motors will spin)')),
          ),
        if (_complete)
          TextButton(
            onPressed: _applying ? null : _apply,
            child: Text(AppText.tr('应用并保存重启', 'Apply & save/reboot')),
          ),
      ],
    );
  }

  /// 官方 `buildPositionButtons()`（`mixer.js:683-696`）：36×36 按钮，
  /// 绝对定位在 SVG 坐标 (x-18, y-18)，已分配的显示电机序号。
  Widget _wizardPositionButton(int positionIndex) {
    final assignedMotor = _positions.indexOf(positionIndex);
    final assigned = assignedMotor >= 0;
    final waiting = _active && !assigned;
    return SizedBox(
      width: 36,
      height: 36,
      child: InkWell(
        key: ValueKey('wizard-pos-btn-$positionIndex'),
        onTap: waiting ? () => _onPositionTapped(positionIndex) : null,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: assigned
                ? const Color(0xFF2E7D32).withValues(alpha: 0.85)
                : waiting
                    ? const Color(0xFF2E7D32).withValues(alpha: 0.25)
                    : Colors.transparent,
            border: Border.all(
                color: assigned || waiting
                    ? const Color(0xFF2E7D32)
                    : InavWebColors.panelBorder),
            borderRadius: BorderRadius.circular(AgcRadius.xs),
          ),
          child: Text(assigned ? '${assignedMotor + 1}' : '',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: AgcType.bodySmall,
                  fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}

class _LogicConditionsDialog extends StatefulWidget {
  final InavMixerProvider p;
  const _LogicConditionsDialog({required this.p});

  @override
  State<_LogicConditionsDialog> createState() => _LogicConditionsDialogState();
}

class _LogicConditionsDialogState extends State<_LogicConditionsDialog> {
  bool _busy = false;
  late final List<InavLogicCondition> _local =
      List<InavLogicCondition>.from(widget.p.logicConditions);

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                Text(AppLocalizations.of(context)!.inavLogicConditions,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700)),
                const Spacer(),
                if (_busy)
                  const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: InavWebColors.accent)),
              ],
            ),
          ),
          Container(height: 2, color: InavWebColors.accent),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              // 官方混控页的 LC 弹窗与编程页是**同一张表**（`tabs/mixer.html:179-194`
              // 的 `.logic__table`，列与控件都由 `js/logicCondition.js` 生成），
              // 状态列由 350ms 轮询喂（`mixer.js:1062` + `:1085-1090`）。
              // 状态值走 provider 通知，故用 `ListenableBuilder` 包一层，
              // 否则 `_local` 快照不会随轮询重建。
              child: ListenableBuilder(
                listenable: widget.p,
                builder: (context, _) => InavLogicConditionTable(
                  conditions: _local,
                  valueAt: widget.p.lcValueAt,
                  onUpdate: (idx, cond) {
                    _local[idx] = cond;
                    widget.p.updateLogicCondition(idx, cond);
                  },
                ),
              ),
            ),
          ),
          Container(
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
                  label: AppLocalizations.of(context)!.inavSave,
                  icon: Icons.save,
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          try {
                            await widget.p.saveLogicConditionsOnly();
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                ),
                const SizedBox(width: 8),
                InavWebOutlinedButton(
                  label: AppLocalizations.of(context)!.inavClose,
                  icon: Icons.close,
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

