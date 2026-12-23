import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../config/app_theme.dart';
import '../models/mission_alt_mode.dart';
import '../utils/vehicle_type_detector.dart';
import '../providers/telemetry_provider.dart';
import 'package:provider/provider.dart';
import '../theme/agc_tokens.dart';

/// GUIDED「移动到此」高度输入（对标 MP AltInputBox）。
class GuidedAltInputResult {
  const GuidedAltInputResult({
    required this.altitudeM,
    required this.frame,
  });

  final double altitudeM;
  final GuidedAltFrame frame;
}

class GuidedAltInputDialog extends StatefulWidget {
  const GuidedAltInputDialog({
    super.key,
    required this.initialAltitudeM,
    required this.initialFrame,
    this.showCopterHint = false,
  });

  final double initialAltitudeM;
  final GuidedAltFrame initialFrame;
  final bool showCopterHint;

  @override
  State<GuidedAltInputDialog> createState() => _GuidedAltInputDialogState();
}

class _GuidedAltInputDialogState extends State<GuidedAltInputDialog> {
  late TextEditingController _altController;
  late GuidedAltFrame _frame;

  @override
  void initState() {
    super.initState();
    _altController =
        TextEditingController(text: widget.initialAltitudeM.toStringAsFixed(1));
    _frame = widget.initialFrame;
  }

  @override
  void dispose() {
    _altController.dispose();
    super.dispose();
  }

  String _frameLabel(AppLocalizations l10n, GuidedAltFrame f) {
    switch (f) {
      case GuidedAltFrame.absolute:
        return l10n.guidedAltFrameAbsolute;
      case GuidedAltFrame.relative:
        return l10n.guidedAltFrameRelative;
      case GuidedAltFrame.terrain:
        return l10n.guidedAltFrameTerrain;
    }
  }

  void _submit() {
    final alt = double.tryParse(_altController.text.trim());
    if (alt == null || alt <= 0) return;
    Navigator.pop(
      context,
      GuidedAltInputResult(altitudeM: alt, frame: _frame),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);
    return AlertDialog(
      title: Text(l10n.moveToHere),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<GuidedAltFrame>(
            value: _frame,
            decoration: glass.fieldDecoration(
              context: context,
              labelText: l10n.guidedAltFrameTitle,
            ),
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            style: TextStyle(color: glass.textPrimary, fontSize: 14),
            iconEnabledColor: glass.iconColor,
            items: GuidedAltFrame.values
                .map(
                  (f) => DropdownMenuItem(
                    value: f,
                    child: Text(_frameLabel(l10n, f)),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _frame = v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _altController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(color: glass.textPrimary),
            decoration: glass.fieldDecoration(
              context: context,
              labelText: l10n.guidedAltRelativeHomeM,
            ),
            autofocus: true,
            onSubmitted: (_) => _submit(),
          ),
          if (widget.showCopterHint &&
              _frame != GuidedAltFrame.relative) ...[
            const SizedBox(height: 8),
            Text(
              l10n.guidedCopterRelativeOnlyHint,
              style: TextStyle(
                fontSize: AgcType.bodySmall,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(l10n.confirm),
        ),
      ],
    );
  }
}

/// 解析是否多旋翼（用于 GUIDED 提示）。
bool guidedInputShowsCopterHint(BuildContext context) {
  final provider = Provider.of<TelemetryProvider>(context, listen: false);
  final t = provider.telemetryData;
  final vt = VehicleTypeDetector.detectVehicleType(
    provider.parameters,
    t.mavType,
    firmwareVersion: t.firmwareVersion,
    firmwareName: t.firmwareName,
    autopilotType: t.autopilotType,
  );
  return vt == VehicleType.copter || vt == VehicleType.helicopter;
}
