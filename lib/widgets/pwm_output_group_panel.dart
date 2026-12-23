import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/esc_protocol_profile.dart';
import '../providers/telemetry_provider.dart';
import '../services/pwm_output_group_resolver.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 定时器分组（RCOut，内联紧凑展示）。
class PwmOutputGroupPanel extends StatefulWidget {
  const PwmOutputGroupPanel({super.key});

  @override
  State<PwmOutputGroupPanel> createState() => _PwmOutputGroupPanelState();
}

class _PwmOutputGroupPanelState extends State<PwmOutputGroupPanel> {
  PwmOutputGroupViewModel? _vm;
  Object? _resolveKey;

  Future<void> _resolve({
    required RcOutBannerModel rcOut,
    required Locale locale,
  }) async {
    final key = Object.hash(rcOut.raw, rcOut.segments.length);
    if (key == _resolveKey && _vm != null) return;
    _resolveKey = key;

    final vm = await PwmOutputGroupResolver.instance.resolve(
      rcOut: rcOut,
      locale: locale,
    );
    if (mounted) setState(() => _vm = vm);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);
    final locale = Localizations.localeOf(context);

    return Selector<TelemetryProvider,
        ({RcOutBannerModel rcOut, int autopilotType})>(
      selector: (_, tp) => (
        rcOut: tp.rcOutBanner,
        autopilotType: tp.telemetryData.autopilotType,
      ),
      builder: (context, state, _) {
        if (state.autopilotType == 0) return const SizedBox.shrink();

        _resolve(rcOut: state.rcOut, locale: locale);

        final vm = _vm;
        if (vm == null) return const SizedBox.shrink();

        final hasSegments = vm.rcOut.segments.isNotEmpty;
        final statusText = vm.rcOut.initializing
            ? AppText.ui('RC 输出初始化中...')
            : (hasSegments
                ? null
                : (vm.rcOut.raw.isNotEmpty
                    ? vm.rcOut.raw
                    : AppText.ui('等待 RC 输出数据...')));

        final titleStyle = TextStyle(
          color: glass.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        );
        final segmentStyle = TextStyle(
          color: glass.textPrimary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        );

        Widget content;
        if (statusText != null) {
          content = Text(
            statusText,
            style: TextStyle(
              color: vm.rcOut.initializing ? Colors.orange : glass.textSecondary,
              fontSize: 11,
            ),
          );
        } else {
          content = Wrap(
            spacing: 10,
            runSpacing: 2,
            children: [
              for (final s in vm.rcOut.segments)
                Text('${s.protocolLabel}: ${s.rangeLabel}', style: segmentStyle),
            ],
          );
        }

        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final inline = constraints.maxWidth >= 360 && statusText == null;
              final row = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(AppText.tr('输出组', 'Output group'), style: titleStyle),
                  const SizedBox(width: 10),
                  Expanded(child: content),
                ],
              );
              final column = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(AppText.tr('输出组', 'Output group'), style: titleStyle),
                  const SizedBox(height: 4),
                  content,
                ],
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  inline ? row : column,
                  for (final w in vm.warnings)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              size: 14, color: Colors.orange),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              w,
                              style: TextStyle(
                                color: glass.textSecondary,
                                fontSize: AgcType.micro,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
