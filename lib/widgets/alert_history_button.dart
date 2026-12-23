import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../providers/telemetry_provider.dart';
import '../theme/agc_tokens.dart';

/// 顶栏「历史报警」入口：不展示当前报警文案，仅打开/关闭历史面板。
class AlertHistoryIconButton extends StatelessWidget {
  const AlertHistoryIconButton({
    super.key,
    required this.onTap,
    this.isExpanded = false,
    this.hudStyle = false,
    this.compact = false,
  });

  final VoidCallback onTap;
  final bool isExpanded;
  final bool hudStyle;
  final bool compact;

  String _tooltip(BuildContext context) =>
      AppLocalizations.of(context)!.alertHistoryTooltip;

  int _statustextCount(TelemetryProvider provider) {
    return provider.alertService.alertHistory
        .where((a) => a.source == 'STATUSTEXT')
        .length;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: context.read<TelemetryProvider>().alertService,
      builder: (context, _) {
        final count = _statustextCount(context.read<TelemetryProvider>());
        final tooltip = _tooltip(context);

        if (hudStyle) {
          return _HudHistoryButton(
            count: count,
            isExpanded: isExpanded,
            tooltip: tooltip,
            onTap: onTap,
          );
        }

        final glass = FrostedGlassTheme.of(context);
        final iconColor =
            isExpanded ? glass.textPrimary : glass.iconColor.withValues(alpha: 0.9);

        final padding = compact ? 2.0 : 4.0;
        final iconSize = compact ? 18.0 : 20.0;

        return Tooltip(
          message: tooltip,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              child: Padding(
                padding: EdgeInsets.all(padding),
                child: _AlertHistoryIconWithBadge(
                  count: count,
                  iconColor: iconColor,
                  iconSize: iconSize,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 圆形按钮内居中历史图标 + 右上角数量角标（避免 Material [Badge] 挤偏子控件）。
class _AlertHistoryIconWithBadge extends StatelessWidget {
  const _AlertHistoryIconWithBadge({
    required this.count,
    required this.iconColor,
    required this.iconSize,
  });

  final int count;
  final Color iconColor;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Icon(Icons.history_rounded, size: iconSize, color: iconColor),
        if (count > 0)
          Positioned(
            top: -4,
            right: -6,
            child: _AlertCountBadge(count: count),
          ),
      ],
    );
  }
}

class _AlertCountBadge extends StatelessWidget {
  const _AlertCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final label = count > 99 ? '99+' : '$count';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFF4D5E),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.bold,
          height: 1,
        ),
      ),
    );
  }
}

class _HudHistoryButton extends StatelessWidget {
  const _HudHistoryButton({
    required this.count,
    required this.isExpanded,
    required this.tooltip,
    required this.onTap,
  });

  final int count;
  final bool isExpanded;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 与 TelemetryHudTopBar 内 _CircleIconButton 视觉一致。
    final glass = FrostedGlassTheme.of(context);
    const textPrimary = Color(0xFFF2F7FA);
    const accent = Color(0xFF00E5FF);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: isExpanded
            ? accent.withValues(alpha: 0.18)
            : glass.buttonBackground,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 24,
            height: 24,
            child: _AlertHistoryIconWithBadge(
              count: count,
              iconColor: isExpanded ? accent : textPrimary,
              iconSize: 14,
            ),
          ),
        ),
      ),
    );
  }
}
