import 'package:flutter/material.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_theme.dart';
import '../models/mission_execution_policy.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 任务规划「高级设置」底部面板：执行策略（起降盘旋参数见 `mission_takeoff_landing_settings_sheet.dart`）。
class MissionAdvancedSettingsSheet extends StatefulWidget {
  const MissionAdvancedSettingsSheet({
    super.key,
    required this.initialPolicy,
    required this.waypointCount,
    this.customReturnLatitude,
    this.customReturnLongitude,
    this.customStartLatitude,
    this.customStartLongitude,
  });

  final MissionExecutionPolicy initialPolicy;

  /// 非 HOME 航点数量（用于闭合航线弱提示）
  final int waypointCount;
  final double? customReturnLatitude;
  final double? customReturnLongitude;
  final double? customStartLatitude;
  final double? customStartLongitude;

  @override
  State<MissionAdvancedSettingsSheet> createState() =>
      _MissionAdvancedSettingsSheetState();
}

class _MissionAdvancedSettingsSheetState
    extends State<MissionAdvancedSettingsSheet> {
  late MissionTurnMode _turnMode;
  late MissionClimbMode _climbMode;
  late bool _closedRoute;
  late MissionLoopBehavior _loopBehavior;
  late MissionFinishAction _finishAction;
  late MissionReferencePoint _returnPoint;
  late MissionStartPointMode _startPoint;
  late TextEditingController _loopCountController;

  @override
  void initState() {
    super.initState();
    final p = widget.initialPolicy;
    _turnMode = p.turnMode;
    _climbMode = p.climbMode;
    _closedRoute = p.closedRoute;
    _loopBehavior = p.loopBehavior;
    _finishAction = p.finishAction;
    _returnPoint = p.returnPoint;
    _startPoint = p.startPoint;
    _loopCountController = TextEditingController(
      text: '${p.loopRepeatCount.clamp(1, 999)}',
    );
  }

  @override
  void dispose() {
    _loopCountController.dispose();
    super.dispose();
  }

  MissionExecutionPolicy _buildPolicy() {
    var n = int.tryParse(_loopCountController.text.trim()) ?? 2;
    n = n.clamp(1, 999);
    return MissionExecutionPolicy(
      turnMode: _turnMode,
      climbMode: _climbMode,
      closedRoute: _closedRoute,
      loopBehavior: _loopBehavior,
      loopRepeatCount: n,
      finishAction: _finishAction,
      returnPoint: _returnPoint,
      startPoint: _startPoint,
    );
  }

  Future<void> _onConfirm() async {
    final l10n = AppLocalizations.of(context)!;
    if (_closedRoute && widget.waypointCount <= 2) {
      if (!mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.missionAdvancedSettingsTitle),
          content: Text(l10n.missionAdvancedClosedRouteFewPointsHint),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.confirm),
            ),
          ],
        ),
      );
      if (go != true) return;
    }

    if (_loopBehavior == MissionLoopBehavior.infinite &&
        _finishAction == MissionFinishAction.rtl) {
      if (!mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.missionAdvancedSettingsTitle),
          content: Text(l10n.missionAdvancedInfiniteLoopRtlWarning),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.confirm),
            ),
          ],
        ),
      );
      if (go != true) return;
    }

    if (!mounted) return;
    Navigator.of(context).pop(_buildPolicy());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    Widget rowDropdown<T>({
      required String label,
      required T value,
      required List<DropdownMenuItem<T>> items,
      required ValueChanged<T?> onChanged,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DropdownButtonFormField<T>(
          value: value,
          decoration: glass.fieldDecoration(
            context: context,
            labelText: label,
          ),
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          style: TextStyle(color: glass.textPrimary, fontSize: 14),
          iconEnabledColor: glass.iconColor,
          items: items,
          onChanged: onChanged,
        ),
      );
    }

    final h = MediaQuery.sizeOf(context).height;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: 12 + bottomInset,
        ),
        child: SizedBox(
          height: (h * 0.88).clamp(360.0, h * 0.95),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: glass.textSecondary.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                l10n.missionAdvancedSettingsTitle,
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.missionAdvancedUploadNotAppliedHint,
                style: TextStyle(
                  color: glass.textSecondary,
                  fontSize: AgcType.bodySmall,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  children: [
                    rowDropdown<MissionTurnMode>(
                      label: l10n.missionAdvancedTurnMode,
                      value: _turnMode,
                      items: MissionTurnMode.values
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text(_turnLabel(e, l10n)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _turnMode = v);
                      },
                    ),
                    rowDropdown<MissionClimbMode>(
                      label: l10n.missionAdvancedClimbMode,
                      value: _climbMode,
                      items: MissionClimbMode.values
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text(_climbLabel(e, l10n)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _climbMode = v);
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l10n.missionAdvancedClosedRoute,
                        style: TextStyle(color: glass.textPrimary),
                      ),
                      subtitle: Text(
                        _closedRoute
                            ? l10n.missionClosedYes
                            : l10n.missionClosedNo,
                        style: TextStyle(
                          color: glass.textSecondary,
                          fontSize: AgcType.bodySmall,
                        ),
                      ),
                      value: _closedRoute,
                      onChanged: (v) => setState(() => _closedRoute = v),
                    ),
                    const SizedBox(height: 4),
                    rowDropdown<MissionLoopBehavior>(
                      label: l10n.missionAdvancedLoopBehavior,
                      value: _loopBehavior,
                      items: MissionLoopBehavior.values
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text(_loopLabel(e, l10n)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _loopBehavior = v);
                      },
                    ),
                    if (_loopBehavior == MissionLoopBehavior.finite) ...[
                      TextField(
                        controller: _loopCountController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: glass.textPrimary),
                        decoration: glass.fieldDecoration(
                          context: context,
                          labelText: l10n.missionAdvancedLoopRepeatCount,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    rowDropdown<MissionFinishAction>(
                      label: l10n.missionAdvancedFinishAction,
                      value: _finishAction,
                      items: MissionFinishAction.values
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text(_finishLabel(e, l10n)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _finishAction = v);
                      },
                    ),
                    rowDropdown<MissionReferencePoint>(
                      label: l10n.missionAdvancedReturnPoint,
                      value: _returnPoint,
                      items: MissionReferencePoint.values
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text(_refLabel(e, l10n)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _returnPoint = v);
                      },
                    ),
                    if (_returnPoint == MissionReferencePoint.custom)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          widget.customReturnLatitude != null &&
                                  widget.customReturnLongitude != null
                              ? '${AppText.ui('已选返回点: ')}${widget.customReturnLatitude!.toStringAsFixed(6)}${', '}${widget.customReturnLongitude!.toStringAsFixed(6)}'
                              : AppText.ui('返回点=自定义后，请回到地图单击选择返回点'),
                          style: TextStyle(
                              color: glass.textSecondary, fontSize: AgcType.bodySmall),
                        ),
                      ),
                    rowDropdown<MissionStartPointMode>(
                      label: l10n.missionAdvancedStartPoint,
                      value: _startPoint,
                      items: MissionStartPointMode.values
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text(_startLabel(e, l10n)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _startPoint = v);
                      },
                    ),
                    if (_startPoint == MissionStartPointMode.custom)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          widget.customStartLatitude != null &&
                                  widget.customStartLongitude != null
                              ? '${AppText.ui('已选起始点: ')}${widget.customStartLatitude!.toStringAsFixed(6)}${', '}${widget.customStartLongitude!.toStringAsFixed(6)}'
                              : AppText.ui('起始点=自定义后，请回到地图单击选择起始点'),
                          style: TextStyle(
                              color: glass.textSecondary, fontSize: AgcType.bodySmall),
                        ),
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.cancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _onConfirm,
                      child: Text(l10n.confirm),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _turnLabel(MissionTurnMode m, AppLocalizations l10n) {
  switch (m) {
    case MissionTurnMode.stopTurning:
      return l10n.missionTurnModeStopTurning;
    case MissionTurnMode.fixedPointTurn:
      return l10n.missionTurnModeFixedPointTurn;
    case MissionTurnMode.coordinated:
      return l10n.missionTurnModeCoordinated;
    case MissionTurnMode.adaptiveCoordinated:
      return l10n.missionTurnModeAdaptiveCoordinated;
    case MissionTurnMode.noTurn:
      return l10n.missionTurnModeNoTurn;
  }
}

