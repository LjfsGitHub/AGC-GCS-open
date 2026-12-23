import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../three_d/attitude_3d_view.dart';
import '../../utils/app_text.dart';
import '../../utils/webview2_check.dart';
import '../device_attitude_card.dart';
import '../../theme/agc_tokens.dart';

/// 六面校准演示：姿态序列 + 时间轴（纯逻辑，不依赖 Flutter 渲染）。
///
/// 顺序沿用项目里已有的加速度计六点校准图标/命名，保证两处演示一致：
/// 正面朝上(底面朝下) → 左侧 → 右侧 → 机头朝下 → 机头朝上 → 背面朝下。
/// 每个面：先从上一个姿态过渡过来，再保持该姿态绕竖直轴转一整圈，最后短暂停顿。
enum CalibrationDemoPhase { settling, spinning, holding }

class CompassCalibrationDemoPose {
  const CompassCalibrationDemoPose({
    required this.labelZh,
    required this.labelEn,
    required this.rollDeg,
    required this.pitchDeg,
    required this.iconAsset,
  });

  final String labelZh;
  final String labelEn;
  final double rollDeg;
  final double pitchDeg;

  /// 已有的 2D 六面示意图，供 WebView2 不可用时降级展示。
  final String iconAsset;

  String get label => AppText.tr(labelZh, labelEn);
}

const List<CompassCalibrationDemoPose> kCompassCalibrationDemoPoses = [
  CompassCalibrationDemoPose(
    labelZh: '正面朝上（底面朝下）',
    labelEn: 'Upright (bottom face down)',
    rollDeg: 0,
    pitchDeg: 0,
    iconAsset: 'assets/images/calibration/accel_down.png',
  ),
  // rollDeg 使用 INAV/MSP 约定：正滚转 = 右侧朝下。
  // 3D 页面按 -rollDeg 绕 Z 轴旋转模型（模型 +X 为右翼），故左侧朝下取 -90。
  CompassCalibrationDemoPose(
    labelZh: '左侧朝下',
    labelEn: 'Left side down',
    rollDeg: -90,
    pitchDeg: 0,
    iconAsset: 'assets/images/calibration/accel_left.png',
  ),
  CompassCalibrationDemoPose(
    labelZh: '右侧朝下',
    labelEn: 'Right side down',
    rollDeg: 90,
    pitchDeg: 0,
    iconAsset: 'assets/images/calibration/accel_right.png',
  ),
  CompassCalibrationDemoPose(
    labelZh: '机头朝下',
    labelEn: 'Nose down',
    rollDeg: 0,
    pitchDeg: 90,
    iconAsset: 'assets/images/calibration/accel_front.png',
  ),
  CompassCalibrationDemoPose(
    labelZh: '机头朝上（机尾朝下）',
    labelEn: 'Nose up (tail down)',
    rollDeg: 0,
    pitchDeg: -90,
    iconAsset: 'assets/images/calibration/accel_back.png',
  ),
  CompassCalibrationDemoPose(
    labelZh: '背面朝下',
    labelEn: 'Top face down',
    rollDeg: 180,
    pitchDeg: 0,
    iconAsset: 'assets/images/calibration/accel_up.png',
  ),
];

class CompassCalibrationDemoFrame {
  const CompassCalibrationDemoFrame({
    required this.stepIndex,
    required this.phase,
    required this.rollDeg,
    required this.pitchDeg,
    required this.yawDeg,
    required this.stepProgress,
    required this.totalProgress,
  });

  final int stepIndex;
  final CalibrationDemoPhase phase;

  /// 传给 3D 视图的角度，单位度（JS 侧按 -pitch/-roll/-yaw 旋转）。
  final double rollDeg;
  final double pitchDeg;
  final double yawDeg;

  /// 0..1
  final double stepProgress;
  final double totalProgress;

  bool sameAs(CompassCalibrationDemoFrame other) =>
      stepIndex == other.stepIndex &&
      phase == other.phase &&
      rollDeg == other.rollDeg &&
      pitchDeg == other.pitchDeg &&
      yawDeg == other.yawDeg &&
      stepProgress == other.stepProgress &&
      totalProgress == other.totalProgress;
}

class CompassCalibrationDemoTimeline {
  const CompassCalibrationDemoTimeline({this.speed = 1.0});

  final double speed;
  static const Duration settling = Duration(milliseconds: 800);
  static const Duration spinning = Duration(milliseconds: 3200);
  static const Duration holding = Duration(milliseconds: 400);
  static const int stepCount = 6;

