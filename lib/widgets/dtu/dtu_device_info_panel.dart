import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/dtu_tracking_provider.dart';
import '../../utils/dtu_link_health.dart';
import 'dtu_live_telemetry_chart.dart';
import '../../utils/app_text.dart';
import '../../theme/agc_tokens.dart';

/// 竞品式三列设备信息面板（支持紧凑模式）。
class DtuDeviceInfoPanel extends StatelessWidget {
  final bool compact;

  const DtuDeviceInfoPanel({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Consumer<DtuTrackingProvider>(
      builder: (context, p, _) {
        final fcUpdated = p.fcLastUpdateTime();
        final fcTimeStr = fcUpdated != null
            ? '${fcUpdated.hour.toString().padLeft(2, '0')}:'
                '${fcUpdated.minute.toString().padLeft(2, '0')}:'
                '${fcUpdated.second.toString().padLeft(2, '0')}'
            : '-';
        final modUpdated = p.moduleLastUpdateTime();
        final modTimeStr = modUpdated != null
            ? '${modUpdated.hour.toString().padLeft(2, '0')}:'
                '${modUpdated.minute.toString().padLeft(2, '0')}:'
                '${modUpdated.second.toString().padLeft(2, '0')}'
            : '-';
        final dist = p.distanceToDeviceM;
        final distStr = dist != null ? '${dist.toStringAsFixed(2)}m' : '-';
        final fcPos = p.resolveFcPosition();
        final modPos = p.resolveModulePosition();
        final moduleVoltageStr = p.dtuModuleVoltageV() > 0
            ? '${p.dtuModuleVoltageV().toStringAsFixed(2)}V'
            : '-';
        final moduleCsq = p.dtuModuleCsq();
        final moduleSignalStr = moduleCsq == null
            ? '-'
            : '$moduleCsq (${p.dtuModuleSignalPct().toStringAsFixed(0)}%)';
        final moduleBatteryPct = p.dtuModuleBatteryPct();
        final moduleBatteryStr = moduleBatteryPct > 0
            ? '${moduleBatteryPct.toStringAsFixed(0)}%'
            : '-';

        final scheme = Theme.of(context).colorScheme;
        final labelStyle = TextStyle(
          fontSize: compact ? 8 : 11,
          color: scheme.onSurfaceVariant,
          height: 1.0,
        );
        final valueStyle = TextStyle(
          fontSize: compact ? 9 : 13,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
          height: 1.0,
        );
        final toggleStyle = TextStyle(
          fontSize: compact ? 10 : 12,
          color: Theme.of(context).colorScheme.primary,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.deviceDisplayName.isNotEmpty
                            ? p.deviceDisplayName
                            : AppText.ui('未选择设备'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    _OnlineBadge(provider: p),
                  ],
                ),
              ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 16,
                vertical: compact ? 2 : 0,
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => p.setShowInfoPanel(!p.showInfoPanel),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        p.showInfoPanel ? '隐藏信息' : AppText.ui('显示信息'),
                        style: toggleStyle,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => p.setShowChart(!p.showChart),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        p.showChart ? '隐藏图表' : AppText.ui('显示图表'),
                        style: toggleStyle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (p.showInfoPanel)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _InfoSection(
                      title: AppText.tr('飞控', 'Flight controller'),
                      compact: compact,
                      labelStyle: labelStyle,
                      valueStyle: valueStyle,
                      rows: [
                        _InfoCell(AppText.ui('移动时速'), '${p.currentSpeedKmh().toStringAsFixed(0)}km'),
                        _InfoCell(AppText.ui('海拔高度'), p.isTelemetryRich
                            ? '${p.currentAltitudeM().toStringAsFixed(2)}m'
                            : '-'),
                        _InfoCell(AppText.ui('距离设备'), distStr),
                        _InfoCell(AppText.ui('电池余量'), p.isTelemetryRich || p.currentBatteryPct() > 0
                            ? '${p.currentBatteryPct().toStringAsFixed(0)}%'
                            : '-'),
                        _InfoCell(AppText.ui('电池电压'), p.currentVoltageV() > 0
                            ? '${p.currentVoltageV().toStringAsFixed(2)}V'
                            : '-'),
                        _InfoCell(AppText.ui('信号强度'), p.currentSignalPct() > 0
                            ? '${p.currentSignalPct().toStringAsFixed(0)}%'
                            : '-'),
                        _InfoCell(AppText.ui('卫星数量'), p.isTelemetryRich
                            ? '${p.currentSatellites()}${AppText.ui('颗')}'
                            : '-'),
                        _InfoCell(AppText.ui('当日极速'), '${p.stats.todayMaxSpeedKmh.toStringAsFixed(2)}km'),
                        _InfoCell(AppText.ui('定位类型'), p.fcGpsFixTypeLabel()),
                        _InfoCell(AppText.ui('更新时间'), fcTimeStr),
                        _InfoCell(AppText.ui('经度'), fcPos != null ? fcPos.$2.toStringAsFixed(7) : '-'),
                        _InfoCell(AppText.ui('纬度'), fcPos != null ? fcPos.$1.toStringAsFixed(8) : '-'),
                      ],
                    ),
                    SizedBox(height: compact ? 4 : 8),
                    _InfoSection(
                      title: AppText.tr('模块', 'Module'),
                      compact: compact,
                      labelStyle: labelStyle,
                      valueStyle: valueStyle,
                      rows: [
                        _InfoCell(AppText.ui('模块电量'), moduleBatteryStr),
                        _InfoCell(AppText.ui('模块电压'), moduleVoltageStr),
                        _InfoCell(AppText.ui('模块信号'), moduleSignalStr),
                        _InfoCell(AppText.ui('当日行程'), '${p.stats.todayDistanceKm.toStringAsFixed(2)}km'),
                        _InfoCell(AppText.ui('累计行程'), '${p.stats.totalDistanceKm.toStringAsFixed(2)}km'),
                        _InfoCell(AppText.ui('定位类型'), p.moduleGpsSourceLabel()),
                        _InfoCell(AppText.ui('更新时间'), modTimeStr),
                        _InfoCell(AppText.ui('经度'), modPos != null ? modPos.$2.toStringAsFixed(7) : '-'),
                        _InfoCell(AppText.ui('纬度'), modPos != null ? modPos.$1.toStringAsFixed(8) : '-'),
                      ],
                    ),
                  ],
                ),
              ),
            if (p.showChart)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 6 : 12,
                  compact ? 2 : 0,
                  compact ? 6 : 12,
                  compact ? 4 : 12,
                ),
                child: DtuLiveTelemetryChart(
                  provider: p,
                  sparseMode: !p.isTelemetryRich,
                  compact: compact,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _OnlineBadge extends StatelessWidget {
  final DtuTrackingProvider provider;
  const _OnlineBadge({required this.provider});

  @override
  Widget build(BuildContext context) {
    final binding = provider.selectedBinding;
    final online = binding != null &&
        DtuLinkHealth.fromBinding(
          dtuOnline: binding.dtuOnline,
          dtuStale: binding.dtuStale,
        ).isResponsive;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: online ? Colors.green : Colors.grey,
        borderRadius: BorderRadius.circular(AgcRadius.xs),
      ),
      child: Text(
        online ? '在线' : AppText.ui('离线'),
        style: const TextStyle(color: Colors.white, fontSize: AgcType.bodySmall),
      ),
    );
  }
}

