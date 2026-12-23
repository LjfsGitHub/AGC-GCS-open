import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_failsafe_config.dart';
import '../../../providers/inav/failsafe_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../widgets/inav_settings_table.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../config/app_theme.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

String _fsText(BuildContext context, {required String zh, required String en}) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

class InavFailsafePage extends StatefulWidget {
  const InavFailsafePage({super.key});

  @override
  State<InavFailsafePage> createState() => _InavFailsafePageState();
}

class _InavFailsafePageState extends State<InavFailsafePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.read<InavFailsafeProvider>().load());
  }

  @override
  Widget build(BuildContext context) {
    final cap = context.watch<InavCapabilitiesProvider>().stateOf('failsafe');
    final readOnly = cap.isReadOnly;

    return Consumer<InavFailsafeProvider>(
      builder: (context, p, _) {
        final cfg = p.config;
        if (p.isLoading && cfg == null) {
          return const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: InavWebColors.accent));
        }
        if (cfg == null) {
          return Center(
              child: Text(p.error ?? AppLocalizations.of(context)!.inavNoData,
                  style: const TextStyle(color: InavWebColors.warningText)));
        }

        return InavWebPage(
          title: AppLocalizations.of(context)!.inavTabFailsafe,
          actions: [
            InavWebOutlinedButton(
              label: AppLocalizations.of(context)!.inavRefresh,
              icon: Icons.refresh,
              onPressed: p.isLoading ? null : () => p.load(),
            ),
            const SizedBox(width: 10),
            Text(
              p.isDirty
                  ? AppLocalizations.of(context)!.inavUnsavedChanges
                  : AppLocalizations.of(context)!.inavSynchronized,
              style: TextStyle(
                color: p.isDirty
                    ? InavWebColors.warningText
                    : InavWebColors.textSecondary,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ],
          scroll: false,
          contentPadding: EdgeInsets.zero,
          bottomBar: InavWebSaveBar(
            enabled: !readOnly && !p.isLoading,
            busy: p.isLoading,
            // 官方 `failsafe.html:73` 用 `configurationButtonSave`。
            label: AppLocalizations.of(context)!.inavSaveAndReboot,
            onSave: () => p.save(reboot: true),
          ),
          bottomBarInScroll: true,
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
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InavWebSection(
                        title: AppLocalizations.of(context)!
                            .inavFailsafeStage2Title,
                        child: _Stage2Box(
                          cfg: cfg,
                          readOnly: readOnly,
                          loadEpoch: p.loadEpoch,
                          onChanged: (nc) => p.update(nc),
                        ),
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
}

class _Stage2Box extends StatefulWidget {
  final InavFailsafeConfig cfg;
  final bool readOnly;
  final int loadEpoch;
  final ValueChanged<InavFailsafeConfig> onChanged;

  const _Stage2Box({
    required this.cfg,
    required this.readOnly,
    required this.loadEpoch,
    required this.onChanged,
  });

  @override
  State<_Stage2Box> createState() => _Stage2BoxState();
}

class _Stage2BoxState extends State<_Stage2Box> {
  bool? _useMinDistanceOverride;

  bool get _useMinDistance {
    return _useMinDistanceOverride ?? (widget.cfg.failsafeMinDistance > 0);
  }

  @override
  void didUpdateWidget(covariant _Stage2Box oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loadEpoch != widget.loadEpoch) {
      _useMinDistanceOverride = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.cfg;
    final readOnly = widget.readOnly;

    final throttleEnabled = !readOnly &&
        cfg.failsafeProcedure != 1; // align INAV: only DROP disables fields

    // 图示与 INAV 源码一致：来自 D:\inav-configurator-master\images\icons\cf_failsafe_procedure*.svg
    // 1=DROP, 0=LAND, 2=RTH(procedure4), 3=NOTHING(无图，与 INAV pro5 一致)
    const procedureAssets = {
      1: 'assets/inav/icons/cf_failsafe_procedure1.svg',
      0: 'assets/inav/icons/cf_failsafe_procedure2.svg',
      2: 'assets/inav/icons/cf_failsafe_procedure4.svg',
      3: null, // NOTHING: INAV 无图示
    };

    Widget radioWithImage(int v, String label) {
      final asset = procedureAssets[v];
      return Container(
        margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFEDEDED),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Radio<int>(
                value: v,
                groupValue: cfg.failsafeProcedure,
                onChanged: readOnly
                    ? null
                    : (nv) => widget
                        .onChanged(cfg.copyWith(failsafeProcedure: nv ?? v)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              // 窄屏（326px 真实手机内容宽）+ 英文长文案时，Radio 约 40px、
              // 右侧图示固定 120px，未收缩的 Text 会把 Row 挤出屏幕。
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: 13)),
              ),
              const Spacer(),
              if (asset != null)
                SizedBox(
                  width: 120,
                  height: 48,
                  child: SvgPicture.asset(asset, fit: BoxFit.contain),
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 官方 tabs/failsafe.html:10 data-unit="dsec" min=0 max=200 + helpicon(:12)。
        _FsNumberField(
          fieldKey: 'failsafeDelay-${widget.loadEpoch}',
          label: AppLocalizations.of(context)!.inavFailsafeDelay,
          value: cfg.failsafeDelay,
          unit: 'dsec',
          min: 0,
          max: 200,
          enabled: !readOnly,
          help: AppText.tr('第一阶段等待恢复时间',
              'Time for stage 1 to wait for recovery'),
          onChanged: (n) => widget.onChanged(cfg.copyWith(failsafeDelay: n)),
        ),
        const SizedBox(height: 6),
        Text(_fsText(context, zh: AppText.tr('二阶段失控保护动作', 'Stage-2 failsafe action'), en: 'Stage 2 failsafe action'),
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall)),
        const SizedBox(height: 6),
        radioWithImage(1, _fsText(context, zh: AppText.tr('坠落（DROP）', 'Drop (DROP)'), en: 'DROP')),
        radioWithImage(0, _fsText(context, zh: AppText.tr('降落（LAND）', 'Land (LAND)'), en: 'LAND')),
        Padding(
          padding: const EdgeInsets.only(left: 28, bottom: 6),
          child: Column(
            children: [
              // 官方 failsafe.html:27 data-unit="us" min=0 max=2000。
              _FsNumberField(
                fieldKey: 'failsafeThrottle-${widget.loadEpoch}',
                label: AppLocalizations.of(context)!.inavFailsafeThrottle,
                value: cfg.failsafeThrottle,
                unit: 'us',
                min: 0,
                max: 2000,
                enabled: throttleEnabled,
                onChanged: (n) =>
                    widget.onChanged(cfg.copyWith(failsafeThrottle: n)),
              ),
              const SizedBox(height: 6),
              // 官方 failsafe.html:31 data-unit="dsec" min=0 max=200 + helpicon(:33)。
              _FsNumberField(
                fieldKey: 'failsafeOffDelay-${widget.loadEpoch}',
                label: AppLocalizations.of(context)!.inavFailsafeOffDelay,
                value: cfg.failsafeOffDelay,
                unit: 'dsec',
                min: 0,
                max: 200,
                enabled: throttleEnabled,
                help: AppText.tr('处于降落模式时直到关闭电机并且飞行器上锁',
                    'Time to stay in landing mode until the motors are turned off and the craft is disarmed'),
                onChanged: (n) =>
                    widget.onChanged(cfg.copyWith(failsafeOffDelay: n)),
              ),
            ],
          ),
        ),
        radioWithImage(2, _fsText(context, zh: AppText.tr('返航（RTH）', 'Return (RTH)'), en: 'RTH')),
        radioWithImage(3, _fsText(context, zh: AppText.tr('不动作（NOTHING）', 'Nothing (NOTHING)'), en: 'NOTHING')),
        const SizedBox(height: 6),
        Row(
          children: [
            Checkbox(
              value: _useMinDistance,
              onChanged: readOnly
                  ? null
                  : (v) {
                      final checked = v ?? false;
                      setState(() => _useMinDistanceOverride = checked);
                      if (!checked) {
                        // Align INAV: uncheck -> set distance=0 and hide.
                        widget.onChanged(cfg.copyWith(failsafeMinDistance: 0));
                      }
                    },
            ),
            Expanded(
              child: Text(AppLocalizations.of(context)!.inavMinDistanceLimit,
                  style: const TextStyle(
                      color: InavWebColors.textSecondary, fontSize: 13)),
            ),
            // 官方 failsafe.html:54 的 helpicon（failsafeUseMinimumDistanceHelp）。
            InavSettingHelp(
              message: AppText.tr(
                '如果您需要在飞行器靠近起飞点时有备用的失控保护程序则设置此选项，例如飞行器因着陆造成机翼脱落时，或者当飞行器不再需要一般的RTH失控保护程序时',
                'Set this option if you need an alternate failsafe behavior when the craft is close to Home. For example the author of the feature has a plane that failsafes when the wings detach on landing, when the RTH failsafe behavior normally desired in flight is no longer wanted or needed.',
              ),
            ),
          ],
        ),
        if (_useMinDistance) ...[
          const SizedBox(height: 8),
          // 官方 failsafe.html:58 data-unit="cm" min=0 max=65000 + helpicon(:60)。
          _FsNumberField(
            fieldKey: 'failsafeMinDistance-${widget.loadEpoch}',
            label: AppLocalizations.of(context)!.inavMinDistanceCm,
            value: cfg.failsafeMinDistance,
            unit: 'cm',
            min: 0,
            max: 65000,
            enabled: !readOnly,
            help: AppText.tr(
              '距离起飞地点介于0~最小距离之间时会使用备用失控保护程序。例如设置2000(20米)且飞行器距离起飞地点13米处，此时会使用最小距离失控保护程序；当距离为25米处则会使用一般的失控保护程序；设置0则一律使用一般的失控保护程序。',
              'The craft will use the alternate failsafe behavior when it is between 0 and this minimum distance in centimeters away from Home. If set to 0, the normal failsafe procedure will be used at all times.',
            ),
            onChanged: (n) =>
                widget.onChanged(cfg.copyWith(failsafeMinDistance: n)),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: cfg.failsafeMinDistanceProcedure,
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  onChanged: readOnly
                      ? null
                      : (v) => widget.onChanged(cfg.copyWith(
                          failsafeMinDistanceProcedure:
                              v ?? cfg.failsafeMinDistanceProcedure)),
                  items: [
                    // 顺序必须严格等于固件 failsafe_procedure 查表（settings.yaml:40-41）：
                    // 0=LAND 1=DROP 2=RTH 3=NONE。
                    // 旧实现标成 1=LAND 3=DROP，用户选「降落」实际写入 1 → 空中停机坠落。
                    DropdownMenuItem(
                        value: 0,
                        child: Text(_fsText(context,
                            zh: AppText.tr('降落（LAND）', 'Land (LAND)'),
                            en: 'LAND'))),
                    DropdownMenuItem(
                        value: 1,
                        child: Text(_fsText(context,
                            zh: AppText.tr('坠落（DROP）', 'Drop (DROP)'),
                            en: 'DROP'))),
                    DropdownMenuItem(
                        value: 2,
                        child: Text(_fsText(context,
                            zh: AppText.tr('返航（RTH）', 'Return (RTH)'),
                            en: 'RTH'))),
                    DropdownMenuItem(
                        value: 3,
                        child: Text(_fsText(context,
                            zh: AppText.tr('不处理（NONE）', 'None (NONE)'),
                            en: 'NONE'))),
                  ],
                  decoration: InavWebInputDecorations.outlined(
                      labelText: AppLocalizations.of(context)!.inavMinDistanceProc),
                ),
              ),
              const SizedBox(width: 4),
              // 官方 failsafe.html:66 的 helpicon（failsafeMinDistanceProcedureHelp）。
              InavSettingHelp(
                message: AppText.tr(
                  '当飞行器距离起飞点在最小距离内会使用这个失控保护程序',
                  'This is the failsafe procedure that will be followed when the craft is closer than the Failsafe Minimum Distance from Home.',
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 官方 `tabs/failsafe.html` 的四个数字框：
/// `:10/:31` data-unit="dsec" min=0 max=200、`:27` data-unit="us" min=0 max=2000、
/// `:58` data-unit="cm" min=0 max=65000；helpicon 由可选 [help] 提供。
class _FsNumberField extends StatelessWidget {
  final String fieldKey;
  final String label;
  final int value;
  final String unit;
  final int min;
  final int max;
  final bool enabled;
  final String? help;
  final ValueChanged<int> onChanged;

  const _FsNumberField({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.unit,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onChanged,
    this.help,
  });

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      key: ValueKey(fieldKey),
      initialValue: value.toString(),
      enabled: enabled,
      decoration: InavWebInputDecorations.outlined(labelText: label).copyWith(
        suffixText: unit,
        suffixStyle: const TextStyle(
            fontSize: 11, color: InavWebColors.textSecondary),
      ),
      keyboardType: const TextInputType.numberWithOptions(
          decimal: false, signed: false),
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (v) {
        final n = int.tryParse(v.trim());
        if (n != null) onChanged(n.clamp(min, max));
      },
    );
    if (help == null || help!.isEmpty) return field;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: field),
        const SizedBox(width: 4),
        InavSettingHelp(message: help!),
      ],
    );
  }
}
