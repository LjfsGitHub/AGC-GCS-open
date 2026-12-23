import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/telemetry_provider.dart';
import '../config/app_theme.dart';
import 'telemetry_hud/telemetry_hud_theme.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 主界面载具 / SYS ID 选择器（HUD 与经典顶栏共用）。
class TelemetryVehicleSelector extends StatelessWidget {
  const TelemetryVehicleSelector({
    super.key,
    this.hudStyle = false,
    this.glass,
  });

  final bool hudStyle;
  final FrostedGlassTheme? glass;

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, String>(
      selector: (_, p) => p.vehicleSelectorDigest,
      builder: (context, _, __) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        if (!provider.shouldShowVehicleSelector) {
          return const SizedBox.shrink();
        }

        final options = provider.vehicleSelectorOptions;
        final activeKey = provider.activeDisplayVehicleKey;
        final activeLabel = options
            .where((o) => o.$1 == activeKey)
            .map((o) => o.$2)
            .firstOrNull;

        return PopupMenuButton<String>(
          padding: EdgeInsets.zero,
          offset: Offset(0, hudStyle ? 34 : 32),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AgcRadius.sm)),
          color: hudStyle
              ? TelemetryHudTheme.topBarBg
              : (glass?.controlBackground ?? const Color(0xFF1E1E1E)),
          tooltip: AppText.tr('选择 SYS ID', 'Select SYS ID'),
          onSelected: (key) async {
            await provider.selectDisplayVehicleByKey(
              key,
              allowAutomaticParameterLoad: false,
            );
          },
          itemBuilder: (context) => options
              .map(
                (o) => PopupMenuItem<String>(
                  value: o.$1,
                  child: Row(
                    children: [
                      if (o.$1 == activeKey)
                        Icon(
                          Icons.check,
                          size: 16,
                          color: hudStyle
                              ? TelemetryHudTheme.cyan
                              : (glass?.iconColor ?? Colors.white70),
                        )
                      else
                        const SizedBox(width: 16),
                      const SizedBox(width: 8),
                      Text(
                        o.$2,
                        style: TextStyle(
                          fontSize: 13,
                          color: hudStyle
                              ? TelemetryHudTheme.textPrimary
                              : (glass?.textPrimary ?? Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
          child: hudStyle
              ? _HudVehicleChip(label: activeLabel ?? 'SYS')
              : _ClassicVehicleChip(
                  label: activeLabel ?? 'SYS',
                  glass: glass,
                ),
        );
      },
    );
  }
}

class _HudVehicleChip extends StatelessWidget {
  const _HudVehicleChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final accent = TelemetryHudTheme.cyan;
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 0),
      constraints: const BoxConstraints(minHeight: 24),
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border(
          right: BorderSide(
            color: TelemetryHudTheme.chipBorder.withValues(alpha: 0.75),
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: accent.withValues(alpha: 0.75)),
            ),
            child: Icon(Icons.hub_outlined, size: 11, color: accent),
          ),
          const SizedBox(width: 4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: TelemetryHudTheme.textPrimary,
                  fontSize: AgcType.micro,
                  fontWeight: FontWeight.w500,
                  height: 1.0,
                ),
              ),
              Text(
                'SYS ID',
                style: TextStyle(
                  color: TelemetryHudTheme.labelMuted,
                  fontSize: 8,
                  height: 1.0,
                ),
              ),
            ],
          ),
          const SizedBox(width: 2),
          Icon(
            Icons.arrow_drop_down,
            size: 14,
            color: TelemetryHudTheme.labelMuted,
          ),
        ],
      ),
    );
  }
}

class _ClassicVehicleChip extends StatelessWidget {
  const _ClassicVehicleChip({
    required this.label,
    this.glass,
  });

  final String label;
  final FrostedGlassTheme? glass;

  @override
  Widget build(BuildContext context) {
    final iconColor = glass?.iconColor ?? Colors.white70;
    final textColor = glass?.textPrimary ?? Colors.white;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.hub_outlined, size: 14, color: iconColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: textColor, fontSize: AgcType.bodySmall),
            overflow: TextOverflow.ellipsis,
          ),
          Icon(Icons.arrow_drop_down, size: 12, color: iconColor),
        ],
      ),
    );
  }
}
