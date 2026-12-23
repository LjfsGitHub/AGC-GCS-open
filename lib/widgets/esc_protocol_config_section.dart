import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_breakpoints.dart';
import '../config/app_theme.dart';
import '../models/esc_protocol_profile.dart';
import '../protocol/mavlink_command_builder.dart';
import '../providers/telemetry_provider.dart';
import '../services/esc_protocol_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 电调输出协议配置区：中文下拉、写参、重启提示、DShot 说明。
class EscProtocolConfigSection extends StatefulWidget {
  final Future<bool> Function(String name, double value) setParameterSync;
  final VoidCallback? onProtocolChanged;

  const EscProtocolConfigSection({
    super.key,
    required this.setParameterSync,
    this.onProtocolChanged,
  });

  @override
  State<EscProtocolConfigSection> createState() =>
      _EscProtocolConfigSectionState();
}

class _EscProtocolConfigSectionState extends State<EscProtocolConfigSection> {
  bool _pendingReboot = false;
  bool _writing = false;

  Future<void> _onTypeChanged(
    EscProtocolProfile profile,
    int newType,
  ) async {
    if (_writing || newType == profile.currentType) return;
    setState(() => _writing = true);
    try {
      final ok = await EscProtocolService.instance.applyProfile(
        profile,
        newType,
        widget.setParameterSync,
      );
      if (!mounted) return;
      if (ok) {
        setState(() {
          _pendingReboot = profile.requiresReboot;
        });
        widget.onProtocolChanged?.call();
        if (profile.requiresReboot) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppText.tr('协议变更需要重启飞控后生效', 'Protocol change takes effect after restarting the flight controller')),
              duration: const Duration(seconds: 5),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.escCalSetParamFailed),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Widget _dropdown(
    FrostedGlassTheme glass,
    EscProtocolProfile profile,
    AppLocalizations l,
  ) {
    if (profile.options.isEmpty) {
      return Text(
        AppText.ui('PX4 未探测到可编辑的协议参数（在全部参数中搜索 PWM/DSHOT/UAVCAN）'),
        style: TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
      );
    }

    final current = profile.currentType;
    final items = profile.options
        .map(
          (o) => DropdownMenuItem<int>(
            value: o.value,
              child: Text(
              EscProtocolService.isDShotType(o.value)
                  ? '${o.label}${AppText.ui('（DShot 暂不支持电调校准）')}'
                  : o.label,
              style: TextStyle(color: glass.textPrimary, fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        )
        .toList();

    String optionLabel(EscProtocolOption o) {
    return EscProtocolService.isDShotType(o.value)
        ? '${o.label}${AppText.ui('（DShot 暂不支持电调校准）')}'
        : o.label;
    }

    return DropdownButtonFormField<int>(
      value: items.any((i) => i.value == current)
          ? current
          : items.first.value,
      isExpanded: true,
      selectedItemBuilder: (context) => profile.options
          .map(
            (o) => Align(
              alignment: Alignment.centerLeft,
              child: Text(
                optionLabel(o),
                style: TextStyle(color: glass.textPrimary, fontSize: 13),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      decoration: InputDecoration(
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        filled: true,
        fillColor: glass.controlBackground,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          borderSide: BorderSide(color: glass.panelBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          borderSide: BorderSide(color: glass.panelBorder),
        ),
      ),
      dropdownColor: glass.panelBackground,
      items: items,
      onChanged: _writing ? null : (v) => _onTypeChanged(profile, v!),
    );
  }

  Widget _profileBlock(
    FrostedGlassTheme glass,
    AppLocalizations l,
    EscProtocolProfile profile,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          profile.title,
          style: TextStyle(
            color: glass.textPrimary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (profile.subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 1, bottom: 4),
            child: Text(
              profile.subtitle!,
              style: TextStyle(color: glass.textSecondary, fontSize: AgcType.micro),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          )
        else
          const SizedBox(height: 4),
        _dropdown(glass, profile, l),
        if (EscProtocolService.isDShotType(profile.currentType))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              AppText.ui('DShot 模式下暂不支持电调校准'),
              style: TextStyle(color: glass.textSecondary, fontSize: AgcType.micro),
            ),
          ),
      ],
    );
  }

  Widget _profilesLayout(
    FrostedGlassTheme glass,
    AppLocalizations l,
    List<EscProtocolProfile> profiles,
  ) {
    if (profiles.length <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in profiles) _profileBlock(glass, l, p),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // 两个协议下拉并排至少需要约 520px；窄屏改为上下堆叠避免溢出。
        final sideBySide =
            constraints.maxWidth >= AppBreakpoints.phoneCompact + 160;
        if (!sideBySide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < profiles.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _profileBlock(glass, l, profiles[i]),
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < profiles.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: _profileBlock(glass, l, profiles[i])),
            ],
          ],
        );
      },
    );
  }

  Widget _rebootBanner(FrostedGlassTheme glass, AppLocalizations l) {
    if (!_pendingReboot) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.restart_alt, color: Colors.orange, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppText.ui('更改后需重启飞控生效'),
              style: TextStyle(color: glass.textPrimary, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);
    final locale = Localizations.localeOf(context);

    return Selector<TelemetryProvider,
        ({int autopilotType, int mavType, Map<String, dynamic> params})>(
      selector: (_, tp) => (
        autopilotType: tp.telemetryData.autopilotType,
        mavType: tp.telemetryData.mavType,
        params: tp.parameters,
      ),
      builder: (context, state, _) {
        final profiles = EscProtocolService.instance.buildProfiles(
          autopilotType: state.autopilotType,
          mavType: state.mavType,
          parameters: state.params,
          locale: locale,
          isZh: locale.languageCode.startsWith('zh'),
        );

        if (profiles.isEmpty) {
          if (state.autopilotType ==
              MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppText.ui('ESC 协议'),
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  AppText.ui('未探测到可编辑的 PX4 协议参数。请在参数表中搜索 PWM、DSHOT 或 UAVCAN。'),
                  style: TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                ),
              ],
            );
          }
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppText.ui('ESC 协议'),
              style: TextStyle(
                color: glass.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            _profilesLayout(glass, l, profiles),
            _rebootBanner(glass, l),
          ],
        );
      },
    );
  }
}
