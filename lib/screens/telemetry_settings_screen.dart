import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/storage_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../providers/telemetry_provider.dart';
import '../providers/telemetry_speed_unit_provider.dart';

import '../theme/agc_tokens.dart';
import '../widgets/agc/agc_page_scaffold.dart';
import '../widgets/agc/agc_settings_section.dart';
import '../widgets/agc/agc_settings_tile.dart';
import '../widgets/agc/agc_segmented_control.dart';
import '../widgets/telemetry_hud/telemetry_hud_top_bar_config.dart';
import '../utils/app_text.dart';

/// 高度类型
enum AltitudeType {
  relative, // 相对高度
  absolute, // 绝对高度
}

/// 速度类型
enum SpeedType {
  ground, // 地速
  air, // 空速
}

/// 遥测设置界面
class TelemetrySettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final bool embedded;
  final AltitudeType? initialAltitudeType;
  final SpeedType? initialSpeedType;
  final Function(AltitudeType)? onAltitudeTypeChanged;
  final Function(SpeedType)? onSpeedTypeChanged;

  const TelemetrySettingsScreen({
    super.key,
    this.onBack,
    this.embedded = true,
    this.initialAltitudeType,
    this.initialSpeedType,
    this.onAltitudeTypeChanged,
    this.onSpeedTypeChanged,
  });

  @override
  State<TelemetrySettingsScreen> createState() =>
      _TelemetrySettingsScreenState();
}

