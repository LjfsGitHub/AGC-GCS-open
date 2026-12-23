import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_configuration_models.dart';
import '../../../models/inav/inav_setup_models.dart';
import '../../../providers/inav/configuration_provider.dart';
import '../../../services/msp/msp_settings_models.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../config/app_theme.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

class InavConfigurationPage extends StatefulWidget {
  const InavConfigurationPage({super.key});

  @override
  State<InavConfigurationPage> createState() => _InavConfigurationPageState();
}

class _InavConfigurationPageState extends State<InavConfigurationPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<InavConfigurationProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<InavConfigurationProvider>(
      builder: (context, p, _) {
        final misc = p.misc;
        final analog = p.analog;

        return InavWebPage(
          title: AppLocalizations.of(context)!.inavTabConfiguration,
          intro: AppLocalizations.of(context)!.inavConfigPageHelp,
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
          scroll: false,
          contentPadding: EdgeInsets.zero,
          bottomBar: InavWebSaveBar(
            enabled: !p.isLoading && !p.isSaving,
            busy: p.isSaving,
            // 官方 `configuration.html:382` 用 `configurationButtonSave`。
            label: AppLocalizations.of(context)!.inavSaveAndReboot,
            onSave: () => p.saveAndReboot(),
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
                      if (p.error != null) ...[
                        InavWebWarning(text: p.error!),
                        const SizedBox(height: 6),
                      ],
                      // 单条读取失败不再整页报错（第 7 轮）：只提示缺了几项。
                      if (p.softErrors.isNotEmpty && !p.isLoading) ...[
                        InavWebInfoStrip(
                          text: AppText.tr(
                            '有 ${p.softErrors.length} 项读取失败，相关字段留空；可点「刷新」重试。',
                            '${p.softErrors.length} item(s) failed to load; press Refresh to retry.',
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      if (!p.isLoading &&
                          p.loadEpoch > 0 &&
                          !p.settingApiAvailable) ...[
                        InavWebWarning(text: AppText.ui('当前固件 Setting API 不可用，仅部分配置可编辑。')),
                        const SizedBox(height: 6),
                      ],
                      // 官方 tabs/configuration.html:5-9 的 `.require-support > .note`
                      // → `configurationFeaturesHelp`（含红字「不要关闭第一个端口的 MSP」）。
                      const _ConfigurationHelpNote(),
                      const SizedBox(height: 6),
                      LayoutBuilder(
                        builder: (context, c) {
                          final isNarrow =
                              !InavLayout.fitsTwoColumn(context, c.maxWidth);
                          final left = Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _SensorsSection(p: p),
                              const SizedBox(height: 8),
                              _FeaturesSection(p: p),
                            ],
                          );

                          final right = Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _VoltageCurrentSection(
                                  p: p, analog: analog, misc: misc),
                              const SizedBox(height: 8),
                              _BatterySettingsSection(p: p, misc: misc),
                              const SizedBox(height: 8),
                              _PowerLimitsSection(p: p),
                              const SizedBox(height: 8),
                              _VtxSection(p: p),
                              const SizedBox(height: 8),
                              _GimbalSection(p: p),
                              const SizedBox(height: 8),
                              _HeadtrackerSection(p: p),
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
                              Expanded(child: left),
                              const SizedBox(width: 14),
                              Expanded(child: right),
                            ],
                          );
                        },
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

class _SensorsSection extends StatelessWidget {
  final InavConfigurationProvider p;
  const _SensorsSection({required this.p});

  @override
  Widget build(BuildContext context) {
    return InavWebSection(
      title: AppLocalizations.of(context)!.inavCfgSensors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingLookupDropdown(
              p: p,
              name: 'acc_hardware',
              label: AppLocalizations.of(context)!.inavCfgAccelerometer),
          const SizedBox(height: 6),
          _SettingLookupDropdown(
              p: p,
              name: 'mag_hardware',
              label: AppLocalizations.of(context)!.inavCfgMagnetometer),
          const SizedBox(height: 6),
          _SettingLookupDropdown(
              p: p,
              name: 'baro_hardware',
              label: AppLocalizations.of(context)!.inavCfgBarometer),
          const SizedBox(height: 6),
          _SettingLookupDropdown(
              p: p,
              name: 'pitot_hardware',
              label: AppLocalizations.of(context)!.inavCfgPitot),
          const SizedBox(height: 6),
          _SettingLookupDropdown(
              p: p,
              name: 'rangefinder_hardware',
              label: AppLocalizations.of(context)!.inavCfgRangefinder),
          const SizedBox(height: 6),
          _SettingLookupDropdown(
              p: p,
              name: 'opflow_hardware',
              label: AppLocalizations.of(context)!.inavCfgOpticalFlow),
          const SizedBox(height: 6),
          _I2cSpeed(p: p),
        ],
      ),
    );
  }
}

class _I2cSpeed extends StatelessWidget {
  final InavConfigurationProvider p;
  const _I2cSpeed({required this.p});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final v = p.settingValue('i2c_speed')?.toString() ?? '';
    final show = p.hasSetting('i2c_speed');
    // 官方 configuration.js:237-258 的三态联动：
    //   400KHZ → `info-box`（#37a8db 底白字）+ i2cSpeedSuggested800khz
    //   800KHZ → 隐藏
    //   其它   → `warning-box`（red 底白字）+ i2cSpeedTooLow
    // 原来 400KHZ 用的是浅绿 ok-box 配色，与官方 `info-box` 不同。
    final upper = v.toUpperCase();
    final InavWebBoxKind? kind = upper == '400KHZ'
        ? InavWebBoxKind.info
        : (upper == '800KHZ' || upper.isEmpty)
            ? null
            : InavWebBoxKind.warning;
    final msg = kind == InavWebBoxKind.info
        ? l10n.inavCfgI2c400Warning
        : kind == InavWebBoxKind.warning
            ? l10n.inavCfgI2cLowWarning
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (msg != null) InavWebColorBox(text: msg, kind: kind!),
        _SettingLookupDropdown(
            p: p,
            name: 'i2c_speed',
            label: l10n.inavCfgI2cSpeed,
            enabled: show),
      ],
    );
  }
}