class _InfoCell {
  final String label;
  final String value;
  const _InfoCell(this.label, this.value);
}

class _InfoSection extends StatelessWidget {
  final String title;
  final List<_InfoCell> rows;
  final bool compact;
  final TextStyle labelStyle;
  final TextStyle valueStyle;

  const _InfoSection({
    required this.title,
    required this.rows,
    required this.compact,
    required this.labelStyle,
    required this.valueStyle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.only(
            left: compact ? 2 : 4,
            bottom: compact ? 2 : 4,
          ),
          child: Text(
            title,
            style: TextStyle(
              fontSize: compact ? 9 : 12,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
              height: 1.0,
            ),
          ),
        ),
        _InfoGrid(
          compact: compact,
          labelStyle: labelStyle,
          valueStyle: valueStyle,
          rows: rows,
        ),
      ],
    );
  }
}

class _InfoGrid extends StatelessWidget {
  final List<_InfoCell> rows;
  final bool compact;
  final TextStyle labelStyle;
  final TextStyle valueStyle;

  const _InfoGrid({
    required this.rows,
    required this.compact,
    required this.labelStyle,
    required this.valueStyle,
  });

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          childAspectRatio: 4.8,
          crossAxisSpacing: 2,
          mainAxisSpacing: 0,
        ),
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final c = rows[i];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: RichText(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                children: [
                  TextSpan(text: c.label, style: labelStyle),
                  TextSpan(text: ' ', style: labelStyle),
                  TextSpan(text: c.value, style: valueStyle),
                ],
              ),
            ),
          );
        },
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 1.35,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final c = rows[i];
        return Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                c.label,
                style: labelStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                c.value,
                style: valueStyle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        );
      },
    );
  }
}
