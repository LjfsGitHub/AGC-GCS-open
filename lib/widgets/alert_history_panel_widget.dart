import 'package:flutter/material.dart';
import '../models/alert_info.dart';
import '../config/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../utils/statustext_localizer.dart';
import 'frosted_glass.dart';
import 'telemetry_hud/telemetry_hud_theme.dart';

/// 历史报警面板的皮肤。
///
/// [glass] 是地面站地图浮层用的毛玻璃（默认，行为完全不变）；
/// [surface] 是浅色 / 深色设置页卡片内嵌用的实底皮肤，宽度自适应、
/// 高度由调用方给，且不渲染清空按钮（避免误清全局单例历史）。
enum AlertHistoryPanelVariant { glass, surface }

/// 历史报警面板组件（独立显示在状态栏外）
class AlertHistoryPanelWidget extends StatelessWidget {
  final List<AlertInfo> alerts;
  final VoidCallback? onClearAlerts;
  final AlertHistoryPanelVariant variant;

  /// 仅 [AlertHistoryPanelVariant.surface] 生效：是否显示清空按钮。
  /// [glass] 分支始终按原有逻辑渲染。
  final bool showClearButton;

  /// 仅 [surface] 生效：面板最大宽 / 固定高度。null 表示不限宽 / 不限高。
  final double? maxWidth;
  final double? maxHeight;

  const AlertHistoryPanelWidget({
    super.key,
    this.alerts = const [],
    this.onClearAlerts,
    this.variant = AlertHistoryPanelVariant.glass,
    this.showClearButton = true,
    this.maxWidth,
    this.maxHeight,
  });