class _FeaturesSection extends StatelessWidget {
  final InavConfigurationProvider p;
  const _FeaturesSection({required this.p});

  @override
  Widget build(BuildContext context) {
    final items = inavConfigFeatures
        .where((f) => f.group == 'other')
        .toList(growable: false);
    return InavWebSection(
      title: AppLocalizations.of(context)!.inavCfgFeatures,
      child: Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          for (final f in items)
            SizedBox(
              width: 260,
              child: _FeatureToggle(p: p, def: f),
            ),
        ],
      ),
    );
  }
}

class _VoltageCurrentSection extends StatelessWidget {
  final InavConfigurationProvider p;
  final InavAnalog? analog;
  final InavMiscConfig? misc;

  const _VoltageCurrentSection(
      {required this.p, required this.analog, required this.misc});

  @override
  Widget build(BuildContext context) {
    final vbatFeatures = inavConfigFeatures
        .where((f) => f.group == 'batteryVoltage')
        .toList(growable: false);
    final currentFeatures = inavConfigFeatures
        .where((f) => f.group == 'batteryCurrent')
        .toList(growable: false);
    final m = misc;

    final l10n = AppLocalizations.of(context)!;
    return InavWebSection(
      title: l10n.inavCfgVoltageCurrent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final f in vbatFeatures) _FeatureToggle(p: p, def: f),
          const SizedBox(height: 6),
          _SettingLookupDropdown(
              p: p,
              name: 'vbat_meter_type',
              label: l10n.inavCfgVoltageMeterType),
          const SizedBox(height: 6),
          _VoltageSourceSelect(p: p, misc: m),
          const SizedBox(height: 6),
          _NumberField(
            key: ValueKey('vbatscale-${p.loadEpoch}'),
            help: AppText.tr('电压传感器比例。按电池实测电压与显示值的比值调整。', '电压传感器比例。按电池实测电压与显示值的比值调整。'),
            label: l10n.inavCfgBatteryScale,
            value: m?.vbatScale.toString() ?? '',
            min: 10,
            max: 65535,
            onChanged: (s) {
              final v = int.tryParse(s.trim());
              if (v != null && m != null)
                p.updateMisc(m.copyWith(vbatScale: v));
            },
          ),
          const SizedBox(height: 6),
          _ReadOnlyField(
              label: l10n.inavCfgBatteryVoltage,
              value:
                  analog == null ? '-' : analog!.voltageV.toStringAsFixed(2)),
          const SizedBox(height: 6),
          for (final f in currentFeatures) _FeatureToggle(p: p, def: f),
          const SizedBox(height: 6),
          _CurrentMeterType(p: p),
          const SizedBox(height: 6),
          _CurrentScaleOffset(p: p),
          const SizedBox(height: 6),
          _ReadOnlyField(
              label: l10n.inavCfgBatteryCurrent,
              value:
                  analog == null ? '-' : analog!.currentA.toStringAsFixed(2)),
        ],
      ),
    );
  }
}

class _VoltageSourceSelect extends StatelessWidget {
  final InavConfigurationProvider p;
  final InavMiscConfig? misc;
  const _VoltageSourceSelect({required this.p, required this.misc});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final m = misc;
    if (m == null) {
      return Text(l10n.inavCfgLabelNotRead(l10n.inavCfgVoltageSource),
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }
    return DropdownButtonFormField<int>(
      value: m.voltageSource,
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      items: [
        DropdownMenuItem(value: 0, child: Text(l10n.inavCfgRaw)),
        DropdownMenuItem(value: 1, child: Text(l10n.inavCfgSagCompensated)),
      ],
      onChanged: (v) =>
          p.updateMisc(m.copyWith(voltageSource: v ?? m.voltageSource)),
      decoration: InavWebInputDecorations.outlined(
          labelText: l10n.inavCfgVoltageSource),
    );
  }
}