class _TelemetrySettingsScreenState extends State<TelemetrySettingsScreen> {
  AltitudeType _selectedAltitudeType = AltitudeType.relative;
  SpeedType _selectedSpeedType = SpeedType.ground;
  int _telemetryStreamRateHz = 0;
  final StorageService _storageService = StorageService();
  bool _depsInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_depsInitialized) return;
    _depsInitialized = true;
    context.read<TelemetryProvider>().ensureFullInit();
    unawaited(TelemetryHudTopBarConfig.ensureLoaded(context));
    final speedUnit = context.read<TelemetrySpeedUnitProvider>();
    if (!speedUnit.isLoaded) {
      unawaited(speedUnit.load());
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedAltitudeType = widget.initialAltitudeType ?? AltitudeType.relative;
    _selectedSpeedType = widget.initialSpeedType ?? SpeedType.ground;
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      if (!_storageService.isInitialized) {
        await _storageService.init();
      }
      final savedAltitudeIndex = _storageService.getInt('altitude_type', -1);
      final savedSpeedIndex = _storageService.getInt('speed_type', -1);
      final telemetryStreamRateHz = _storageService
          .getInt(StorageService.telemetryStreamRateHzKey, 0)
          .clamp(0, 50);
      if (!mounted) return;
      setState(() {
        if (savedAltitudeIndex >= 0 &&
            savedAltitudeIndex < AltitudeType.values.length) {
          _selectedAltitudeType = AltitudeType.values[savedAltitudeIndex];
        }
        if (savedSpeedIndex >= 0 &&
            savedSpeedIndex < SpeedType.values.length) {
          _selectedSpeedType = SpeedType.values[savedSpeedIndex];
        }
        _telemetryStreamRateHz = telemetryStreamRateHz;
      });
    } catch (e) {
      debugPrint('loadTelemetrySettingsFailed: $e');
    }
  }

  Future<void> _saveAltitudeType(AltitudeType type) async {
    await _storageService.setInt('altitude_type', type.index);
  }

  Future<void> _saveSpeedType(SpeedType type) async {
    await _storageService.setInt('speed_type', type.index);
  }

  Future<void> _onAltitudeTypeSelected(AltitudeType type) async {
    setState(() {
      _selectedAltitudeType = type;
    });
    await _saveAltitudeType(type);
    if (mounted) widget.onAltitudeTypeChanged?.call(type);
  }

  Future<void> _onSpeedTypeSelected(SpeedType type) async {
    setState(() {
      _selectedSpeedType = type;
    });
    await _saveSpeedType(type);
    if (mounted) widget.onSpeedTypeChanged?.call(type);
  }

  Future<void> _onTelemetryStreamRateChanged(int hz) async {
    setState(() {
      _telemetryStreamRateHz = hz;
    });
    await _storageService.setInt(StorageService.telemetryStreamRateHzKey, hz);
    if (!mounted) return;
    try {
      context.read<TelemetryProvider>().applyUserTelemetryStreamRate();
    } catch (e) {
      debugPrint('⚠️ [遥测速率] 应用新速率失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final content = CustomScrollView(
      cacheExtent: 280,
      slivers: [
        SliverToBoxAdapter(
          child: AgcSettingsSection(
          title: l10n.altitudeSettings,
          children: [
            AgcSettingsTile(
              title: l10n.relativeAltitude,
              subtitle: l10n.relativeAltitudeDescription,
              icon: Icons.swap_vert,
              isSelected: _selectedAltitudeType == AltitudeType.relative,
              showRadio: true,
              onTap: () => _onAltitudeTypeSelected(AltitudeType.relative),
            ),
            AgcSettingsTile(
              title: l10n.absoluteAltitude,
              subtitle: l10n.absoluteAltitudeDescription,
              icon: Icons.terrain,
              isSelected: _selectedAltitudeType == AltitudeType.absolute,
              showRadio: true,
              onTap: () => _onAltitudeTypeSelected(AltitudeType.absolute),
            ),
          ],
        ),
        ),
        SliverToBoxAdapter(
          child: AgcSettingsSection(
          title: l10n.speedSettings,
          children: [
            AgcSettingsTile(
              title: l10n.groundSpeed,
              subtitle: l10n.groundSpeedDescription,
              icon: Icons.speed,
              isSelected: _selectedSpeedType == SpeedType.ground,
              showRadio: true,
              onTap: () => _onSpeedTypeSelected(SpeedType.ground),
            ),
            AgcSettingsTile(
              title: l10n.airspeed,
              subtitle: l10n.relativeToAir,
              icon: Icons.air,
              isSelected: _selectedSpeedType == SpeedType.air,
              showRadio: true,
              onTap: () => _onSpeedTypeSelected(SpeedType.air),
            ),
            _buildSpeedUnitSelector(context),
          ],
        ),
        ),
        SliverToBoxAdapter(child: _buildTelemetryRateSection(context)),
        SliverToBoxAdapter(
          child: _TopBarMetricsEditor(zh: _isZh(context)),
        ),
      ],
    );

    return AgcPageScaffold(
      title: l10n.telemetrySettings,
      onBack: widget.onBack,
      embedded: widget.embedded,
      body: RepaintBoundary(child: content),
    );
  }

  Widget _buildSpeedUnitSelector(BuildContext context) {
    final zh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return Consumer<TelemetrySpeedUnitProvider>(
      builder: (context, speedUnit, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                zh ? '速度单位' : 'Speed unit',
                style: TextStyle(
                  fontSize: AgcType.label,
                  fontWeight: AgcType.medium,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                zh
                    ? AppText.ui('主界面地速、空速等显示单位')
                    : 'Unit for ground/air speed on the main HUD',
                style: TextStyle(
                  fontSize: AgcType.caption,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              AgcSegmentedControl<SpeedUnit>(
                segments: const [
                  AgcSegment<SpeedUnit>(
                    value: SpeedUnit.metersPerSecond,
                    label: 'm/s',
                  ),
                  AgcSegment<SpeedUnit>(
                    value: SpeedUnit.kilometersPerHour,
                    label: 'km/h',
                  ),
                ],
                selected: speedUnit.unit,
                onChanged: (unit) => speedUnit.setUnit(unit),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTelemetryRateSection(BuildContext context) {
    final zh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    final selected = const [0, 2, 4, 10, 50].contains(_telemetryStreamRateHz)
        ? _telemetryStreamRateHz
        : 0;

    return AgcSettingsSection(
      title: zh ? '遥测速率' : 'Telemetry rate',
      subtitle: zh
          ? AppText.ui('地面站向飞控请求姿态、位置等信息的刷新率。4G 数传建议 2Hz，仍重启可选手动 2Hz。')
          : 'How fast the GCS requests attitude and position. Use 2Hz for 4G DTU links.',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: AgcSegmentedControl<int>(
            segments: [
              AgcSegment<int>(value: 0, label: zh ? '自动' : 'Auto'),
              const AgcSegment<int>(value: 2, label: '2Hz'),
              const AgcSegment<int>(value: 4, label: '4Hz'),
              const AgcSegment<int>(value: 10, label: '10Hz'),
              const AgcSegment<int>(value: 50, label: '50Hz'),
            ],
            selected: selected,
            onChanged: _onTelemetryStreamRateChanged,
          ),
        ),
      ],
    );
  }

  static bool _isZh(BuildContext context) => Localizations.localeOf(context)
      .languageCode
      .toLowerCase()
      .startsWith('zh');
}

/// 顶栏指标列表：本地改顺序，避免 Consumer 整段重建；未开启项移动不通知 HUD。
class _TopBarMetricsEditor extends StatefulWidget {
  const _TopBarMetricsEditor({required this.zh});

  final bool zh;

  @override
  State<_TopBarMetricsEditor> createState() => _TopBarMetricsEditorState();
}

class _TopBarMetricsEditorState extends State<_TopBarMetricsEditor> {
  late List<TelemetryHudMetric> _order;
  late Set<TelemetryHudMetric> _enabled;
  late int _batteryS;
  late Map<TelemetryHudMetric, String> _titles;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final cfg = context.read<TelemetryHudTopBarConfig>();
    _order = List<TelemetryHudMetric>.from(cfg.allOrdered);
    _enabled = {
      for (final m in TelemetryHudMetric.values)
        if (cfg.isEnabled(m)) m,
    };
    _batteryS = cfg.batteryS;
    _titles = {
      for (final m in _order) m: TelemetryHudMetricMeta.label(context, m),
    };
  }

  void _move(int index, int delta) {
    final next = index + delta;
    if (next < 0 || next >= _order.length) return;
    setState(() {
      final item = _order.removeAt(index);
      _order.insert(next, item);
    });
    unawaited(
      context.read<TelemetryHudTopBarConfig>().replaceOrder(_order),
    );
  }

  void _setEnabled(TelemetryHudMetric metric, bool value) {
    if (!value && _enabled.length <= 1 && _enabled.contains(metric)) return;
    setState(() {
      if (value) {
        _enabled.add(metric);
      } else {
        _enabled.remove(metric);
      }
    });
    unawaited(
      context.read<TelemetryHudTopBarConfig>().setEnabled(metric, value),
    );
  }

  void _setBatteryS(int s) {
    if (_batteryS == s) return;
    setState(() => _batteryS = s);
    unawaited(context.read<TelemetryHudTopBarConfig>().setBatteryS(s));
  }

  @override
  Widget build(BuildContext context) {
    final zh = widget.zh;
    return AgcSettingsSection(
      title: zh ? '顶部信息条' : 'Top status bar',
      subtitle: zh
          ? AppText.ui('开关控制是否显示；右侧箭头或顶栏长按拖动调整顺序。电池显示总电压；电压项可选 1–8S、10S、12S、14S、18S 显示单节电压（自动模式按总压推断 S）。')
          : 'Toggle visibility. Use arrows to reorder. Battery shows pack voltage; Voltage can show per-cell voltage with 1–8S, 10S, 12S, 14S, 18S (Auto infers S from pack voltage).',
      children: [
        for (var i = 0; i < _order.length; i++)
          _TopBarMetricEditRow(
            key: ValueKey(_order[i]),
            isFirst: i == 0,
            isLast: i == _order.length - 1,
            metric: _order[i],
            title: _titles[_order[i]] ?? '',
            enabled: _enabled.contains(_order[i]),
            batteryS: _batteryS,
            zh: zh,
            onEnabled: (v) => _setEnabled(_order[i], v),
            onBatteryS: _setBatteryS,
            onMove: (delta) => _move(i, delta),
          ),
      ],
    );
  }
}

class _TopBarMetricEditRow extends StatelessWidget {
  const _TopBarMetricEditRow({
    super.key,
    required this.isFirst,
    required this.isLast,
    required this.metric,
    required this.title,
    required this.enabled,
    required this.batteryS,
    required this.zh,
    required this.onEnabled,
    required this.onBatteryS,
    required this.onMove,
  });

  final bool isFirst;
  final bool isLast;
  final TelemetryHudMetric metric;
  final String title;
  final bool enabled;
  final int batteryS;
  final bool zh;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<int> onBatteryS;
  final ValueChanged<int> onMove;

  String? _metricSubtitle(TelemetryHudMetric metric, bool zh) {
    switch (metric) {
      case TelemetryHudMetric.voltage:
        return zh
            ? AppText.ui('选 1–8S、10S、12S、14S、18S 或自动，顶栏显示单节电压')
            : 'Pick 1–8S, 10S, 12S, 14S, 18S or Auto for per-cell voltage';
      case TelemetryHudMetric.battery:
        return zh
            ? AppText.ui('顶栏显示总电压；手动 S 时按电压估算电量，自动时用飞控 SOC')
            : 'Pack voltage; manual S uses voltage-based SOC, auto uses FC SOC';
      case TelemetryHudMetric.throttle:
        return zh ? '飞控实际油门百分比' : 'Autopilot throttle percent';
      case TelemetryHudMetric.verticalSpeed:
        return zh ? '爬升/下降速度' : 'Climb / descent rate';
      case TelemetryHudMetric.homeDistance:
        return zh ? '到 Home 的水平距离' : 'Horizontal distance to Home';
      case TelemetryHudMetric.waypoint:
        return zh ? '当前航点剩余距离' : 'Distance to current waypoint';
      case TelemetryHudMetric.gpsHdop:
        return zh ? 'GPS 水平精度' : 'GPS horizontal accuracy';
      case TelemetryHudMetric.consumedMah:
        return zh ? '电池已消耗容量' : 'Battery capacity consumed';
      case TelemetryHudMetric.pitch:
        return zh ? '俯仰角' : 'Pitch angle';
      case TelemetryHudMetric.roll:
        return zh ? '横滚角' : 'Roll angle';
      case TelemetryHudMetric.rangefinder:
        return zh ? '测距仪离地高度' : 'Rangefinder AGL';
      case TelemetryHudMetric.xtrack:
        return zh ? '相对航线的横向偏差' : 'Cross-track error';
      case TelemetryHudMetric.cpuLoad:
        return zh ? '飞控主循环占用' : 'Autopilot CPU load';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = _metricSubtitle(metric, zh);
    final muted = enabled ? scheme.onSurfaceVariant : scheme.outline;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                TelemetryHudMetricMeta.icon(metric),
                size: 18,
                color: enabled ? AgcPalette.data : muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 32,
                child: Switch.adaptive(
                  value: enabled,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: onEnabled,
                ),
              ),
              _MoveArrow(
                icon: Icons.keyboard_arrow_up,
                enabled: !isFirst,
                onTap: () => onMove(-1),
              ),
              _MoveArrow(
                icon: Icons.keyboard_arrow_down,
                enabled: !isLast,
                onTap: () => onMove(1),
              ),
            ],
          ),
          if (metric == TelemetryHudMetric.voltage)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 26),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in BatterySHelper.options)
                    _SChip(
                      label: BatterySHelper.label(s, zh: zh),
                      selected: batteryS == s,
                      onTap: () => onBatteryS(s),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MoveArrow extends StatelessWidget {
  const _MoveArrow({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(
          icon,
          size: 22,
          color: enabled
              ? Theme.of(context).colorScheme.onSurface
              : Theme.of(context).colorScheme.outline,
        ),
      ),
    );
  }
}

class _SChip extends StatelessWidget {
  const _SChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? AgcPalette.data.withValues(alpha: 0.22)
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? AgcPalette.data : scheme.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: selected ? AgcPalette.data : scheme.onSurface,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// 遥测协议类型（保留供其他模块引用）
enum TelemetryProtocol {
  mavlink,
  crsf,
}
