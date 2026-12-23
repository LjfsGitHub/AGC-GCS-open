import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../protocol/mavlink_command_builder.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/connection_service.dart';
import '../../widgets/am32_passthrough_prep_section.dart';
import '../../widgets/esc_protocol_config_section.dart';
import '../../widgets/pwm_output_group_panel.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/app_text.dart';

/// 电调校准流程类型（按飞控参数自动检测）。
enum EscCalibrationFlow {
  unsupported,
  dshotSkip,
  arduCopter,
  quadPlane,
  px4,
  cruiseGuideOnly,
}

/// 单步调试项（图标 + 标题 + 说明）。
class _CalStepItem {
  final IconData icon;
  final String title;
  final String detail;

  const _CalStepItem({
    required this.icon,
    required this.title,
    required this.detail,
  });
}

/// DShot 类型值（ArduPilot MOT_PWM_TYPE / Q_M_PWM_TYPE）。
bool _isDShotPwmType(num? type) {
  if (type == null) return false;
  final t = type.toInt();
  return t >= 4 && t <= 8;
}

EscCalibrationFlow detectEscCalibrationFlow({
  required int autopilotType,
  required Map<String, dynamic> parameters,
}) {
  if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
    return EscCalibrationFlow.px4;
  }

  final hasEscCal = parameters.containsKey('ESC_CALIBRATION');
  final hasQEscCal = parameters.containsKey('Q_ESC_CAL');
  final qEnable = (parameters['Q_ENABLE'] as num?)?.toInt() ?? 0;
  final hasQFrame = parameters.containsKey('Q_FRAME_TYPE') ||
      parameters.containsKey('Q_FRAME_CLASS');

  if (hasQEscCal && (qEnable > 0 || hasQFrame)) {
    final pwmType = parameters['Q_M_PWM_TYPE'] as num?;
    if (_isDShotPwmType(pwmType)) {
      return EscCalibrationFlow.dshotSkip;
    }
    return EscCalibrationFlow.quadPlane;
  }

  if (hasEscCal) {
    final pwmType = parameters['MOT_PWM_TYPE'] as num?;
    if (_isDShotPwmType(pwmType)) {
      return EscCalibrationFlow.dshotSkip;
    }
    return EscCalibrationFlow.arduCopter;
  }

  if (hasQEscCal) {
    return EscCalibrationFlow.cruiseGuideOnly;
  }

  if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA) {
    return EscCalibrationFlow.cruiseGuideOnly;
  }

  return EscCalibrationFlow.unsupported;
}

/// PX4 ESC 校准 STATUSTEXT 状态。
enum Px4EscCalState {
  idle,
  waitingBattery,
  calibrating,
  success,
  failed,
}

class EscCalibrationPanel extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;
  final VoidCallback? onGoToMotorTest;

  const EscCalibrationPanel({
    super.key,
    required this.setParameterSync,
    this.onGoToMotorTest,
  });

  @override
  State<EscCalibrationPanel> createState() => _EscCalibrationPanelState();
}

class _EscCalibrationPanelState extends State<EscCalibrationPanel> {
  /// dispose 用的缓存引用。
  TelemetryProvider? _telemetry;

  bool _starting = false;
  bool _copterCalStarted = false;
  bool _quadPlaneCalStarted = false;
  Px4EscCalState _px4State = Px4EscCalState.idle;
  String? _px4StatusMessage;

  /// 用户手动勾选的步骤（调试用）。
  final Set<int> _doneSteps = {};

