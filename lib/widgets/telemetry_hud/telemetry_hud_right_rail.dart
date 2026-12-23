import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../../config/app_theme.dart';
import '../../theme/agc_tokens.dart';
import '../frosted_glass.dart';
import 'telemetry_hud_theme.dart';

/// HUD 模式右侧竖向工具条：飞行状态侧栏把手 + 任务规划 + 飞控设置。
class TelemetryHudRightRail extends StatelessWidget {
  const TelemetryHudRightRail({
    super.key,
    this.showFlightPanelHandle = true,
    this.showMissionPlanning = true,
    this.showFlightControlSettings = true,
    this.onOpenFlightPanel,
    this.onOpenMissionPlanning,
    this.onOpenFlightControlSettings,
    this.flightPanelTooltip,
    this.missionPlanningTooltip,
    this.flightControlSettingsTooltip,
  });

  final bool showFlightPanelHandle;
  final bool showMissionPlanning;
  final bool showFlightControlSettings;
  final VoidCallback? onOpenFlightPanel;
  final VoidCallback? onOpenMissionPlanning;
  final VoidCallback? onOpenFlightControlSettings;
  final String? flightPanelTooltip;
  final String? missionPlanningTooltip;
  final String? flightControlSettingsTooltip;

  static const double _railGap = 8;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final children = <Widget>[];
    if (showFlightPanelHandle) {
      children.add(
        _RailButton(
          tooltip: flightPanelTooltip ?? l10n.telemetryHudExpandFlightPanel,
          onTap: onOpenFlightPanel,
          width: TelemetryHudTheme.toolButtonSize,
          height: TelemetryHudTheme.toolButtonSize,
          borderRadius: AgcRadius.sm,
          child: Icon(
            Icons.view_sidebar_outlined,
            color: TelemetryHudTheme.cyan,
            size: 18,
          ),
        ),
      );
    }
    if (showMissionPlanning) {
      if (children.isNotEmpty) {
        children.add(const SizedBox(height: _railGap));
      }
      children.add(
        _RailButton(
          tooltip: missionPlanningTooltip ?? l10n.missionPlanning,
          onTap: onOpenMissionPlanning,
          width: TelemetryHudTheme.toolButtonSize,
          height: TelemetryHudTheme.toolButtonSize,
          borderRadius: AgcRadius.sm,
          child: Icon(
            Icons.route_outlined,
            color: TelemetryHudTheme.textPrimary,
            size: 18,
          ),
        ),
      );
    }
    if (showFlightControlSettings) {
      if (children.isNotEmpty) {
        children.add(const SizedBox(height: _railGap));
      }
      children.add(
        _RailButton(
          tooltip:
              flightControlSettingsTooltip ?? l10n.flightControlSettings,
          onTap: onOpenFlightControlSettings,
          width: TelemetryHudTheme.toolButtonSize,
          height: TelemetryHudTheme.toolButtonSize,
          borderRadius: AgcRadius.sm,
          child: Icon(
            Icons.flight,
            color: AgcPalette.flightControl,
            size: 18,
          ),
        ),
      );
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: children,
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.tooltip,
    required this.onTap,
    required this.width,
    required this.height,
    required this.borderRadius,
    required this.child,
  });

  final String tooltip;
  final VoidCallback? onTap;
  final double width;
  final double height;
  final double borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: FrostedGlassContainer(
        borderRadius: BorderRadius.circular(borderRadius),
        showBorder: true,
        borderColor: TelemetryHudTheme.chipBorder.withValues(alpha: 0.8),
        backgroundColor: FrostedGlassTheme.of(context).buttonBackground,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(borderRadius),
            onTap: onTap,
            child: SizedBox(
              width: width,
              height: height,
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
}
