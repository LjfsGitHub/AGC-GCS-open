import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../../models/telemetry_data.dart';
import '../../providers/telemetry_provider.dart';
import '../../providers/telemetry_speed_unit_provider.dart';
import '../../screens/dtu/dtu_tracking_shell_screen.dart';
import '../../screens/video_settings_screen.dart';
import '../../config/app_theme.dart';
import '../../utils/flight_duration_tracker.dart';
import '../../utils/mission_current_display.dart';
import '../flight_mode_dialog.dart';
import '../frosted_glass.dart';
import 'telemetry_hud_models.dart';
import 'telemetry_hud_top_bar.dart';
import 'telemetry_hud_theme.dart';
import '../../utils/app_text.dart';
import '../../theme/agc_tokens.dart';

enum _TelemetryHudSideTab { flight, system, video, dtu }

/// 高保真右侧遥测面板（飞行状态 / 系统状态 / 视频设置 Tab）。
class TelemetryHudSidePanel extends StatefulWidget {
  const TelemetryHudSidePanel({
    super.key,
    required this.stats,
    required this.callbacks,
    this.isFollowing = false,
    this.compact = true,
    this.onCollapse,
  });

  final TelemetryHudFlightStats stats;
  final TelemetryHudCallbacks callbacks;
  final bool isFollowing;
  final bool compact;
  final VoidCallback? onCollapse;

  @override
  State<TelemetryHudSidePanel> createState() => _TelemetryHudSidePanelState();
}

class _TelemetryHudSidePanelState extends State<TelemetryHudSidePanel> {
  _TelemetryHudSideTab _tab = _TelemetryHudSideTab.flight;