String _climbLabel(MissionClimbMode m, AppLocalizations l10n) {
  switch (m) {
    case MissionClimbMode.coordinated:
      return l10n.missionClimbModeCoordinated;
    case MissionClimbMode.segmented:
      return l10n.missionClimbModeSegmented;
  }
}

String _loopLabel(MissionLoopBehavior m, AppLocalizations l10n) {
  switch (m) {
    case MissionLoopBehavior.none:
      return l10n.missionLoopNone;
    case MissionLoopBehavior.finite:
      return l10n.missionLoopFinite;
    case MissionLoopBehavior.infinite:
      return l10n.missionLoopInfinite;
  }
}

String _finishLabel(MissionFinishAction m, AppLocalizations l10n) {
  switch (m) {
    case MissionFinishAction.none:
      return l10n.missionFinishNone;
    case MissionFinishAction.rtl:
      return l10n.missionFinishRtl;
    case MissionFinishAction.loiter:
      return l10n.missionFinishLoiter;
    case MissionFinishAction.land:
      return l10n.missionFinishLand;
  }
}

String _refLabel(MissionReferencePoint m, AppLocalizations l10n) {
  switch (m) {
    case MissionReferencePoint.takeoff:
      return l10n.missionRefTakeoff;
    case MissionReferencePoint.home:
      return l10n.missionRefHome;
    case MissionReferencePoint.custom:
      return l10n.missionRefCustom;
  }
}

String _startLabel(MissionStartPointMode m, AppLocalizations l10n) {
  switch (m) {
    case MissionStartPointMode.takeoff:
      return l10n.missionStartTakeoff;
    case MissionStartPointMode.nearestFirstWaypoint:
      return l10n.missionStartNearest;
    case MissionStartPointMode.custom:
      return l10n.missionStartCustom;
  }
}