  @override
  Widget build(BuildContext context) {
    // surface 皮肤独立于毛玻璃分支，glass 的默认外观与交互保持零改动。
    if (variant == AlertHistoryPanelVariant.surface) {
      return _buildSurface(context);
    }
    TelemetryHudTheme.applyBrightness(Theme.of(context).brightness);
    final glass = FrostedGlassTheme.of(context);
    final loc = AppLocalizations.of(context)!;
    // 与顶栏 _MetricChip 同一套：毛玻璃底 + HUD 浅描边。
    final chipBorder = TelemetryHudTheme.chipBorder.withValues(alpha: 0.8);
    final screenHeight = MediaQuery.of(context).size.height;
    final availableHeight = screenHeight - 120;
    final maxHeight = availableHeight.clamp(200.0, screenHeight - 20);

    if (alerts.isEmpty) {
      return FrostedGlassContainer(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        showBorder: true,
        borderColor: chipBorder,
        backgroundColor: glass.buttonBackground,
        padding: const EdgeInsets.all(8),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 267),
          child: Text(
            loc.alertHistoryEmpty,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: AgcType.bodySmall,
            ),
          ),
        ),
      );
    }

    return FrostedGlassContainer(
      borderRadius: BorderRadius.circular(AgcRadius.md),
      showBorder: true,
      borderColor: chipBorder,
      backgroundColor: glass.buttonBackground,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 267),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      loc.alertHistoryTitle,
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.delete,
                      size: 20,
                      color: glass.iconColor,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: onClearAlerts,
                    tooltip: loc.alertHistoryClearTooltip,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...() {
                final filteredAlerts = alerts
                    .where((alert) => alert.source == 'STATUSTEXT')
                    .toList();

                final sortedAlerts = List<AlertInfo>.from(filteredAlerts);
                sortedAlerts
                    .sort((a1, a2) => a2.timestamp.compareTo(a1.timestamp));

                return sortedAlerts.asMap().entries.map((entry) {
                  final index = entry.key;
                  final alert = entry.value;

                  final t = alert.timestamp;
                  final timeText =
                      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

                  return Padding(
                    padding: EdgeInsets.only(
                        bottom: index < sortedAlerts.length - 1 ? 8 : 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(AgcRadius.sm),
                        border: Border.all(color: chipBorder),
                      ),
                      child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: glass.iconBackground,
                            borderRadius: BorderRadius.circular(AgcRadius.xs),
                          ),
                          child: Icon(
                            alert.severityIcon,
                            size: 12,
                            color: Color(alert.severityColor),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                StatusTextLocalizer.localize(
                                  alert.text,
                                  loc: loc,
                                ),
                                style: TextStyle(
                                  color: glass.textPrimary,
                                  fontSize: AgcType.bodySmall,
                                ),
                                overflow: TextOverflow.visible,
                                softWrap: true,
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    timeText,
                                    style: TextStyle(
                                      color: glass.textSecondary,
                                      fontSize: AgcType.micro,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    alert.severityTextLocalized(loc),
                                    style: TextStyle(
                                      color: Color(alert.severityColor),
                                      fontSize: AgcType.micro,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    ),
                  );
                }).toList();
              }(),
            ],
          ),
        ),
      ),
    );
  }

  /// 设置页卡片内的实底皮肤：宽度自适应、固定高度内部滚动、等级色随主题，
  /// 且不依赖 FrostedGlassTheme / TelemetryHudTheme。
  Widget _buildSurface(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final filtered = alerts
        .where((alert) => alert.source == 'STATUSTEXT')
        .toList()
      ..sort((a1, a2) => a2.timestamp.compareTo(a1.timestamp));
    final primary = AgcSurface.textPrimary(context);
    final secondary = AgcSurface.textSecondary(context);

    Widget body = Container(
      width: double.infinity,
      constraints: BoxConstraints(maxWidth: maxWidth ?? double.infinity),
      decoration: BoxDecoration(
        color: AgcSurface.panelElevated(context),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: AgcSurface.line(context)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AgcSpacing.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.history, size: 15, color: secondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    loc.alertHistoryTitle,
                    style: TextStyle(
                      color: primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${filtered.length}',
                  style: TextStyle(color: secondary, fontSize: 11),
                ),
                if (showClearButton && onClearAlerts != null)
                  IconButton(
                    icon: Icon(Icons.delete, size: 18, color: secondary),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: onClearAlerts,
                    tooltip: loc.alertHistoryClearTooltip,
                  ),
              ],
            ),
            const SizedBox(height: AgcSpacing.sm),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  loc.alertHistoryEmpty,
                  style: TextStyle(color: secondary, fontSize: AgcType.bodySmall),
                ),
              )
            else
              for (var i = 0; i < filtered.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                      bottom: i < filtered.length - 1 ? 6 : 0),
                  child: _surfaceAlertTile(context, filtered[i], loc),
                ),
          ],
        ),
      ),
    );

    if (maxHeight != null) {
      body = SizedBox(height: maxHeight, child: body);
    }
    return body;
  }

  Widget _surfaceAlertTile(
    BuildContext context,
    AlertInfo alert,
    AppLocalizations loc,
  ) {
    final primary = AgcSurface.textPrimary(context);
    final secondary = AgcSurface.textSecondary(context);
    final color = _surfaceSeverityColor(context, alert.severity);
    final t = alert.timestamp;
    final timeText =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: AgcSurface.panel(context),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: AgcSurface.line(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Icon(alert.severityIcon, size: 13, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  StatusTextLocalizer.localize(alert.text, loc: loc),
                  style: TextStyle(color: primary, fontSize: AgcType.bodySmall),
                  softWrap: true,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Text(timeText,
                        style: TextStyle(color: secondary, fontSize: AgcType.micro)),
                    const SizedBox(width: 8),
                    Text(
                      alert.severityTextLocalized(loc),
                      style: TextStyle(
                        color: color,
                        fontSize: AgcType.micro,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// glass 皮肤的 INFO 是纯绿 #00FF00，在浅色设置页几乎不可读；
  /// surface 皮肤按主题换成可读的深 / 浅绿。
  static Color _surfaceSeverityColor(BuildContext context, int severity) {
    if (severity <= 3) return AgcStatus.danger;
    if (severity == 4) return AgcStatus.warning;
    if (severity == 5) return AgcStatus.info;
    return Theme.of(context).brightness == Brightness.light
        ? const Color(0xFF1E7F45)
        : const Color(0xFF63D69A);
  }
}
