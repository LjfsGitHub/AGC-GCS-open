import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_breakpoints.dart';
import '../l10n/app_localizations.dart';
import '../protocol/mavlink_command_builder.dart';
import '../providers/telemetry_provider.dart';
import '../services/esc_protocol_service.dart';
import '../theme/agc_tokens.dart';
import 'agc/agc.dart';

/// 飞控输出页：AM32 / BLHeli 透传一键准备（DShot + MASK/AUTO）。
class Am32PassthroughPrepSection extends StatefulWidget {
  const Am32PassthroughPrepSection({
    super.key,
    required this.setParameterSync,
    this.onChanged,
  });

  final Future<bool> Function(String name, double value) setParameterSync;
  final VoidCallback? onChanged;

  @override
  State<Am32PassthroughPrepSection> createState() =>
      _Am32PassthroughPrepSectionState();
}

class _Am32PassthroughPrepSectionState
    extends State<Am32PassthroughPrepSection> {
  bool _writing = false;
  bool _pendingReboot = false;
  int _dshotType = 6;

  Future<void> _applyReady(int mavType, Map<String, dynamic> params) async {
    if (_writing) return;
    setState(() => _writing = true);
    try {
      final ok = await EscProtocolService.instance.applyAm32PassthroughReady(
        mavType: mavType,
        parameters: params,
        setParameterSync: widget.setParameterSync,
        dshotType: _dshotType,
      );
      if (!mounted) return;
      if (ok) {
        setState(() => _pendingReboot = true);
        widget.onChanged?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.am32PrepAppliedNeedReboot),
            duration: const Duration(seconds: 5),
          ),
        );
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

  Future<void> _setAuto(
    bool value,
    Map<String, dynamic> params,
  ) async {
    if (!params.containsKey('SERVO_BLH_AUTO')) return;
    setState(() => _writing = true);
    try {
      final ok = await widget.setParameterSync(
        'SERVO_BLH_AUTO',
        value ? 1.0 : 0.0,
      );
      if (!mounted) return;
      if (ok) {
        setState(() => _pendingReboot = true);
        widget.onChanged?.call();
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _toggleMaskChannel(
    int channel,
    bool enable,
    Map<String, dynamic> params,
  ) async {
    final current = (params['SERVO_BLH_MASK'] as num?)?.toInt() ?? 0;
    final bit = 1 << (channel - 1);
    final next = enable ? (current | bit) : (current & ~bit);
    setState(() => _writing = true);
    try {
      final ok =
          await widget.setParameterSync('SERVO_BLH_MASK', next.toDouble());
      if (!mounted) return;
      if (ok) {
        setState(() => _pendingReboot = true);
        widget.onChanged?.call();
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Selector<TelemetryProvider,
        ({int autopilot, int mavType, Map<String, dynamic> params})>(
      selector: (_, tp) => (
        autopilot: tp.telemetryData.autopilotType,
        mavType: tp.telemetryData.mavType,
        params: tp.parameters,
      ),
      builder: (context, state, _) {
        if (state.autopilot !=
            MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA) {
          return const SizedBox.shrink();
        }

        final esc = EscProtocolService.instance;
        final params = state.params;
        final hasBlh = params.containsKey('SERVO_BLH_OTYPE') ||
            params.containsKey('SERVO_BLH_MASK') ||
            params.containsKey('SERVO_BLH_AUTO') ||
            params.containsKey('MOT_PWM_TYPE') ||
            params.containsKey('Q_M_PWM_TYPE');
        if (!hasBlh) return const SizedBox.shrink();

        final channels = esc.findBlheliPassthroughChannels(params);
        final mask = (params['SERVO_BLH_MASK'] as num?)?.toInt() ?? 0;
        final auto = (params['SERVO_BLH_AUTO'] as num?)?.toInt() ?? 0;
        final otype = (params['SERVO_BLH_OTYPE'] as num?)?.toInt() ?? 0;
        final mot = (params['MOT_PWM_TYPE'] as num?)?.toInt();
        final qm = (params['Q_M_PWM_TYPE'] as num?)?.toInt();
        final dshotOk = EscProtocolService.isDShotType(otype) ||
            (mot != null && EscProtocolService.isDShotType(mot)) ||
            (qm != null && EscProtocolService.isDShotType(qm));
        final maskOk = auto == 1 ||
            (channels.isNotEmpty && esc.maskCoversChannels(mask, channels)) ||
            (channels.isEmpty && mask != 0);
        final ready = dshotOk && (maskOk || auto == 1);

        final isWide =
            MediaQuery.sizeOf(context).width >= AppBreakpoints.phone;

        final statusChip = AgcStatusPill(
          label: ready ? l10n.am32PrepReady : l10n.am32PrepNotReady,
          color: ready ? AgcStatus.success : AgcStatus.warning,
          compact: true,
        );

        final checklist = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _checkRow(l10n.am32PrepCheckDshot, dshotOk, scheme),
            _checkRow(
              auto == 1
                  ? l10n.am32PrepCheckAutoOn
                  : l10n.am32PrepCheckMask,
              maskOk,
              scheme,
            ),
            if (channels.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${l10n.am32PrepDetectedChannels}: S${channels.join(', S')}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ),
          ],
        );

        final dshotDropdown = InputDecorator(
          decoration: InputDecoration(
            labelText: l10n.am32PrepDshotTarget,
            isDense: true,
            border: const OutlineInputBorder(),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: _dshotType,
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: 4, child: Text('DShot150')),
                DropdownMenuItem(value: 5, child: Text('DShot300')),
                DropdownMenuItem(value: 6, child: Text('DShot600')),
                DropdownMenuItem(value: 7, child: Text('DShot1200')),
              ],
              onChanged: _writing
                  ? null
                  : (v) {
                      if (v != null) setState(() => _dshotType = v);
                    },
            ),
          ),
        );

        final applyBtn = FilledButton.icon(
          onPressed: _writing
              ? null
              : () => _applyReady(state.mavType, params),
          icon: _writing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.bolt_outlined, size: 18),
          label: Text(l10n.am32PrepOneClick),
        );

        final autoSwitch = params.containsKey('SERVO_BLH_AUTO')
            ? SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(l10n.am32PrepBlhAuto),
                subtitle: Text(
                  l10n.am32PrepBlhAutoHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                value: auto == 1,
                onChanged: _writing
                    ? null
                    : (v) => _setAuto(v, params),
              )
            : null;

        final maskChips = params.containsKey('SERVO_BLH_MASK') &&
                channels.isNotEmpty
            ? Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final ch in channels)
                    FilterChip(
                      label: Text('S$ch'),
                      selected: (mask & (1 << (ch - 1))) != 0,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      onSelected: _writing
                          ? null
                          : (v) => _toggleMaskChannel(ch, v, params),
                    ),
                ],
              )
            : null;

        return Padding(
          padding: const EdgeInsets.only(bottom: AgcSpacing.md),
          child: AgcFlatPanel(
            radius: AgcRadius.lg,
            padding: const EdgeInsets.all(AgcSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.electrical_services,
                        size: 20, color: scheme.primary),
                    const SizedBox(width: AgcSpacing.sm),
                    Expanded(
                      child: Text(
                        l10n.am32PrepTitle,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    statusChip,
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.am32PrepSubtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: AgcSpacing.md),
                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: checklist),
                      const SizedBox(width: AgcSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            dshotDropdown,
                            const SizedBox(height: AgcSpacing.sm),
                            applyBtn,
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  checklist,
                  const SizedBox(height: AgcSpacing.sm),
                  dshotDropdown,
                  const SizedBox(height: AgcSpacing.sm),
                  applyBtn,
                ],
                if (autoSwitch != null) ...[
                  const SizedBox(height: AgcSpacing.sm),
                  autoSwitch,
                ],
                if (maskChips != null) ...[
                  const SizedBox(height: AgcSpacing.xs),
                  Text(
                    l10n.am32PrepMaskChannels,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 4),
                  maskChips,
                ],
                if (_pendingReboot) ...[
                  const SizedBox(height: AgcSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AgcStatus.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      border: Border.all(
                        color: AgcStatus.warning.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.restart_alt,
                            size: 16, color: AgcStatus.warning),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.am32PrepAppliedNeedReboot,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _checkRow(String label, bool ok, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.cancel_outlined,
            size: 16,
            color: ok ? AgcStatus.success : AgcStatus.warning,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: AgcType.bodySmall,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