  static Duration get stepDuration => settling + spinning + holding;

  double get _effectiveSpeed => speed <= 0 ? 1.0 : speed;

  Duration _scaled(Duration d) =>
      Duration(microseconds: (d.inMicroseconds / _effectiveSpeed).round());

  Duration get scaledStepDuration => _scaled(stepDuration);
  Duration get cycleDuration => scaledStepDuration * stepCount;

  CompassCalibrationDemoFrame frameAt(Duration elapsed) {
    final stepUs = scaledStepDuration.inMicroseconds;
    final cycleUs = stepUs * stepCount;
    final settleUs = _scaled(settling).inMicroseconds;
    final spinUs = _scaled(spinning).inMicroseconds;
    var us = elapsed.inMicroseconds;
    if (us < 0) us = 0;
    // 循环播放；非循环时由调用方把 elapsed 钳在 cycleDuration - 1 微秒。
    us %= cycleUs;
    final stepIndex = us ~/ stepUs;
    final inStepUs = us - stepIndex * stepUs;
    final pose = kCompassCalibrationDemoPoses[stepIndex];
    final prev = kCompassCalibrationDemoPoses[
        (stepIndex - 1 + stepCount) % stepCount];

    late final double rollDeg;
    late final double pitchDeg;
    late final double yawDeg;
    late final CalibrationDemoPhase phase;

    if (inStepUs < settleUs) {
      final t = inStepUs / settleUs;
      final eased = _ease(t);
      rollDeg = _lerp(prev.rollDeg, pose.rollDeg, eased);
      pitchDeg = _lerp(prev.pitchDeg, pose.pitchDeg, eased);
      yawDeg = 0;
      phase = CalibrationDemoPhase.settling;
    } else if (inStepUs < settleUs + spinUs) {
      final t = (inStepUs - settleUs) / spinUs;
      rollDeg = pose.rollDeg;
      pitchDeg = pose.pitchDeg;
      // yaw 作用在 modelWrapper（世界竖直轴），任何姿态下都是「水平转一圈」。
      yawDeg = 360 * t;
      phase = CalibrationDemoPhase.spinning;
    } else {
      rollDeg = pose.rollDeg;
      pitchDeg = pose.pitchDeg;
      yawDeg = 360; // 与 0° 视觉等价，下一步过渡不会跳变
      phase = CalibrationDemoPhase.holding;
    }

    final stepProgress = inStepUs / stepUs;
    return CompassCalibrationDemoFrame(
      stepIndex: stepIndex,
      phase: phase,
      rollDeg: _q(rollDeg),
      pitchDeg: _q(pitchDeg),
      yawDeg: _q(yawDeg),
      stepProgress: _qPercent(stepProgress),
      totalProgress: _qPercent((stepIndex + stepProgress) / stepCount),
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
  static double _ease(double t) => t * t * (3 - 2 * t);
  static double _q(double v) => (v * 2).roundToDouble() / 2;
  static double _qPercent(double v) => (v * 100).roundToDouble() / 100;
}

/// 传给 3D 视图的参数。测试可通过 [CompassCalibrationDemoDialog.viewBuilder]
/// 注入替身，避免在 widget 测试里初始化真实 WebView 插件。
class CompassCalibrationDemoViewArgs {
  const CompassCalibrationDemoViewArgs({
    required this.modelName,
    required this.rollDeg,
    required this.pitchDeg,
    required this.yawDeg,
    required this.onError,
  });

  final String modelName;
  final double rollDeg;
  final double pitchDeg;
  final double yawDeg;
  final ValueChanged<String> onError;
}

/// 可选的 3D 模型（键为 INAV 资源里的模型名）。
const Map<String, ({String zh, String en})> kCompassDemoModelOptions = {
  'fallback': (zh: '通用', en: 'Generic'),
  'twin_plane': (zh: '固定翼', en: 'Fixed wing'),
  'quad_x': (zh: '四轴', en: 'Quad X'),
  'hex_x': (zh: '六轴', en: 'Hex X'),
  'tricopter': (zh: '三轴', en: 'Tricopter'),
  'flying_wing': (zh: '飞翼', en: 'Flying wing'),
};

/// 打开「校准示意」弹窗。不要求已连接设备，纯教学演示。
Future<void> showCompassCalibrationDemoDialog(
  BuildContext context, {
  int mavType = 0,
  int initialStep = 0,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => CompassCalibrationDemoDialog(
      mavType: mavType,
      initialStep: initialStep,
    ),
  );
}

/// 罗盘校准说明区里的六面示意图缩略条（可见、可点）。
/// 点击任意一个面会打开 3D 演示并直接定位到该面，避免只能从头播放。
class CompassCalibrationPoseStrip extends StatelessWidget {
  const CompassCalibrationPoseStrip({super.key, this.mavType = 0});

  final int mavType;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          AppText.tr('点击示意图查看 3D 六面演示',
              'Tap a pose to open the 3D six-face guide'),
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < kCompassCalibrationDemoPoses.length; i++)
              Tooltip(
                message: kCompassCalibrationDemoPoses[i].label,
                child: InkWell(
                  onTap: () => showCompassCalibrationDemoDialog(
                    context,
                    mavType: mavType,
                    initialStep: i,
                  ),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 46,
                    height: 46,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Image.asset(
                      kCompassCalibrationDemoPoses[i].iconAsset,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.flight,
                        size: 24,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class CompassCalibrationDemoDialog extends StatefulWidget {
  const CompassCalibrationDemoDialog({
    super.key,
    this.mavType = 0,
    this.initialStep = 0,
    this.viewBuilder,
    this.force2d = false,
  });

  final int mavType;

  /// 打开时直接定位到第 N 面（0-based），用于点击示意图缩略条。
  final int initialStep;

  /// 强制使用 2D 六面图（WebView2 缺失时的替代路径，也便于回归测试）。
  final bool force2d;

  /// 仅用于测试注入；生产为 null，使用真实 [Attitude3DView]。
  final Widget Function(BuildContext context, CompassCalibrationDemoViewArgs args)?
      viewBuilder;

  @override
  State<CompassCalibrationDemoDialog> createState() =>
      _CompassCalibrationDemoDialogState();
}

class _CompassCalibrationDemoDialogState
    extends State<CompassCalibrationDemoDialog> with WidgetsBindingObserver {
  static const Duration _tick = Duration(milliseconds: 50);

  late String _modelName;
  late final Future<WebView2CheckResult> _webView2 = checkWebView2Runtime();
  late CompassCalibrationDemoFrame _frame;
  Timer? _timer;
  DateTime? _lastTick;
  Duration _elapsed = Duration.zero;
  bool _playing = true;
  bool _loop = true;
  bool _suspended = false;
  late bool _fallback2d;
  double _speed = 1.0;

  CompassCalibrationDemoTimeline get _timeline =>
      CompassCalibrationDemoTimeline(speed: _speed);

  @override
  void initState() {
    super.initState();
    // 实时姿态卡对未知机型保守回落 fallback（那个 BACK 卡片），但这里只是
    // 教学演示且可手动换模型：未连接/未知机型默认给固定翼，避免误看成故障。
    final mapped = DeviceAttitudeCard.modelNameForMavType(widget.mavType);
    _modelName = mapped == 'fallback' ? 'twin_plane' : mapped;
    _fallback2d = widget.force2d;
    final step = widget.initialStep.clamp(
        0, CompassCalibrationDemoTimeline.stepCount - 1);
    if (step > 0) {
      _elapsed = _timeline.scaledStepDuration * step +
          Duration(
              microseconds: (CompassCalibrationDemoTimeline.settling
                          .inMicroseconds /
                      _speed)
                  .round()) +
          const Duration(milliseconds: 1);
    }
    _frame = _timeline.frameAt(_elapsed);
    WidgetsBinding.instance.addObserver(this);
    _syncTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final suspended = state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive;
    if (suspended == _suspended) return;
    _suspended = suspended;
    _lastTick = null;
    _syncTimer();
  }

  void _syncTimer() {
    final shouldRun = _playing && !_suspended;
    if (shouldRun && _timer == null) {
      _lastTick = DateTime.now();
      _timer = Timer.periodic(_tick, _onTick);
    } else if (!shouldRun && _timer != null) {
      _timer!.cancel();
      _timer = null;
      _lastTick = null;
    }
  }

  void _onTick(Timer timer) {
    final now = DateTime.now();
    final last = _lastTick;
    _lastTick = now;
    if (!_playing) return;
    var delta = last == null ? _tick : now.difference(last);
    // 后台恢复 / 系统休眠后不要一次跳过整个演示；测试环境的 fake clock
    // 也可能返回 0，此时按标称帧间隔推进。
    if (delta <= Duration.zero || delta > const Duration(milliseconds: 500)) {
      delta = _tick;
    }
    _elapsed += delta;
    _publish();
  }

  void _publish() {
    final cycle = _timeline.cycleDuration;
    if (!_loop && _elapsed >= cycle) {
      _elapsed = Duration(microseconds: cycle.inMicroseconds - 1);
      _playing = false;
      _syncTimer();
    }
    final next = _timeline.frameAt(_elapsed);
    if (next.sameAs(_frame)) return;
    if (!mounted) return;
    setState(() => _frame = next);
  }

  void _togglePlay() {
    setState(() {
      _playing = !_playing;
      _lastTick = null;
    });
    _syncTimer();
  }

  void _jumpToStep(int step) {
    final scaledStep = _timeline.scaledStepDuration;
    final settle = Duration(
        microseconds: (CompassCalibrationDemoTimeline.settling.inMicroseconds /
                _speed)
            .round());
    setState(() {
      _elapsed = scaledStep * step + settle + const Duration(milliseconds: 1);
      _lastTick = null;
    });
    _publish();
  }

  void _replay() {
    setState(() {
      _elapsed = Duration.zero;
      _playing = true;
      _lastTick = null;
    });
    _syncTimer();
    _publish();
  }

  void _setSpeed(double speed) {
    if (speed <= 0 || speed == _speed) return;
    final oldStep = _timeline.scaledStepDuration.inMicroseconds;
    final newStep =
        CompassCalibrationDemoTimeline(speed: speed).scaledStepDuration;
    final ratio = newStep.inMicroseconds / oldStep;
    setState(() {
      _elapsed = Duration(
          microseconds: (_elapsed.inMicroseconds * ratio).round());
      _speed = speed;
      _lastTick = null;
    });
    _publish();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _t(String zh, String en) => AppText.tr(zh, en);

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final double width = math.min(screen.width - 32, 760.0).clamp(280.0, 760.0).toDouble();
    final double height = math.min(screen.height - 48, 620.0).clamp(320.0, 620.0).toDouble();
    final scheme = Theme.of(context).colorScheme;
    final pose = kCompassCalibrationDemoPoses[_frame.stepIndex];

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AgcRadius.md)),
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 标题栏
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.view_in_ar_outlined, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _t('校准示意 · 六面旋转演示', 'Calibration guide · 6-face rotation'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _t('关闭', 'Close'),
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            // 3D 演示区：固定位置 + RepaintBoundary，避免窗口尺寸变化时重建 WebView。
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  child: RepaintBoundary(child: _buildView(context)),
                ),
              ),
            ),
            // 当前步骤
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: scheme.primary,
                    child: Text(
                      '${_frame.stepIndex + 1}/${CompassCalibrationDemoTimeline.stepCount}',
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          pose.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        Text(
                          _t('保持该面朝下，绕竖直轴缓慢旋转一圈',
                              'Hold this face down, rotate one full turn around the vertical axis'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _PhaseChip(phase: _frame.phase),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: LinearProgressIndicator(
                value: _frame.totalProgress.clamp(0.0, 1.0),
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // 控制条：Wrap 适配手机窄屏
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(
                    tooltip: _playing ? _t('暂停', 'Pause') : _t('播放', 'Play'),
                    icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                    onPressed: _togglePlay,
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    tooltip: _t('上一面', 'Previous face'),
                    icon: const Icon(Icons.skip_previous),
                    onPressed: () => _jumpToStep(
                        (_frame.stepIndex - 1 + CompassCalibrationDemoTimeline.stepCount) %
                            CompassCalibrationDemoTimeline.stepCount),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    tooltip: _t('下一面', 'Next face'),
                    icon: const Icon(Icons.skip_next),
                    onPressed: () => _jumpToStep(
                        (_frame.stepIndex + 1) % CompassCalibrationDemoTimeline.stepCount),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    tooltip: _t('重播', 'Replay'),
                    icon: const Icon(Icons.replay),
                    onPressed: _replay,
                    visualDensity: VisualDensity.compact,
                  ),
                  _SmallDropdown<double>(
                    label: _t('速度', 'Speed'),
                    value: _speed,
                    items: const [
                      DropdownMenuItem(value: 0.5, child: Text('0.5x')),
                      DropdownMenuItem(value: 1.0, child: Text('1x')),
                      DropdownMenuItem(value: 2.0, child: Text('2x')),
                    ],
                    onChanged: (v) => _setSpeed(v ?? 1.0),
                  ),
                  _SmallDropdown<String>(
                    label: _t('模型', 'Model'),
                    value: kCompassDemoModelOptions.containsKey(_modelName)
                        ? _modelName
                        : 'fallback',
                    items: [
                      for (final entry in kCompassDemoModelOptions.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(AppText.tr(entry.value.zh, entry.value.en)),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null || v == _modelName) return;
                      setState(() => _modelName = v);
                    },
                  ),
                  FilterChip(
                    label: Text(_t('循环', 'Loop')),
                    selected: _loop,
                    onSelected: (v) => setState(() => _loop = v),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildView(BuildContext context) {
    final args = CompassCalibrationDemoViewArgs(
      modelName: _modelName,
      rollDeg: _frame.rollDeg,
      pitchDeg: _frame.pitchDeg,
      yawDeg: _frame.yawDeg,
      onError: _on3dError,
    );
    final inject = widget.viewBuilder;
    if (inject != null) return inject(context, args);
    if (_fallback2d) return _StaticPoseStrip(frame: _frame);
    return FutureBuilder<WebView2CheckResult>(
      future: _webView2,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.data?.installed != true) {
          return _StaticPoseStrip(frame: _frame);
        }
        return Attitude3DView(
          // 固定 key：机型切换只走 setModel 注入，不重建 WebView。
          key: const ValueKey('compass-calibration-demo-3d'),
          modelName: _modelName,
          rollDeg: _frame.rollDeg,
          pitchDeg: _frame.pitchDeg,
          yawDeg: _frame.yawDeg,
          yawFixDeg: 0,
          enableCameraControl: false,
          onError: _on3dError,
        );
      },
    );
  }

  void _on3dError(String message) {
    if (!mounted || _fallback2d) return;
    setState(() => _fallback2d = true);
  }
}

class _PhaseChip extends StatelessWidget {
  const _PhaseChip({required this.phase});

  final CalibrationDemoPhase phase;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    late final String zh;
    late final String en;
    late final Color color;
    switch (phase) {
      case CalibrationDemoPhase.settling:
        zh = '摆放中';
        en = 'Positioning';
        color = scheme.tertiary;
        break;
      case CalibrationDemoPhase.spinning:
        zh = '旋转一圈';
        en = 'Rotating 360°';
        color = scheme.primary;
        break;
      case CalibrationDemoPhase.holding:
        zh = '保持';
        en = 'Hold';
        color = scheme.secondary;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        AppText.tr(zh, en),
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _SmallDropdown<T> extends StatelessWidget {
  const _SmallDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
          const SizedBox(width: 4),
          DropdownButton<T>(
            value: value,
            items: items,
            onChanged: onChanged,
            underline: const SizedBox.shrink(),
            isDense: true,
            style: TextStyle(fontSize: AgcType.bodySmall, color: scheme.onSurface),
          ),
        ],
      ),
    );
  }
}

/// WebView2 缺失 / 3D 加载失败时的降级：复用已有六面 2D 图标，
/// 仍按时间轴高亮当前面并标注「旋转一圈」，演示不中断。
class _StaticPoseStrip extends StatelessWidget {
  const _StaticPoseStrip({required this.frame});

  final CompassCalibrationDemoFrame frame;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerLow,
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppText.tr('3D 不可用，已切换为六面示意图',
                  '3D unavailable — showing the 2D face guide'),
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < kCompassCalibrationDemoPoses.length; i++)
                  _PoseTile(
                    pose: kCompassCalibrationDemoPoses[i],
                    active: i == frame.stepIndex,
                    spinning: i == frame.stepIndex &&
                        frame.phase == CalibrationDemoPhase.spinning,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PoseTile extends StatelessWidget {
  const _PoseTile({
    required this.pose,
    required this.active,
    required this.spinning,
  });

  final CompassCalibrationDemoPose pose;
  final bool active;
  final bool spinning;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final border = active ? scheme.primary : scheme.outlineVariant;
    return Container(
      width: 92,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: active
            ? scheme.primary.withValues(alpha: 0.10)
            : scheme.surface,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: border, width: active ? 2 : 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            pose.iconAsset,
            width: 48,
            height: 48,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.flight,
              size: 40,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            pose.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: AgcType.micro, color: scheme.onSurface),
          ),
          if (spinning)
            Text(
              AppText.tr('旋转一圈', '360° turn'),
              style: TextStyle(fontSize: 9, color: scheme.primary),
            ),
        ],
      ),
    );
  }
}
