import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../frosted_glass.dart';
import 'telemetry_hud_theme.dart';
import '../../theme/agc_tokens.dart';

/// 地图左侧浮层工具（定位 / 跟随飞机）。
class TelemetryHudMapTools extends StatelessWidget {
  const TelemetryHudMapTools({
    super.key,
    this.onLocate,
    this.onFollowToggle,
    this.isFollowing = false,
    this.top = 0,
    this.left = TelemetryHudTheme.toolLeft,
  });

  final VoidCallback? onLocate;
  final VoidCallback? onFollowToggle;
  final bool isFollowing;
  final double top;
  final double left;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return Positioned(
      left: left,
      top: top,
      child: Column(
        children: [
          _ToolButton(
            icon: Icons.my_location,
            tooltip: loc.locate,
            onTap: onLocate,
          ),
          const SizedBox(height: TelemetryHudTheme.toolGap),
          _ToolButton(
            icon: Icons.flight,
            tooltip: isFollowing ? loc.closeFollow : loc.followAircraft,
            onTap: onFollowToggle,
            isActive: isFollowing,
          ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.isActive = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return Tooltip(
      message: tooltip,
      child: FrostedGlassContainer(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        showBorder: true,
        borderColor: isActive
            ? TelemetryHudTheme.cyan
            : TelemetryHudTheme.chipBorder,
        backgroundColor: isActive
            ? TelemetryHudTheme.cyan.withValues(alpha: 0.18)
            : glass.buttonBackground,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            child: SizedBox(
              width: TelemetryHudTheme.toolButtonSize,
              height: TelemetryHudTheme.toolButtonSize,
              child: Icon(
                icon,
                color: isActive
                    ? TelemetryHudTheme.cyan
                    : TelemetryHudTheme.textPrimary,
                size: 18,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 手机遥测：左上「返回枢纽」大圆按钮（对齐设计稿）。
class TelemetryHudBackHubButton extends StatelessWidget {
  const TelemetryHudBackHubButton({
    super.key,
    required this.onBack,
    required this.label,
    this.top,
    this.bottom,
    this.left = TelemetryHudTheme.toolLeft,
  });

  final VoidCallback onBack;
  final String label;
  final double? top;
  final double? bottom;
  final double left;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      bottom: bottom,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FrostedGlassContainer(
            borderRadius: BorderRadius.circular(
              TelemetryHudTheme.backButtonSize / 2,
            ),
            showBorder: true,
            borderColor: TelemetryHudTheme.cyan,
            borderWidth: 2,
            backgroundColor: FrostedGlassTheme.of(context).buttonBackground,
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onBack,
                child: SizedBox(
                  width: TelemetryHudTheme.backButtonSize,
                  height: TelemetryHudTheme.backButtonSize,
                  child: Icon(
                    Icons.arrow_back,
                    color: TelemetryHudTheme.textPrimary,
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            label,
            style: TextStyle(
              color: TelemetryHudTheme.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