  void Function(String text)? _previousEscCalStatustextHandler;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    _telemetry = context.read<TelemetryProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final tp = context.read<TelemetryProvider>();
        _previousEscCalStatustextHandler = tp.onEscCalibrationStatustext;
        tp.onEscCalibrationStatustext = _handlePx4CalStatustext;
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    // 用缓存引用：dispose 里 context.read 会抛异常，兜底 catch 一吞，
    // statustext 回调就永远不会被还原，下一次进面板会串话。
    final tp = _telemetry;
    if (tp != null &&
        identical(tp.onEscCalibrationStatustext, _handlePx4CalStatustext)) {
      tp.onEscCalibrationStatustext = _previousEscCalStatustextHandler;
    }
    super.dispose();
  }

  void _handlePx4CalStatustext(String raw) {
    if (!raw.startsWith('[cal]')) return;
    var text = raw.substring('[cal]'.length).trim();
    if (text.startsWith('calibration started:')) return;

    if (text == 'Connect battery now') {
      setState(() {
        _px4State = Px4EscCalState.waitingBattery;
        _px4StatusMessage = null;
      });
      return;
    }
    if (text == 'Battery connected') {
      setState(() {
        _px4State = Px4EscCalState.calibrating;
        _px4StatusMessage = null;
      });
      return;
    }
    if (text.startsWith('calibration failed:')) {
      final detail = text.substring('calibration failed:'.length).trim();
      setState(() {
        _px4State = Px4EscCalState.failed;
        _px4StatusMessage = detail;
      });
      return;
    }
    if (text.startsWith('calibration done:')) {
      setState(() {
        _px4State = Px4EscCalState.success;
        _px4StatusMessage = null;
      });
      return;
    }
  }

  List<String> _splitSteps(String raw) =>
      raw.split('\n').where((s) => s.trim().isNotEmpty).toList();

  List<_CalStepItem> _stepsFromStrings(
    List<String> lines, {
    List<IconData>? icons,
  }) {
    final defaultIcons = [
      Icons.air,
      Icons.usb,
      Icons.tune,
      Icons.settings_remote,
      Icons.battery_charging_full,
      Icons.volume_up_outlined,
      Icons.check_circle_outline,
      Icons.restart_alt,
    ];
    final iconList = icons ?? defaultIcons;
    return [
      for (var i = 0; i < lines.length; i++)
        _CalStepItem(
          icon: iconList[i % iconList.length],
          title: _t(zh: '步骤 ${i + 1}', en: 'Step ${i + 1}'),
          detail: lines[i],
        ),
    ];
  }

  void _toggleStepDone(int index) {
    setState(() {
      if (_doneSteps.contains(index)) {
        _doneSteps.remove(index);
      } else {
        _doneSteps.add(index);
      }
    });
  }

  void _resetStepProgress() {
    setState(_doneSteps.clear);
  }

  Future<void> _cancelEscCalibration(
    AppLocalizations l,
    EscCalibrationFlow flow,
    TelemetryProvider tp,
  ) async {
    setState(() => _starting = true);
    try {
      bool ok = false;
      switch (flow) {
        case EscCalibrationFlow.quadPlane:
          ok = await widget.setParameterSync('Q_ESC_CAL', 0);
          break;
        case EscCalibrationFlow.arduCopter:
          ok = await widget.setParameterSync('ESC_CALIBRATION', 0);
          break;
        case EscCalibrationFlow.px4:
          final t = tp.telemetryData;
          ok = await MavlinkCommandBuilder.sendPreflightCalibrationCancel(
            ConnectionService(),
            t.systemId,
            t.componentId,
          );
          break;
        default:
          return;
      }
      if (!mounted) return;
      if (ok) {
        setState(() {
          _copterCalStarted = false;
          _quadPlaneCalStarted = false;
          _px4State = Px4EscCalState.idle;
          _px4StatusMessage = null;
          _doneSteps.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.escCalCancelDone)),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.escCalCancelFailed),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  bool _isCalActive(
    EscCalibrationFlow flow,
    ({bool connected, EscCalibrationFlow flow, Map<String, dynamic> params, int escCal, int qEscCal, bool armed}) state,
  ) {
    switch (flow) {
      case EscCalibrationFlow.quadPlane:
        return state.qEscCal != 0 || _quadPlaneCalStarted;
      case EscCalibrationFlow.arduCopter:
        return state.escCal != 0 || _copterCalStarted;
      case EscCalibrationFlow.px4:
        return _px4State != Px4EscCalState.idle &&
            _px4State != Px4EscCalState.success;
      default:
        return false;
    }
  }

  Widget _buildStartOrCancelButtons({
    required AppLocalizations l,
    required EscCalibrationFlow flow,
    required TelemetryProvider tp,
    required bool canStart,
    required VoidCallback onStart,
    required String startLabel,
    required ({bool connected, EscCalibrationFlow flow, Map<String, dynamic> params, int escCal, int qEscCal, bool armed}) state,
  }) {
    final calActive = _isCalActive(flow, state);
    if (calActive) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.tonalIcon(
            onPressed: _starting
                ? null
                : () => _cancelEscCalibration(l, flow, tp),
            icon: _starting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cancel_outlined),
            label: Text(l.escCalCancel),
            style: FilledButton.styleFrom(
              foregroundColor: Colors.orange.shade800,
              backgroundColor: AgcStatus.warning.withValues(alpha: 0.15),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l.escCalCancelHint,
            style: TextStyle(
              color: Colors.orange.shade700,
              fontSize: 11,
            ),
          ),
        ],
      );
    }
    return FilledButton.icon(
      onPressed: canStart && !_starting ? onStart : null,
      icon: _starting
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.play_arrow),
      label: Text(startLabel),
    );
  }

  Future<void> _startCopterCal(AppLocalizations l) async {
    setState(() {
      _starting = true;
      _doneSteps.clear();
    });
    try {
      final ok = await widget.setParameterSync(
        'ESC_CALIBRATION',
        MavlinkCommandBuilder.ESC_CALIBRATION_AUTO_ALL.toDouble(),
      );
      if (!mounted) return;
      if (ok) {
        setState(() {
          _copterCalStarted = true;
          _doneSteps.add(0);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.escCalCopterStarted)),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.escCalSetParamFailed),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _startQuadPlaneCal(AppLocalizations l) async {
    setState(() {
      _starting = true;
      _doneSteps.clear();
    });
    try {
      final ok = await widget.setParameterSync(
        'Q_ESC_CAL',
        MavlinkCommandBuilder.Q_ESC_CAL_THROTTLE_INPUT.toDouble(),
      );
      if (!mounted) return;
      if (ok) {
        setState(() {
          _quadPlaneCalStarted = true;
          _doneSteps.add(0);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.escCalQuadPlaneStarted)),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.escCalSetParamFailed),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _startPx4Cal(AppLocalizations l, TelemetryProvider tp) async {
    setState(() {
      _starting = true;
      _px4State = Px4EscCalState.idle;
      _px4StatusMessage = null;
      _doneSteps.clear();
    });
    try {
      final t = tp.telemetryData;
      final ok = await MavlinkCommandBuilder.sendEscCalibrationPx4(
        ConnectionService(),
        t.systemId,
        t.componentId,
      );
      if (!mounted) return;
      if (ok) {
        setState(() {
          _px4State = Px4EscCalState.waitingBattery;
          _doneSteps.add(0);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.escCalPx4Started)),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.escCalCommandFailed),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  int _autoActiveStep({
    required EscCalibrationFlow flow,
    required int escCal,
    required int qEscCal,
    required bool calStarted,
    required int totalSteps,
  }) {
    if (flow == EscCalibrationFlow.arduCopter) {
      if (!calStarted && escCal == 0) return 0;
      if (escCal != 0) return 1.clamp(0, totalSteps - 1);
      if (_doneSteps.length >= totalSteps) return totalSteps - 1;
      return (_doneSteps.length).clamp(0, totalSteps - 1);
    }
    if (flow == EscCalibrationFlow.quadPlane) {
      if (!calStarted && qEscCal == 0) return 0;
      if (qEscCal != 0) return 1.clamp(0, totalSteps - 1);
      if (calStarted && qEscCal == 0) return totalSteps - 1;
      return (_doneSteps.length).clamp(0, totalSteps - 1);
    }
    if (flow == EscCalibrationFlow.px4) {
      return switch (_px4State) {
        Px4EscCalState.idle => 0,
        Px4EscCalState.waitingBattery => 2,
        Px4EscCalState.calibrating => 3,
        Px4EscCalState.success => totalSteps - 1,
        Px4EscCalState.failed => 1,
      }.clamp(0, totalSteps - 1);
    }
    return 0;
  }

  Widget _warningBanner(AppLocalizations l, ColorScheme glass,
      {bool compact = false}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 8 : 12,
      ),
      decoration: BoxDecoration(
        color: AgcStatus.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AgcStatus.danger.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AgcStatus.danger.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.memory, color: AgcStatus.danger, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: compact
                ? Text(
                    l.escCalRemovePropsWarning,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: AgcType.bodySmall,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.escCalRemovePropsWarning,
                        style: TextStyle(
                          color: glass.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l.escCalAllMotorsNote,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required ColorScheme glass,
    required IconData icon,
    required String title,
    required Widget child,
    Color? accent,
  }) {
    return FcSettingsSectionCard(
      title: title,
      icon: icon,
      accentColor: accent ?? AgcStatus.info,
      showTitle: true,
      margin: EdgeInsets.zero,
      children: [child],
    );
  }

  Widget _buildProtocolAndGroups() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Am32PassthroughPrepSection(
          setParameterSync: widget.setParameterSync,
          onChanged: () {
            if (mounted) setState(() {});
          },
        ),
        EscProtocolConfigSection(
          setParameterSync: widget.setParameterSync,
          onProtocolChanged: () {
            if (mounted) setState(() {});
          },
        ),
        const PwmOutputGroupPanel(),
      ],
    );
  }

  Widget _liveStatusRow(
    ColorScheme glass, {
    required String label,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  ({
    Color tileBg,
    Color tileBorder,
    Color titleColor,
    Color detailColor,
    Color nodeColor,
    Color lineColor,
    Color checkColor,
  }) _stepTileColors(
    ColorScheme glass, {
    required bool isDark,
    required bool isActive,
    required bool isDone,
  }) {
    if (isDone) {
      return (
        tileBg: isDark
            ? AgcStatus.success.withValues(alpha: 0.2)
            : const Color(0xFFE8F5E9),
        tileBorder: isDark
            ? AgcStatus.success.withValues(alpha: 0.55)
            : const Color(0xFF81C784),
        titleColor: isDark ? Colors.white : const Color(0xFF1B5E20),
        detailColor: isDark ? const Color(0xFFDCEFE0) : const Color(0xFF2E7D32),
        nodeColor: Colors.green.shade600,
        lineColor: Colors.green.shade600,
        checkColor: Colors.green.shade600,
      );
    }
    if (isActive) {
      return (
        tileBg: isDark
            ? AgcStatus.info.withValues(alpha: 0.28)
            : const Color(0xFFE3F2FD),
        tileBorder: isDark
            ? Colors.lightBlueAccent.withValues(alpha: 0.7)
            : const Color(0xFF42A5F5),
        titleColor: isDark ? Colors.white : const Color(0xFF0D47A1),
        detailColor: isDark ? const Color(0xFFE3F2FD) : const Color(0xFF1565C0),
        nodeColor: isDark ? Colors.lightBlueAccent : const Color(0xFF1976D2),
        lineColor: isDark ? Colors.lightBlueAccent : const Color(0xFF1976D2),
        checkColor: isDark ? Colors.lightBlueAccent : const Color(0xFF1976D2),
      );
    }
    return (
      tileBg: isDark
          ? Colors.white.withValues(alpha: 0.1)
          : Colors.white.withValues(alpha: 0.95),
      tileBorder: isDark
          ? Colors.white.withValues(alpha: 0.22)
          : Colors.black.withValues(alpha: 0.14),
      titleColor: isDark ? Colors.white : const Color(0xFF212121),
      detailColor: isDark ? const Color(0xFFCCCCCC) : const Color(0xFF424242),
      nodeColor: isDark ? const Color(0xFFBBBBBB) : const Color(0xFF616161),
      lineColor: isDark
          ? Colors.white.withValues(alpha: 0.18)
          : Colors.black.withValues(alpha: 0.12),
      checkColor: isDark ? const Color(0xFFAAAAAA) : const Color(0xFF757575),
    );
  }

  Widget _stepTimeline({
    required ColorScheme glass,
    required List<_CalStepItem> steps,
    required int activeIndex,
    required bool showCheckboxes,
    bool compact = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hintColor = isDark ? const Color(0xFFCCCCCC) : const Color(0xFF555555);
    final stepGap = compact ? 8.0 : 12.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AgcRadius.xs),
                child: LinearProgressIndicator(
                  value: steps.isEmpty
                      ? 0
                      : (_doneSteps.length / steps.length).clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.08),
                  color: isDark ? Colors.lightGreenAccent : Colors.green.shade600,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${_doneSteps.length}/${steps.length}',
              style: TextStyle(
                color: isDark ? Colors.white : const Color(0xFF424242),
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_doneSteps.isNotEmpty) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: _t(zh: '重置步骤', en: 'Reset steps'),
                icon: Icon(
                  Icons.refresh,
                  size: 18,
                  color: isDark ? Colors.white70 : const Color(0xFF616161),
                ),
                onPressed: _resetStepProgress,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _t(zh: '点击每步右侧圆圈标记完成，便于现场调试', en: 'Tap the circle on each step to mark done'),
          style: TextStyle(color: hintColor, fontSize: 11, height: 1.3),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < steps.length; i++)
          _stepTimelineTile(
            glass: glass,
            step: steps[i],
            index: i,
            isLast: i == steps.length - 1,
            isActive: i == activeIndex,
            isDone: _doneSteps.contains(i),
            showCheckbox: showCheckboxes,
            compact: compact,
            bottomGap: stepGap,
          ),
      ],
    );
  }

  Widget _stepTimelineTile({
    required ColorScheme glass,
    required _CalStepItem step,
    required int index,
    required bool isLast,
    required bool isActive,
    required bool isDone,
    required bool showCheckbox,
    bool compact = false,
    double bottomGap = 12,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = _stepTileColors(
      glass,
      isDark: isDark,
      isActive: isActive,
      isDone: isDone,
    );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: compact ? 38 : 44,
            child: Column(
              children: [
                Container(
                  width: compact ? 32 : 36,
                  height: compact ? 32 : 36,
                  decoration: BoxDecoration(
                    color: colors.nodeColor.withValues(alpha: isDark ? 0.22 : 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.nodeColor,
                      width: isActive || isDone ? 2 : 1.5,
                    ),
                  ),
                  child: Icon(step.icon, size: compact ? 16 : 18, color: colors.nodeColor),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: colors.lineColor,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : bottomGap),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: showCheckbox ? () => _toggleStepDone(index) : null,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(
                      compact ? 10 : 12,
                      compact ? 8 : 10,
                      8,
                      compact ? 8 : 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.tileBg,
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      border: Border.all(
                        color: colors.tileBorder,
                        width: isActive || isDone ? 1.5 : 1,
                      ),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                step.title,
                                style: TextStyle(
                                  color: colors.titleColor,
                                  fontSize: compact ? 12 : 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: compact ? 2 : 4),
                              Text(
                                step.detail,
                                style: TextStyle(
                                  color: colors.detailColor,
                                  fontSize: compact ? 11 : 12,
                                  height: compact ? 1.35 : 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (showCheckbox)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(
                              isDone
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: colors.checkColor,
                              size: 24,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostCalActions(AppLocalizations l) {
    if (widget.onGoToMotorTest == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: FilledButton.tonalIcon(
        onPressed: widget.onGoToMotorTest,
        icon: const Icon(Icons.settings_input_component, size: 18),
        label: Text(l.escCalGoToMotorTest),
      ),
    );
  }

  Widget _buildCruiseGuide(AppLocalizations l, ColorScheme glass) {
    final tips = _splitSteps(l.escCalCruiseMethod1Steps);
    return _sectionCard(
      glass: glass,
      icon: Icons.flight_takeoff,
      title: l.escCalCruiseThrottleTitle,
      accent: Colors.teal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.escCalCruiseThrottleSubtitle,
            style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
          ),
          if (tips.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final tip in tips)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '· $tip',
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// 宽屏/横屏优先左右分栏，窄屏竖屏自动改为上下堆叠。
  bool _preferSideBySide(BoxConstraints constraints) {
    final w = constraints.maxWidth;
    if (w >= 480) return true;
    // 横屏手机等：宽度尚可且明显宽于高时仍尝试左右布局
    if (w >= 360 && constraints.maxHeight <= w * 1.15) return true;
    return false;
  }

  /// 配置区占满首行；下方左右并排（窄屏自动上下堆叠）。
  Widget _buildTopConfigBottomSplit({
    required Widget top,
    required Widget bottomLeft,
    Widget? bottomRight,
    double gap = 10,
    int bottomLeftFlex = 1,
    int bottomRightFlex = 1,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final sideBySide = _preferSideBySide(constraints);
        final Widget bottom;
        if (bottomRight != null) {
          bottom = sideBySide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: bottomLeftFlex, child: bottomLeft),
                    SizedBox(width: gap),
                    Expanded(flex: bottomRightFlex, child: bottomRight),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    bottomLeft,
                    SizedBox(height: gap),
                    bottomRight,
                  ],
                );
        } else {
          bottom = bottomLeft;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            top,
            SizedBox(height: gap),
            bottom,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;

    return Selector<TelemetryProvider,
        ({bool connected, EscCalibrationFlow flow, Map<String, dynamic> params, int escCal, int qEscCal, bool armed})>(
      selector: (_, tp) {
        final params = tp.parameters;
        final flow = detectEscCalibrationFlow(
          autopilotType: tp.telemetryData.autopilotType,
          parameters: params,
        );
        return (
          connected: tp.isConnected,
          flow: flow,
          params: params,
          escCal: (params['ESC_CALIBRATION'] as num?)?.toInt() ?? 0,
          qEscCal: (params['Q_ESC_CAL'] as num?)?.toInt() ?? 0,
          armed: tp.telemetryData.isArmed,
        );
      },
      builder: (context, state, _) {
        if (!state.connected) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.link_off, size: 48, color: glass.onSurfaceVariant),
                const SizedBox(height: 12),
                Text(
                  l.escCalNotConnected,
                  style: TextStyle(color: glass.onSurfaceVariant),
                ),
              ],
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide = _preferSideBySide(constraints);
            return SingleChildScrollView(
              padding: EdgeInsets.all(sideBySide ? 8 : 12),
              child: FcSettingsSectionCard(
                title: l.escCalibration,
                icon: Icons.electric_bolt,
                accentColor: AgcStatus.warning,
                children: [
                  _warningBanner(l, glass, compact: sideBySide),
                  SizedBox(height: sideBySide ? 10 : 14),
                  _buildFlowContent(context, l, glass, state),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFlowContent(
    BuildContext context,
    AppLocalizations l,
    ColorScheme glass,
    ({bool connected, EscCalibrationFlow flow, Map<String, dynamic> params, int escCal, int qEscCal, bool armed}) state,
  ) {
    switch (state.flow) {
      case EscCalibrationFlow.dshotSkip:
        return _buildTopConfigBottomSplit(
          top: _sectionCard(
            glass: glass,
            icon: Icons.speed,
            title: _t(zh: '数字电调', en: 'Digital ESC'),
            accent: AgcSpaceColors.orbitalPurple,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.escCalDshotSkipMessage,
                    style: TextStyle(color: glass.onSurface, fontSize: 13)),
                const SizedBox(height: 12),
                _buildProtocolAndGroups(),
                _buildPostCalActions(l),
              ],
            ),
          ),
          bottomLeft: _buildCruiseGuide(l, glass),
        );
      case EscCalibrationFlow.unsupported:
        return _buildTopConfigBottomSplit(
          top: _sectionCard(
            glass: glass,
            icon: Icons.info_outline,
            title: _t(zh: '不支持自动校准', en: 'Auto cal not available'),
            child: Text(l.escCalUnsupported,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13)),
          ),
          bottomLeft: _buildCruiseGuide(l, glass),
        );
      case EscCalibrationFlow.cruiseGuideOnly:
        return _buildTopConfigBottomSplit(
          top: _sectionCard(
            glass: glass,
            icon: Icons.info_outline,
            title: _t(zh: '巡航油门电调', en: 'Cruise throttle ESC'),
            accent: Colors.teal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.escCalCruiseOnlyIntro,
                    style: TextStyle(color: glass.onSurface, fontSize: 13)),
                const SizedBox(height: 12),
                _buildProtocolAndGroups(),
              ],
            ),
          ),
          bottomLeft: _buildCruiseGuide(l, glass),
        );
      case EscCalibrationFlow.arduCopter:
        return _buildCopterContent(l, glass, state);
      case EscCalibrationFlow.quadPlane:
        return _buildQuadPlaneContent(l, glass, state);
      case EscCalibrationFlow.px4:
        return _buildPx4Content(context, l, glass, state);
    }
  }

  Widget _buildCopterContent(
    AppLocalizations l,
    ColorScheme glass,
    ({bool connected, EscCalibrationFlow flow, Map<String, dynamic> params, int escCal, int qEscCal, bool armed}) state,
  ) {
    final canStart = state.escCal == 0 && !_starting;
    final tp = context.read<TelemetryProvider>();
    final steps = _stepsFromStrings(_splitSteps(l.escCalCopterSteps));
    final showSteps = _copterCalStarted || state.escCal != 0;
    final active = _autoActiveStep(
      flow: EscCalibrationFlow.arduCopter,
      escCal: state.escCal,
      qEscCal: 0,
      calStarted: _copterCalStarted,
      totalSteps: steps.length,
    );

    final config = _sectionCard(
      glass: glass,
      icon: Icons.hub,
      title: l.escCalCopterTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildProtocolAndGroups(),
          if (state.escCal != 0) ...[
            const SizedBox(height: 10),
            _liveStatusRow(
              glass,
              label: _t(zh: '电调校准状态', en: 'ESC cal status'),
              value: _t(
                zh: '${state.escCal}${AppText.ui('（已激活）')}',
                en: '${state.escCal} (active)',
              ),
              color: AgcStatus.warning,
              icon: Icons.pending_actions,
            ),
          ],
          const SizedBox(height: 14),
          _buildStartOrCancelButtons(
            l: l,
            flow: EscCalibrationFlow.arduCopter,
            tp: tp,
            canStart: canStart,
            onStart: () => _startCopterCal(l),
            startLabel: l.escCalStartAll,
            state: state,
          ),
        ],
      ),
    );

    final stepsPanel = _sectionCard(
      glass: glass,
      icon: Icons.route,
      title: l.escCalCopterStepsTitle,
      accent: AgcStatus.success,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _stepTimeline(
            glass: glass,
            steps: steps,
            activeIndex: active,
            showCheckboxes: true,
            compact: true,
          ),
          if (showSteps) _buildPostCalActions(l),
        ],
      ),
    );

    return _buildTopConfigBottomSplit(
      top: config,
      bottomLeft: stepsPanel,
      bottomRight: _buildCruiseGuide(l, glass),
    );
  }

  Widget _buildQuadPlaneContent(
    AppLocalizations l,
    ColorScheme glass,
    ({bool connected, EscCalibrationFlow flow, Map<String, dynamic> params, int escCal, int qEscCal, bool armed}) state,
  ) {
    final canStart = state.qEscCal == 0 && !_starting;
    final tp = context.read<TelemetryProvider>();
    final stepText = l.escCalQuadPlaneStepsMode1;
    final steps = _stepsFromStrings(_splitSteps(stepText));
    final showSteps = _quadPlaneCalStarted || state.qEscCal != 0;
    final active = _autoActiveStep(
      flow: EscCalibrationFlow.quadPlane,
      escCal: 0,
      qEscCal: state.qEscCal,
      calStarted: _quadPlaneCalStarted,
      totalSteps: steps.length,
    );

    final config = _sectionCard(
      glass: glass,
      icon: Icons.flight,
      title: l.escCalQuadPlaneTitle,
      accent: Colors.indigo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildProtocolAndGroups(),
          if (state.qEscCal != 0) ...[
            const SizedBox(height: 10),
            _liveStatusRow(
              glass,
              label: _t(zh: 'VTOL 电调校准', en: 'VTOL ESC cal'),
              value: _t(
                zh: '${state.qEscCal}${AppText.ui('（校准中）')}',
                en: '${state.qEscCal} (active)',
              ),
              color: AgcStatus.warning,
              icon: Icons.warning_amber_rounded,
            ),
          ],
          if (state.armed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _liveStatusRow(
                glass,
                label: _t(zh: '解锁状态', en: 'Armed'),
                value: _t(zh: '已解锁', en: 'ARMED'),
                color: AgcStatus.danger,
                icon: Icons.lock_open,
              ),
            ),
          const SizedBox(height: 14),
          _buildStartOrCancelButtons(
            l: l,
            flow: EscCalibrationFlow.quadPlane,
            tp: tp,
            canStart: canStart,
            onStart: () => _startQuadPlaneCal(l),
            startLabel: l.escCalStartVtolAll,
            state: state,
          ),
        ],
      ),
    );

    final stepsPanel = _sectionCard(
      glass: glass,
      icon: Icons.route,
      title: l.escCalQuadPlaneStepsMode1Title,
      accent: AgcStatus.success,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _stepTimeline(
            glass: glass,
            steps: steps,
            activeIndex: active,
            showCheckboxes: true,
            compact: true,
          ),
          if (showSteps) _buildPostCalActions(l),
        ],
      ),
    );

    return _buildTopConfigBottomSplit(
      top: config,
      bottomLeft: stepsPanel,
      bottomRight: _buildCruiseGuide(l, glass),
    );
  }

  Widget _buildPx4Content(
    BuildContext context,
    AppLocalizations l,
    ColorScheme glass,
    ({bool connected, EscCalibrationFlow flow, Map<String, dynamic> params, int escCal, int qEscCal, bool armed}) state,
  ) {
    final tp = context.read<TelemetryProvider>();
    final steps = _stepsFromStrings(_splitSteps(l.escCalPx4Steps));

    String px4StatusText;
    Color statusColor;
    IconData statusIcon;
    switch (_px4State) {
      case Px4EscCalState.idle:
        px4StatusText = l.escCalPx4Idle;
        statusColor = AgcSpaceColors.textTertiary;
        statusIcon = Icons.hourglass_empty;
        break;
      case Px4EscCalState.waitingBattery:
        px4StatusText = l.escCalPx4ConnectBattery;
        statusColor = AgcStatus.warning;
        statusIcon = Icons.battery_charging_full;
        break;
      case Px4EscCalState.calibrating:
        px4StatusText = l.escCalPx4Calibrating;
        statusColor = AgcStatus.info;
        statusIcon = Icons.sync;
        break;
      case Px4EscCalState.success:
        px4StatusText = l.escCalPx4Success;
        statusColor = AgcStatus.success;
        statusIcon = Icons.check_circle;
        break;
      case Px4EscCalState.failed:
        px4StatusText =
            '${l.escCalPx4Failed}${_px4StatusMessage != null ? ': $_px4StatusMessage' : ''}';
        statusColor = AgcStatus.danger;
        statusIcon = Icons.error_outline;
        break;
    }

    final active = _autoActiveStep(
      flow: EscCalibrationFlow.px4,
      escCal: 0,
      qEscCal: 0,
      calStarted: _px4State != Px4EscCalState.idle,
      totalSteps: steps.length,
    );

    final config = _sectionCard(
      glass: glass,
      icon: Icons.memory,
      title: l.escCalPx4Title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.usb, size: 14, color: glass.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l.escCalPx4UsbNote,
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildProtocolAndGroups(),
          const SizedBox(height: 14),
          _buildStartOrCancelButtons(
            l: l,
            flow: EscCalibrationFlow.px4,
            tp: tp,
            canStart: !_starting,
            onStart: () => _startPx4Cal(l, tp),
            startLabel: l.escCalStartAll,
            state: state,
          ),
        ],
      ),
    );

    final stepsPanel = _sectionCard(
      glass: glass,
      icon: Icons.route,
      title: _t(zh: '校准步骤', en: 'Calibration steps'),
      accent: statusColor == AgcSpaceColors.textTertiary ? AgcStatus.success : statusColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_px4State != Px4EscCalState.idle)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _liveStatusRow(
                glass,
                label: _t(zh: '飞控状态', en: 'FC status'),
                value: px4StatusText,
                color: statusColor,
                icon: statusIcon,
              ),
            ),
          _stepTimeline(
            glass: glass,
            steps: steps,
            activeIndex: active,
            showCheckboxes: _px4State != Px4EscCalState.idle,
            compact: true,
          ),
          if (_px4State == Px4EscCalState.success) _buildPostCalActions(l),
        ],
      ),
    );

    return _buildTopConfigBottomSplit(
      top: config,
      bottomLeft: stepsPanel,
    );
  }
}