  void _ensureTabValid(bool showDtuTab) {
    if (!showDtuTab && _tab == _TelemetryHudSideTab.dtu) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _tab = _TelemetryHudSideTab.flight);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    TelemetryHudTheme.applyBrightness(Theme.of(context).brightness);
    final glass = FrostedGlassTheme.of(context);
    final chipBorder = TelemetryHudTheme.chipBorder.withValues(alpha: 0.8);
    // 2026-11-30 G2-4：原来 Consumer 包住整块面板（含毛玻璃容器 + TabHeader），
    // 遥测每次 notify（critical 16ms）都重建毛玻璃 + 12~15 行。改为两层：
    //   外层只订阅 isDtuLink（极低频），容器/TabHeader 不再随遥测重建；
    //   内层 _PanelRows 用 digest 订阅，值真变化才重建行列表。
    return Selector<TelemetryProvider, bool>(
      selector: (_, provider) => provider.connectionService.isDtuLink,
      builder: (context, showDtuTab, _) {
        _ensureTabValid(showDtuTab);
        return Material(
          color: Colors.transparent,
          child: FrostedGlassContainer(
            borderRadius:
                BorderRadius.circular(TelemetryHudTheme.panelRadius),
            showBorder: true,
            borderColor: chipBorder,
            backgroundColor: glass.buttonBackground,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TabHeader(
                  tab: _tab,
                  showDtuTab: showDtuTab,
                  onChanged: (t) => setState(() => _tab = t),
                  onCollapse: widget.onCollapse,
                ),
                Expanded(
                  child: switch (_tab) {
                    _TelemetryHudSideTab.dtu when showDtuTab =>
                      DtuTrackingShellScreen(
                        embedded: true,
                        onClose: () => setState(
                          () => _tab = _TelemetryHudSideTab.flight,
                        ),
                      ),
                    _TelemetryHudSideTab.video =>
                      const VideoSettingsScreen(embedded: true),
                    _ => _PanelRows(
                        stats: widget.stats,
                        callbacks: widget.callbacks,
                        flightTab: _tab == _TelemetryHudSideTab.flight,
                      ),
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

}

/// 行列表：只在显示值摘要变化时重建。
/// _telemetryData 是就地修改的同一对象（引用不变），不能直接 Selector 选对象，
/// 必须选字符串 digest（2026-11-30 G2-4）。
class _PanelRows extends StatelessWidget {
  const _PanelRows({
    required this.stats,
    required this.callbacks,
    required this.flightTab,
  });

  final TelemetryHudFlightStats stats;
  final TelemetryHudCallbacks callbacks;
  final bool flightTab;

  static String _digest(TelemetryProvider p) {
    final t = p.telemetryData;
    final buf = StringBuffer()
      ..write(t.missionCurrent)
      ..write('|')
      ..write(t.missionCount)
      ..write('|')
      ..write(t.videoRssi)
      ..write('|')
      ..write(t.crsfDownlinkRssiDbm)
      ..write('|')
      ..write(t.crsfUplinkRssi1Dbm)
      ..write('|')
      ..write(t.lq)
      ..write('|')
      ..write(t.rssi)
      ..write('|')
      ..write(t.linkQualityGcs)
      ..write('|')
      ..write(t.latitude.toStringAsFixed(5))
      ..write('|')
      ..write(t.longitude.toStringAsFixed(5))
      ..write('|')
      ..write(t.satellitesVisible)
      ..write('|')
      ..write(t.gpsFixType)
      ..write('|')
      ..write(t.gpsEph.toStringAsFixed(1))
      ..write('|')
      ..write((t.voltage * 10).round())
      ..write('|')
      ..write((t.current * 10).round())
      ..write('|')
      ..write(p.isArmedForDisplay)
      ..write('|')
      ..write(t.load)
      ..write('|')
      ..write(t.flightMode)
      ..write('|')
      ..write(t.mavType);
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, String>(
      selector: (_, p) => _digest(p),
      builder: (context, digest, _) {
        final provider = context.read<TelemetryProvider>();
        return ListView(
          clipBehavior: Clip.none,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          children: flightTab
              ? _SidePanelRowBuilders.flight(
                  context, provider.telemetryData, provider, stats, callbacks)
              : _SidePanelRowBuilders.system(
                  context, provider.telemetryData, provider, stats, callbacks),
        );
      },
    );
  }
}

/// 把原 State 里的行构建方法提升为静态，供 [_PanelRows] 复用。
/// 保持原有行内容与顺序不变。
class _SidePanelRowBuilders {
  static List<Widget> flight(BuildContext context, TelemetryData t,
      TelemetryProvider provider, TelemetryHudFlightStats stats,
      TelemetryHudCallbacks callbacks) {
    final l10n = AppLocalizations.of(context)!;
    final wpProgress = MissionCurrentDisplay.formatProgress(
      t.missionCurrent,
      t.missionCount,
    );
    final rcDbm = t.crsfDownlinkRssiDbm ?? t.crsfUplinkRssi1Dbm;
    return [
      _DataRow(
        icon: Icons.place_outlined,
        label: l10n.waypoint,
        value: wpProgress,
      ),
      if (stats.remainingDistanceKm != null)
        _DataRow(
          icon: Icons.straighten,
          label: l10n.telemetryHudRemainingDistance,
          value: '${stats.remainingDistanceKm!.toStringAsFixed(2)} km',
        ),
      if (stats.etaSeconds != null)
        _DataRow(
          icon: Icons.schedule,
          label: l10n.telemetryHudEstimatedTime,
          value: _formatEtaStatic(stats.etaSeconds!),
        ),
      _DataRow(
        icon: Icons.timeline,
        label: l10n.telemetryHudTotalDistance,
        value: '${stats.totalDistanceKm.toStringAsFixed(2)} km',
      ),
      _DataRow(
        icon: Icons.timer_outlined,
        label: Localizations.localeOf(context)
                .languageCode
                .toLowerCase()
                .startsWith('zh')
            ? AppText.ui('总时间')
            : 'Flight time',
        value: FlightDurationTracker.format(
          Duration(seconds: stats.totalFlightSeconds),
        ),
      ),
      _DataRow(
        icon: Icons.terrain,
        label: l10n.telemetryHudMaxAltitude,
        value: '${stats.maxAltitudeM.toStringAsFixed(0)} m',
      ),
      _DataRow(
        icon: Icons.speed,
        label: l10n.telemetryHudMaxSpeed,
        value: TelemetrySpeedUnitProvider.formatMs(
          stats.maxSpeedMs,
          context.watch<TelemetrySpeedUnitProvider>().unit,
        ),
      ),
      _DataRow(
        icon: Icons.videocam_outlined,
        label: l10n.telemetryHudVideoSignal,
        value: t.videoRssi > 0 ? '${t.videoRssi}%' : '--',
        trailing: _MiniBars(telemetryHudSignalBars(t.videoRssi)),
      ),
      _DataRow(
        icon: Icons.settings_remote,
        label: l10n.telemetryHudRcSignal,
        value: rcDbm != null
            ? '$rcDbm dBm'
            : (t.lq > 0 ? 'LQ ${t.lq}%' : (t.rssi > 0 ? 'RSSI ${t.rssi}' : '--')),
        trailing: _MiniBars(telemetryHudSignalBars(telemetryHudRcQuality(t))),
      ),
      _LinkQualityRow(
        label: l10n.telemetryHudLinkQuality,
        percent: t.linkQualityGcs > 0 ? t.linkQualityGcs : t.lq,
      ),
      _DataRow(
        icon: Icons.explore_outlined,
        label: l10n.latitude,
        value: (t.latitude == 0.0 && t.longitude == 0.0)
            ? '--'
            : t.latitude.toStringAsFixed(7),
      ),
      _DataRow(
        icon: Icons.explore,
        label: l10n.longitude,
        value: (t.latitude == 0.0 && t.longitude == 0.0)
            ? '--'
            : t.longitude.toStringAsFixed(7),
      ),
    ];
  }

  static List<Widget> system(BuildContext context, TelemetryData t,
      TelemetryProvider provider, TelemetryHudFlightStats stats,
      TelemetryHudCallbacks callbacks) {
    final l10n = AppLocalizations.of(context)!;
    return [
      _DataRow(
        icon: Icons.satellite_alt,
        label: 'GPS',
        value: '${t.satellitesVisible} · ${telemetryHudGpsFixLabel(t)}',
      ),
      _DataRow(
          icon: Icons.gps_fixed,
          label: l10n.telemetryHudGpsEph,
          value: t.gpsEph.toStringAsFixed(1)),
      _DataRow(
        icon: Icons.bolt,
        label: l10n.voltage,
        value: '${t.voltage.toStringAsFixed(1)} V',
      ),
      _DataRow(
        icon: Icons.electric_meter,
        label: l10n.telemetryHudCurrent,
        value: '${t.current.toStringAsFixed(1)} A',
      ),
      _DataRow(
        icon: provider.isArmedForDisplay ? Icons.lock_open : Icons.lock,
        label: l10n.armStatus,
        value: provider.isArmedForDisplay
            ? l10n.telemetryHudArmLabel
            : l10n.telemetryHudDisarmLabel,
        onTap: callbacks.onLockTap,
        trailing: Icon(
          Icons.chevron_right,
          size: 16,
          color: TelemetryHudTheme.textPrimary,
        ),
      ),
      _DataRow(icon: Icons.memory, label: l10n.moreDataCpuLoad, value: '${t.load}%'),
      _DataRow(
        icon: Icons.flight,
        label: l10n.flightMode,
        value: FlightModeItem.getDisplayLabelForModeName(
          t.flightMode,
          context,
          mavType: t.mavType,
        ),
      ),
    ];
  }

  static String _formatEtaStatic(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}

class _TabHeader extends StatelessWidget {
  const _TabHeader({
    required this.tab,
    required this.onChanged,
    required this.showDtuTab,
    this.onCollapse,
  });

  final _TelemetryHudSideTab tab;
  final ValueChanged<_TelemetryHudSideTab> onChanged;
  final bool showDtuTab;
  final VoidCallback? onCollapse;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _TabChip(
                    label: l10n.flightStatus,
                    selected: tab == _TelemetryHudSideTab.flight,
                    onTap: () => onChanged(_TelemetryHudSideTab.flight),
                  ),
                  const SizedBox(width: 14),
                  _TabChip(
                    label: l10n.systemStatus,
                    selected: tab == _TelemetryHudSideTab.system,
                    onTap: () => onChanged(_TelemetryHudSideTab.system),
                  ),
                  const SizedBox(width: 14),
                  _TabChip(
                    label: l10n.videoSettings,
                    selected: tab == _TelemetryHudSideTab.video,
                    onTap: () => onChanged(_TelemetryHudSideTab.video),
                  ),
                  if (showDtuTab) ...[
                    const SizedBox(width: 14),
                    _TabChip(
                      label: l10n.telemetryHudDtuTrackingTab,
                      selected: tab == _TelemetryHudSideTab.dtu,
                      onTap: () => onChanged(_TelemetryHudSideTab.dtu),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (onCollapse != null)
            Tooltip(
              message: l10n.telemetryHudCollapse,
              child: InkWell(
                borderRadius: BorderRadius.circular(AgcRadius.lg),
                onTap: onCollapse,
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: Icon(
                    Icons.chevron_right,
                    color: TelemetryHudTheme.textPrimary,
                    size: 20,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: TelemetryHudTheme.textPrimary,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: 2,
            width: 48,
            color: selected ? TelemetryHudTheme.cyan : Colors.transparent,
          ),
        ],
      ),
    );
  }
}

class _DataRow extends StatelessWidget {
  const _DataRow({
    required this.label,
    required this.value,
    this.trailing,
    this.icon,
    this.onTap,
  });

  final String label;
  final String value;
  final Widget? trailing;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: TelemetryHudTheme.textPrimary),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: TelemetryHudTheme.textPrimary,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  color: TelemetryHudTheme.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: onTap == null
          ? row
          : Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: row,
                ),
              ),
            ),
    );
  }
}

class _LinkQualityRow extends StatelessWidget {
  const _LinkQualityRow({required this.label, required this.percent});

  final String label;
  final int percent;

  @override
  Widget build(BuildContext context) {
    final p = percent.clamp(0, 100);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  color: TelemetryHudTheme.textPrimary,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              Text(
                '$p%',
                style: TextStyle(
                  color: TelemetryHudTheme.textPrimary,
                  fontSize: AgcType.bodySmall,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(AgcRadius.xs),
            child: LinearProgressIndicator(
              value: p / 100,
              minHeight: 5,
              backgroundColor: TelemetryHudTheme.chipBorder,
              color: TelemetryHudTheme.cyan,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBars extends StatelessWidget {
  const _MiniBars(this.bars);
  final int bars;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(4, (i) {
        return Container(
          width: 3,
          height: 8 + i * 2.0,
          margin: const EdgeInsets.only(left: 2),
          decoration: BoxDecoration(
            color: i < bars
                ? TelemetryHudTheme.signalGood
                : TelemetryHudTheme.chipBorder,
            borderRadius: BorderRadius.circular(1),
          ),
        );
      }),
    );
  }
}
