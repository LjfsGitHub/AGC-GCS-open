import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:latlong2/latlong.dart';

import '../config/app_theme.dart';
import 'frosted_glass.dart';
import '../theme/agc_tokens.dart';

/// 基线端点：HOME 或任务中某一可移动项（含起飞等）。
class RotationBaselineCandidate {
  const RotationBaselineCandidate({
    required this.id,
    required this.label,
    required this.latLng,
    this.missionIndex,
  });

  /// 稳定键，如 `home`、`mi_3`
  final String id;
  final String label;
  final LatLng latLng;

  /// 非 null 表示对应 `mission.items` 下标；HOME 为 null。
  final int? missionIndex;
}

/// 用户确认：P1/P2 与目标沿北角（°，真北顺时针）。
class RotateWaypointsResult {
  const RotateWaypointsResult({
    required this.p1,
    required this.p2,
    required this.targetNorthDegrees,
  });

  final RotationBaselineCandidate p1;
  final RotationBaselineCandidate p2;
  final double targetNorthDegrees;
}

class RotateWaypointsDialog extends StatefulWidget {
  const RotateWaypointsDialog({
    super.key,
    required this.candidates,
    required this.l10n,
  });

  final List<RotationBaselineCandidate> candidates;
  final AppLocalizations l10n;

  @override
  State<RotateWaypointsDialog> createState() => _RotateWaypointsDialogState();
}

class _RotateWaypointsDialogState extends State<RotateWaypointsDialog> {
  late String _p1Id;
  late String _p2Id;
  late final TextEditingController _northAngleController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final c = widget.candidates;
    _p1Id = c.first.id;
    _p2Id = c.length >= 2 ? c[1].id : c.first.id;
    _northAngleController = TextEditingController(text: '0');
  }

  @override
  void dispose() {
    _northAngleController.dispose();
    super.dispose();
  }

  RotationBaselineCandidate _byId(String id) =>
      widget.candidates.firstWhere((e) => e.id == id);

  void _submit() {
    final l10n = widget.l10n;
    final p1 = _byId(_p1Id);
    final p2 = _byId(_p2Id);
    const d = Distance();
    if (d.distance(p1.latLng, p2.latLng) < 0.5) {
      setState(() => _errorText = l10n.missionRotateSamePoints);
      return;
    }
    final v = double.tryParse(_northAngleController.text.trim());
    if (v == null) {
      setState(() => _errorText = l10n.missionInvalidRotationAngle);
      return;
    }
    setState(() => _errorText = null);
    Navigator.of(context).pop(RotateWaypointsResult(
      p1: p1,
      p2: p2,
      targetNorthDegrees: v,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final l10n = widget.l10n;
    final items = widget.candidates
        .map(
          (e) => DropdownMenuItem<String>(
            value: e.id,
            child: Text(e.label, overflow: TextOverflow.ellipsis),
          ),
        )
        .toList();

    return SafeArea(
      child: FrostedGlassPanel(
        radius: AgcRadius.md,
        showBorder: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400, maxHeight: 500),
          child: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: glass.buttonBackground,
                  border: Border(
                    bottom: BorderSide(
                        color: glass.panelBorder.withValues(alpha: 0.3)),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.missionRotateBaselineTitle,
                        style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: glass.iconColor, size: 20),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.missionRotatePoint1Label,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: _p1Id,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor:
                            glass.buttonBackground.withValues(alpha: 0.5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          borderSide: BorderSide(color: glass.panelBorder),
                        ),
                      ),
                      dropdownColor: AppTheme.dropdownMenuBackground(context),
                      style: TextStyle(color: glass.textPrimary, fontSize: 14),
                      items: items,
                      onChanged: (v) {
                        if (v != null) setState(() => _p1Id = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.missionRotatePoint2Label,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: _p2Id,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor:
                            glass.buttonBackground.withValues(alpha: 0.5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          borderSide: BorderSide(color: glass.panelBorder),
                        ),
                      ),
                      dropdownColor: AppTheme.dropdownMenuBackground(context),
                      style: TextStyle(color: glass.textPrimary, fontSize: 14),
                      items: items,
                      onChanged: (v) {
                        if (v != null) setState(() => _p2Id = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.missionRotateNorthAngleLabel,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _northAngleController,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      style: TextStyle(color: glass.textPrimary),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor:
                            glass.buttonBackground.withValues(alpha: 0.5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          borderSide: BorderSide(color: glass.panelBorder),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.missionRotateNorthAngleHint,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: 11),
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _errorText!,
                        style: const TextStyle(
                            color: Colors.redAccent, fontSize: AgcType.bodySmall),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.cancel),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.rotate_right, size: 18),
                      label: Text(l10n.missionRotateAction),
                    ),
                  ],
                ),
              ),
            ],
          )),
        ),
      ),
    );
  }
}