class _CurrentMeterType extends StatelessWidget {
  final InavConfigurationProvider p;
  const _CurrentMeterType({required this.p});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final c = p.current;
    if (c == null) {
      return Text(l10n.inavCfgLabelNotRead(l10n.inavCfgCurrentMeterType),
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }
    final info = p.settingInfo('current_meter_type');
    final values = info?.lookupValues ?? const <String>[];
    if (values.isEmpty) {
      return _NumberField(
        label: l10n.inavCfgCurrentMeterType,
        value: c.type.toString(),
        onChanged: (s) {
          final v = int.tryParse(s.trim());
          if (v != null) {
            p.updateCurrent(InavCurrentMeterConfig(
                scale: c.scale,
                offset: c.offset,
                type: v,
                capacity: c.capacity));
          }
        },
      );
    }

    final selected =
        (c.type >= 0 && c.type < values.length) ? values[c.type] : values.first;
    return DropdownButtonFormField<String>(
      value: selected,
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      items: values
          .map((v) => DropdownMenuItem(
              value: v, child: Text(v, overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged: (v) {
        final idx = values.indexOf(v ?? '');
        final nextType = idx < 0 ? 0 : idx;
        p.setSettingValueByName('current_meter_type', v ?? values.first);
        p.updateCurrent(InavCurrentMeterConfig(
            scale: c.scale,
            offset: c.offset,
            type: nextType,
            capacity: c.capacity));
      },
      decoration: InavWebInputDecorations.outlined(
          labelText: AppLocalizations.of(context)!.inavCfgCurrentMeterType),
    );
  }
}

class _CurrentScaleOffset extends StatelessWidget {
  final InavConfigurationProvider p;
  const _CurrentScaleOffset({required this.p});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final c = p.current;
    if (c == null) {
      return Text(l10n.inavCfgCurrentMeterNotRead,
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }
    return Row(
      children: [
        Expanded(
          child: _NumberField(
            key: ValueKey('currentscale-${p.loadEpoch}'),
            help: AppText.tr('电流传感器比例：电流标定值（每 1 A 对应的原始读数）。', '电流传感器比例：电流标定值（每 1 A 对应的原始读数）。'),
            label: l10n.inavCfgCurrentScale,
            value: c.scale.toString(),
            min: -10000,
            max: 10000,
            onChanged: (s) {
              final v = int.tryParse(s.trim());
              if (v != null)
                p.updateCurrent(InavCurrentMeterConfig(
                    scale: v,
                    offset: c.offset,
                    type: c.type,
                    capacity: c.capacity));
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _NumberField(
            key: ValueKey('currentoffset-${p.loadEpoch}'),
            help: AppText.tr('电流传感器零漂补偿（单位 A）。无电流时读到的偏移量填这里。', '电流传感器零漂补偿（单位 A）。无电流时读到的偏移量填这里。'),
            label: AppLocalizations.of(context)!.inavCfgCurrentOffset,
            value: (c.offset / 10.0).toStringAsFixed(1),
            min: -327.68,
            max: 327.67,
            onChanged: (s) {
              final v = double.tryParse(s.trim());
              if (v != null) {
                final off = (v * 10).round();
                p.updateCurrent(InavCurrentMeterConfig(
                    scale: c.scale,
                    offset: off,
                    type: c.type,
                    capacity: c.capacity));
              }
            },
          ),
        ),
      ],
    );
  }
}

class _BatterySettingsSection extends StatelessWidget {
  final InavConfigurationProvider p;
  final InavMiscConfig? misc;

  const _BatterySettingsSection({required this.p, required this.misc});

  @override
  Widget build(BuildContext context) {
    final m = misc;
    if (m == null) {
      return InavWebSection(
        title: AppLocalizations.of(context)!.inavCfgBatterySettings,
        child: Text(AppLocalizations.of(context)!.inavCfgMiscNotRead,
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall)),
      );
    }

    int? pct(int abs) {
      if (m.batteryCapacity <= 0) return null;
      final v = (abs * 100 / m.batteryCapacity);
      if (v.isNaN) return null;
      return v.round();
    }

    final warnPct = pct(m.batteryCapacityWarning);
    final critPct = pct(m.batteryCapacityCritical);

    final l10n = AppLocalizations.of(context)!;
    return InavWebSection(
      title: l10n.inavCfgBatterySettings,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NumberField(
            key: ValueKey('cells-${p.loadEpoch}'),
            help: AppText.tr('电芯数量。0 = 自动检测。', '电芯数量。0 = 自动检测。'),
            label: l10n.inavCfgCells,
            value: m.batteryCells.toString(),
            min: 0,
            max: 12,
            onChanged: (s) {
              final v = int.tryParse(s.trim());
              if (v != null) p.updateMisc(m.copyWith(batteryCells: v));
            },
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _NumberField(
                  key: ValueKey('celldetect-${p.loadEpoch}'),
            help: AppText.tr('电芯检测电压：插入电池时按此电压推算电芯数。', '电芯检测电压：插入电池时按此电压推算电芯数。'),
                  label: l10n.inavCfgCellDetectVoltage,
                  value: m.vbatDetectCellVoltage.toStringAsFixed(2),
                  min: 1,
                  max: 5,
                  onChanged: (s) {
                    final v = double.tryParse(s.trim());
                    if (v != null)
                      p.updateMisc(m.copyWith(vbatDetectCellVoltage: v));
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _NumberField(
                  key: ValueKey('cellmin-${p.loadEpoch}'),
            help: AppText.tr('单片最低电压：低于此值时触发电池告警。', '单片最低电压：低于此值时触发电池告警。'),
                  label: l10n.inavCfgMinCellVoltage,
                  value: m.vbatMinCellVoltage.toStringAsFixed(2),
                  min: 1,
                  max: 5,
                  onChanged: (s) {
                    final v = double.tryParse(s.trim());
                    if (v != null)
                      p.updateMisc(m.copyWith(vbatMinCellVoltage: v));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _NumberField(
                  key: ValueKey('cellmax-${p.loadEpoch}'),
            help: AppText.tr('单片最高电压：用于容量估算的上限。', '单片最高电压：用于容量估算的上限。'),
                  label: l10n.inavCfgMaxCellVoltage,
                  value: m.vbatMaxCellVoltage.toStringAsFixed(2),
                  min: 1,
                  max: 5,
                  onChanged: (s) {
                    final v = double.tryParse(s.trim());
                    if (v != null)
                      p.updateMisc(m.copyWith(vbatMaxCellVoltage: v));
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _NumberField(
                  key: ValueKey('cellwarn-${p.loadEpoch}'),
            help: AppText.tr('单片告警电压：低于此值时 OSD 闪告警。', '单片告警电压：低于此值时 OSD 闪告警。'),
                  label: l10n.inavCfgWarningCellVoltage,
                  value: m.vbatWarningCellVoltage.toStringAsFixed(2),
                  min: 1,
                  max: 5,
                  onChanged: (s) {
                    final v = double.tryParse(s.trim());
                    if (v != null)
                      p.updateMisc(m.copyWith(vbatWarningCellVoltage: v));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<InavBatteryCapacityUnit>(
                  value: m.batteryCapacityUnit,
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  items: [
                    DropdownMenuItem(
                        value: InavBatteryCapacityUnit.mAh,
                        child: Text(l10n.inavCfgMah)),
                    DropdownMenuItem(
                        value: InavBatteryCapacityUnit.mWh,
                        child: Text(l10n.inavCfgMwh)),
                  ],
                  onChanged: (v) => p.updateMisc(m.copyWith(
                      batteryCapacityUnit: v ?? m.batteryCapacityUnit)),
                  decoration: InavWebInputDecorations.outlined(
                      labelText: l10n.inavCfgCapacityUnit),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _NumberField(
                  key: ValueKey('capacity-${p.loadEpoch}'),
                  label: l10n.inavCfgCapacity,
                  value: m.batteryCapacity.toString(),
                  min: 0,
                  max: 4294967296,
                  help: AppText.tr(
                      '电池容量（mAh）。设置后 OSD 才能显示剩余百分比。',
                      'Battery capacity in mAh. Required for the OSD remaining percentage.'),
                  onChanged: (s) {
                    final v = int.tryParse(s.trim());
                    if (v != null) p.updateMisc(m.copyWith(batteryCapacity: v));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _NumberField(
                  key: ValueKey('capwarn-${p.loadEpoch}'),
            help: AppText.tr('容量告警百分比：剩余容量低于此值时告警。', '容量告警百分比：剩余容量低于此值时告警。'),
                  label: l10n.inavCfgCapacityWarning,
                  value: warnPct?.toString() ?? '',
                  min: 0,
                  max: 100,
                  onChanged: (s) {
                    final v = int.tryParse(s.trim());
                    if (v != null) {
                      final abs = (v * m.batteryCapacity / 100).round();
                      p.updateMisc(m.copyWith(batteryCapacityWarning: abs));
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _NumberField(
                  key: ValueKey('capcrit-${p.loadEpoch}'),
            help: AppText.tr('容量严重告警百分比：剩余容量低于此值时紧急告警。', '容量严重告警百分比：剩余容量低于此值时紧急告警。'),
                  label: l10n.inavCfgCapacityCritical,
                  value: critPct?.toString() ?? '',
                  min: 0,
                  max: 100,
                  onChanged: (s) {
                    final v = int.tryParse(s.trim());
                    if (v != null) {
                      final abs = (v * m.batteryCapacity / 100).round();
                      p.updateMisc(m.copyWith(batteryCapacityCritical: abs));
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 官方 `#configurationVTX` 区块（`tabs/configuration.html:274-308`）。
///
/// 四项全部是 `<select>`，选项来源各不相同（`tabs/configuration.js:124-197`）：
/// - 频段：`VTX.BANDS`（`js/vtx.js:10-16`）= 1 Boscam A / 2 Boscam B /
///   3 Boscam E / 4 Fatshark / 5 Raceband；当前值越界（`<1` 或 `>5`）时先插一个
///   `value=0` 的「None」并把 `#vtx_no_band` 的 note 显示出来。
/// - 频道：`CHANNEL_MIN..CHANNEL_MAX` = 1..8。
/// - 功率等级：`power_min..power_count`，两个值来自固件应答尾部。
/// - 上锁低功率：`LOW_POWER_DISARM_MIN..MAX` = 0..2，按
///   `configurationVTXLowPowerDisarmValue_{n}` 取名（禁用 / 永远 / 直到第一次解锁）。
///
/// 标题栏下方还有一块 `info-box`（`vtxDisclaimer`），原来这里用的是自造浅灰块。
class _VtxSection extends StatelessWidget {
  final InavConfigurationProvider p;
  const _VtxSection({required this.p});

  /// 官方 `js/vtx.js:10-16`：频段码与名称。
  static const List<({int code, String name})> _bands = [
    (code: 1, name: 'Boscam A'),
    (code: 2, name: 'Boscam B'),
    (code: 3, name: 'Boscam E'),
    (code: 4, name: 'Fatshark'),
    (code: 5, name: 'Raceband'),
  ];

  @override
  Widget build(BuildContext context) {
    final v = p.vtx;
    if (v == null) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;
    // 官方 `configuration.js:130-137`：band 不在 1..5 时插一个 value=0 的 None
    final bandOutOfRange = v.band < 1 || v.band > 5;

    return InavWebSection(
      title: l10n.inavCfgVtx,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 官方 `configuration.html:279` 的 `<div class="info-box" data-i18n="vtxDisclaimer">`
          InavWebColorBox(
            text: l10n.inavCfgVtxNote,
            kind: InavWebBoxKind.info,
          ),
          if (bandOutOfRange)
            InavWebNoteBox(
              child: Text(
                l10n.inavCfgVtxNoBandHelp,
                style: const TextStyle(fontSize: AgcType.bodySmall, height: 1.3),
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _LabeledSelect<int>(
                  label: l10n.inavCfgVtxBand,
                  value: bandOutOfRange ? 0 : v.band,
                  items: [
                    if (bandOutOfRange)
                      (value: 0, label: l10n.inavCfgVtxNoBand),
                    for (final b in _bands) (value: b.code, label: b.name),
                  ],
                  onChanged: (x) => p.updateVtx(v.copyWith(band: x)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _LabeledSelect<int>(
                  label: l10n.inavCfgVtxChannel,
                  value: v.channel.clamp(1, 8),
                  // 官方 `vtx.js:18-19` CHANNEL_MIN/MAX = 1/8
                  items: [
                    for (var i = 1; i <= 8; i++) (value: i, label: '$i'),
                  ],
                  onChanged: (x) => p.updateVtx(v.copyWith(channel: x)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (v.hasPowerTable)
            _LabeledSelect<int>(
              label: l10n.inavCfgVtxPower,
              value: v.power.clamp(v.powerMin, v.powerCount),
              items: [
                for (var i = v.powerMin; i <= v.powerCount; i++)
                  (value: i, label: '$i'),
              ],
              onChanged: (x) => p.updateVtx(v.copyWith(power: x)),
            )
          else
            // 老固件不返回 powerCount：官方这时候会出一个空下拉，这里退回数字框，
            // 至少还能改（登记在 docs/inav_deferred.md D-31）。
            _NumberField(
              key: ValueKey('vtxPower-${p.loadEpoch}'),
              label: l10n.inavCfgVtxPower,
              value: v.power.toString(),
              min: 0,
              max: 8,
              onChanged: (s) {
                final x = int.tryParse(s.trim());
                if (x != null) p.updateVtx(v.copyWith(power: x));
              },
            ),
          const SizedBox(height: 6),
          _LabeledSelect<int>(
            label: l10n.inavCfgVtxLowPowerDisarm,
            value: v.lowPowerDisarm.clamp(0, 2),
            // 官方 `vtx.js:21-22` LOW_POWER_DISARM_MIN/MAX = 0/2
            items: [
              (value: 0, label: l10n.inavCfgVtxLowPower0),
              (value: 1, label: l10n.inavCfgVtxLowPower1),
              (value: 2, label: l10n.inavCfgVtxLowPower2),
            ],
            onChanged: (x) => p.updateVtx(v.copyWith(lowPowerDisarm: x)),
          ),
        ],
      ),
    );
  }
}

/// `.select` 结构的小封装：控件在上、label 紧跟其下（与官方 `<select>+<label>` 一致）。
class _LabeledSelect<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<({T value, String label})> items;
  final ValueChanged<T> onChanged;

  const _LabeledSelect({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final has = items.any((e) => e.value == value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<T>(
          value: has ? value : items.first.value,
          isDense: true,
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          items: [
            for (final e in items)
              DropdownMenuItem<T>(
                value: e.value,
                child: Text(e.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (x) {
            if (x != null) onChanged(x);
          },
          decoration: InavWebInputDecorations.flat(),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
              fontSize: 11, color: InavWebColors.textSecondary),
        ),
      ],
    );
  }
}

class _GimbalSection extends StatelessWidget {
  final InavConfigurationProvider p;
  const _GimbalSection({required this.p});

  @override
  Widget build(BuildContext context) {
    if (!p.hasSetting('gimbal_sensitivity')) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return InavWebSection(
      title: l10n.inavCfgGimbal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingNumberField(
              p: p, name: 'gimbal_sensitivity', label: l10n.inavCfgSensitivity),
          const SizedBox(height: 6),
          _SettingNumberField(
              p: p, name: 'gimbal_pan_channel', label: l10n.inavCfgPanChannel),
          const SizedBox(height: 6),
          _SettingNumberField(
              p: p,
              name: 'gimbal_tilt_channel',
              label: l10n.inavCfgTiltChannel),
          const SizedBox(height: 6),
          _SettingNumberField(
              p: p,
              name: 'gimbal_roll_channel',
              label: l10n.inavCfgRollChannel),
        ],
      ),
    );
  }
}

class _HeadtrackerSection extends StatelessWidget {
  final InavConfigurationProvider p;
  const _HeadtrackerSection({required this.p});

  @override
  Widget build(BuildContext context) {
    if (!p.hasSetting('headtracker_type')) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return InavWebSection(
      title: l10n.inavCfgHeadtracker,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingLookupDropdown(
              p: p, name: 'headtracker_type', label: l10n.inavCfgType),
          const SizedBox(height: 6),
          _SettingNumberField(
              p: p, name: 'headtracker_pan_ratio', label: l10n.inavCfgPanRatio),
          const SizedBox(height: 6),
          _SettingNumberField(
              p: p,
              name: 'headtracker_tilt_ratio',
              label: l10n.inavCfgTiltRatio),
          const SizedBox(height: 6),
          _SettingNumberField(
              p: p,
              name: 'headtracker_roll_ratio',
              label: l10n.inavCfgRollRatio),
        ],
      ),
    );
  }
}

String _featureDisplayName(AppLocalizations l10n, String name) {
  switch (name) {
    case 'GEOZONE':
      return l10n.inavCfgFeatureGeozone;
    case 'FW_AUTOTRIM':
      return l10n.inavCfgFeatureFwAutotrim;
    case 'BAT_PROFILE_AUTOSWITCH':
      return l10n.inavCfgFeatureBatProfileAutoswitch;
    case 'THR_VBAT_COMP':
      return l10n.inavCfgFeatureThrVbatComp;
    case 'TX_PROF_SEL':
      return l10n.inavCfgFeatureTxProfSel;
    case 'FW_LAUNCH':
      return l10n.inavCfgFeatureFwLaunch;
    case 'AIRMODE':
      return l10n.inavCfgFeatureAirmode;
    case 'OSD':
      return l10n.inavCfgFeatureOsd;
    case 'SOFTSPI':
      return l10n.inavCfgFeatureSoftspi;
    case 'PWM_OUTPUT_ENABLE':
      return l10n.inavCfgFeaturePwmOutputEnable;
    case 'BLACKBOX':
      return l10n.inavCfgFeatureBlackbox;
    case 'DASHBOARD':
      return l10n.inavCfgFeatureDashboard;
    case 'LED_STRIP':
      return l10n.inavCfgFeatureLedStrip;
    case 'RSSI_ADC':
      return l10n.inavCfgFeatureRssiAdc;
    case 'REVERSIBLE_MOTORS':
      return l10n.inavCfgFeatureReversibleMotors;
    case 'TELEMETRY':
      return l10n.inavCfgFeatureTelemetry;
    case 'GPS':
      return l10n.inavCfgFeatureGps;
    case 'SOFTSERIAL':
      return l10n.inavCfgFeatureSoftserial;
    case 'VBAT':
      return l10n.inavCfgFeatureVbat;
    case 'CURRENT_METER':
      return l10n.inavCfgFeatureCurrentMeter;
    default:
      return name;
  }
}

class _FeatureToggle extends StatelessWidget {
  final InavConfigurationProvider p;
  final InavFeatureDef def;
  const _FeatureToggle({required this.p, required this.def});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final checked = p.featureEnabled(def.bit);
    return InkWell(
      onTap: () => p.toggleFeature(def.bit, !checked),
      child: Row(
        children: [
          Checkbox(
              value: checked,
              onChanged: (v) => p.toggleFeature(def.bit, v ?? false)),
          Expanded(
              // 显式指定颜色：内容区外层已兜底 DefaultTextStyle，但这里再锁一层，
              // 避免以后被复用到非 INAV 主题上下文时又变白字。
              child: Text(_featureDisplayName(l10n, def.name),
                  style: const TextStyle(
                      fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary))),
        ],
      ),
    );
  }
}

class _SettingLookupDropdown extends StatelessWidget {
  final InavConfigurationProvider p;
  final String name;
  final String label;
  final bool enabled;

  const _SettingLookupDropdown(
      {required this.p,
      required this.name,
      required this.label,
      this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final info = p.settingInfo(name);
    if (info == null) {
      return Text(
          '$label: ${AppLocalizations.of(context)!.inavCfgNotSupported}',
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }
    final values = info.lookupValues ?? const <String>[];
    final current = (p.settingValue(name) is String)
        ? p.settingValue(name) as String
        : (p.settingValue(name)?.toString() ?? '');
    final selected = values.contains(current)
        ? current
        : (values.isNotEmpty ? values.first : null);

    return DropdownButtonFormField<String>(
      value: selected,
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      items: values
          .map((v) => DropdownMenuItem(
              value: v, child: Text(v, overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged:
          (!enabled) ? null : (v) => p.setSettingValueByName(name, v ?? ''),
      decoration: InavWebInputDecorations.outlined(labelText: label),
    );
  }
}

class _SettingNumberField extends StatelessWidget {
  final InavConfigurationProvider p;
  final String name;
  final String label;

  const _SettingNumberField(
      {required this.p, required this.name, required this.label});

  @override
  Widget build(BuildContext context) {
    if (!p.hasSetting(name)) {
      return Text(
          '$label: ${AppLocalizations.of(context)!.inavCfgNotSupported}',
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }
    final v = p.settingValue(name);
    final text = v?.toString() ?? '';
    final info = p.settingInfo(name);
    return _NumberField(
      key: ValueKey('$name-${p.loadEpoch}'),
      label: label,
      value: text,
      // 官方 `js/settings.js:651-657`：值来自固件元信息里的
      // `default-min` / `default-max`（`limit_cont_current` 0..2000 等）。
      min: (info != null && info.max > info.min) ? info.min : null,
      max: (info != null && info.max > info.min) ? info.max : null,
      onChanged: (s) {
        if (info == null) return;
        if (info.type == MspSettingType.float32) {
          final d = double.tryParse(s.trim());
          if (d != null) p.setSettingValueByName(name, d);
        } else {
          final i = int.tryParse(s.trim());
          if (i != null) p.setSettingValueByName(name, i);
        }
      },
    );
  }
}

class _NumberField extends StatelessWidget {
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  /// 官方 `tabs/configuration.html` 每个 `<input type="number">` 都带
  /// `min`/`max`（如 `voltagescale` 10..65535、`cells` 0..12、
  /// `mincellvoltage` 1..5）。范围按**显示单位**给。
  ///
  /// 不夹取的后果是实打实的：固件对越界值回 `MSP_RESULT_ERROR`
  /// （`fc_msp.c:4223-4234`），我方保存链会中途抛异常，后面所有设置既不写
  /// 也不 commit。用户看到的就是「点了保存，一半改动没生效」。
  final num? min;
  final num? max;

  /// 官方每行控制项后面的 `helpicon cf_tip`（`configuration.html` 共 17 处）。
  /// 其中 `configurationPowerLimitsHelp` 明确写了 dA = A×10 / dW = W×10 /
  /// ds = s×10 —— 没有它，限流限功率的单位换算无从得知。
  final String? help;

  const _NumberField(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged,
      this.min,
      this.max,
      this.help});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value,
      onChanged: (raw) {
        final parsed = num.tryParse(raw.trim());
        final lo = min;
        final hi = max;
        if (parsed != null && lo != null && hi != null && hi > lo) {
          final clamped = parsed.clamp(lo, hi);
          if (clamped != parsed) {
            onChanged(clamped.toString());
            return;
          }
        }
        onChanged(raw);
      },
      keyboardType:
          const TextInputType.numberWithOptions(decimal: true, signed: true),
      decoration: InavWebInputDecorations.outlined(
        labelText: label,
        suffixIcon: help == null
            ? null
            : Tooltip(
                message: help!,
                triggerMode: TooltipTriggerMode.tap,
                showDuration: const Duration(seconds: 6),
                child: const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(Icons.help_outline,
                      size: 14, color: InavWebColors.textSecondary),
                ),
              ),
      ),
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  final String label;
  final String value;
  const _ReadOnlyField({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      enabled: false,
      initialValue: value,
      decoration: InavWebInputDecorations.outlined(labelText: label),
    );
  }
}

extension on InavVtxConfig {
  InavVtxConfig copyWith(
      {int? band, int? channel, int? power, int? lowPowerDisarm}) {
    return InavVtxConfig(
      band: band ?? this.band,
      channel: channel ?? this.channel,
      power: power ?? this.power,
      lowPowerDisarm: lowPowerDisarm ?? this.lowPowerDisarm,
      powerMin: powerMin,
      powerCount: powerCount,
    );
  }
}

/// 功率限制（官方 `tabs/configuration.html` 的 `limit_*` 八项）。
///
/// 单位按固件定义：电流 dA、时间 ds、功率 dW。8 个 setting 在 provider 的
/// `load()` 里统一读，保存走通用 setting 回写，所以这里只管显示和编辑。
class _PowerLimitsSection extends StatelessWidget {
  final InavConfigurationProvider p;
  const _PowerLimitsSection({required this.p});

  static const _fields = <({String name, String zh, String en})>[
    (name: 'limit_cont_current', zh: '持续电流限制 (dA)', en: 'Continuous Current Limit (dA)'),
    (name: 'limit_burst_current', zh: '突发电流限制 (dA)', en: 'Burst Current Limit (dA)'),
    (name: 'limit_burst_current_time', zh: '突发电流时间 (ds)', en: 'Burst Current Time (ds)'),
    (
      name: 'limit_burst_current_falldown_time',
      zh: '突发电流降落时间 (ds)',
      en: 'Burst Current Falldown Time (ds)'
    ),
    (name: 'limit_cont_power', zh: '持续功率限制 (dW)', en: 'Continuous Power Limit (dW)'),
    (name: 'limit_burst_power', zh: '突发功率限制 (dW)', en: 'Burst Power Limit (dW)'),
    (name: 'limit_burst_power_time', zh: '突发功率时间 (ds)', en: 'Burst Power Time (ds)'),
    (
      name: 'limit_burst_power_falldown_time',
      zh: '突发功率降落时间 (ds)',
      en: 'Burst Power Falldown Time (ds)'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    // 老固件没有这些设置时整块不显示，避免出现 8 行「不支持」。
    final available = _fields.where((f) => p.hasSetting(f.name)).toList();
    if (available.isEmpty) return const SizedBox.shrink();

    return InavWebSection(
      title: AppText.tr('功率限制', 'Power Limiting'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppText.tr(
                '通过平滑降低油门来保护电池免受过流。需要电流传感器。根据电池规格设置连续限制和突发限制。',
                'Protects battery from over-current by smoothly reducing throttle. Requires current sensor.'),
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textSecondary),
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, c) {
              final two = c.maxWidth > 520;
              final cards = [
                for (final f in available)
                  _SettingNumberField(
                    p: p,
                    name: f.name,
                    label: AppText.tr(f.zh, f.en),
                  ),
              ];
              if (!two) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in cards) ...[
                      c,
                      const SizedBox(height: 6),
                    ],
                  ],
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < cards.length; i += 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: cards[i]),
                          const SizedBox(width: 8),
                          Expanded(
                            child: i + 1 < cards.length
                                ? cards[i + 1]
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// 官方 `tabs/configuration.html:5-9` 的 `.require-support > .note`，文案来自
/// locale `configurationFeaturesHelp`：两段 Note，其中第二段用红字强调
/// 「不要关闭第一个端口的 MSP」（en 版红字落在 "before" 上）。
class _ConfigurationHelpNote extends StatelessWidget {
  const _ConfigurationHelpNote();

  @override
  Widget build(BuildContext context) {
    const red = TextStyle(color: Color(0xFFCC0000), fontWeight: FontWeight.w700);
    const bold = TextStyle(fontWeight: FontWeight.w700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7CD),
        border: Border.all(color: const Color(0xFFFFE55F)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text.rich(
        TextSpan(
          style: const TextStyle(
              fontSize: 11, height: 1.36, color: Color(0xFF303030)),
          children: [
            TextSpan(
              text: AppText.tr('注意:', 'Note:'),
              style: bold,
            ),
            TextSpan(
              text: AppText.tr(
                ' 并非所有组合功能都有效，当飞控固件侦测到端口有无效的配置时将会复位设置。 ',
                ' Not all combinations of features are valid. When the flight controller firmware detects invalid feature combinations conflicting features will be disabled. ',
              ),
            ),
            TextSpan(
              text: AppText.tr('注意:', 'Note:'),
              style: bold,
            ),
            TextSpan(text: AppText.tr(' ', ' Configure serial ports ')),
            TextSpan(
              text: AppText.tr('不要', 'before'),
              style: red,
            ),
            TextSpan(
              text: AppText.tr(
                ' 关闭第一个端口的 MSP 功能，除非您确定知道这样做的目的，否则您可能需要重新更新固件并且清空配置',
                ' enabling the features that will use the ports.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
