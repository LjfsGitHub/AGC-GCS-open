import 'dart:async';
import 'dart:math' as math;

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_breakpoints.dart';
import '../providers/telemetry_provider.dart';
import 'three_d/attitude_3d_view.dart';
import '../theme/agc_tokens.dart';
import '../utils/app_text.dart';
import '../utils/latency_probe.dart';
import 'attitude_indicator_widget.dart';
import 'flight_mode_dialog.dart';

const double _kRadToDeg = 180.0 / math.pi;
const double _kDegToRad = math.pi / 180.0;

/// 姿态符号校准位：3D 场景按 INAV/MSP 约定做 -pitch 绕 X / -roll 绕 Z /
/// -yaw 绕 Y，而 MAVLink ATTITUDE 是 NED 系。真机目视逐轴校准结果：俯仰需
/// 取反、横滚保持原符号、航向保持原符号（两轴并不一致，勿统一取反）。
/// 只作用于渲染层；数值区始终显示真实角度，不受影响。
const double kAttitudeSignRoll = 1.0;
const double kAttitudeSignPitch = -1.0;
const double kAttitudeSignYaw = 1.0;

/// 左右分栏阈值：与项目教程区左侧筛选断点保持一致（内容宽 ≥720 且高 ≥480）。
/// 这里读的是卡片自身 LayoutBuilder.maxWidth，不是 MediaQuery 全屏宽，
/// 因为设备详情页会被嵌入设备中心的窄栏。
const double kAttitudeSplitWidth = 720;
const double kAttitudeSplitMinHeight = 480;

/// 桌面 / Pad 采样间隔（20Hz）；手机由父页面按内容宽度传入。
// UI 采样必须快于数据到达，否则会额外叠加半拍延迟。
// 2026-11-30 A/B 实测：降到 100ms 后 p95 反而从 ~38ms 升到 ~43ms，
// 故保持 50ms。详见 docs/BLE延迟p95长尾根因分析-2026-11-30.md。
const Duration kAttitudeSampleIntervalDesktop = Duration(milliseconds: 50);
const Duration kAttitudeSampleIntervalPhone = Duration(milliseconds: 50);

/// 角度量化到 0.5°，静止时避免无意义的重建与 JS 注入。
double _quantize(double v) {
  if (v.isNaN || v.isInfinite) return 0;
  return (v * 2).roundToDouble() / 2;
}

double _normalizeHeading(double deg) {
  if (deg.isNaN || deg.isInfinite) return 0;
  return ((deg % 360) + 360) % 360;
}

/// 高频遥测快照。整页不再订阅 TelemetryProvider 的每次 notifyListeners，
/// 由本卡片以固定频率直接读取，配合 == 比较做到「静止零重建」。
class _AttitudeSample {
  const _AttitudeSample({
    this.rollDeg = 0,
    this.pitchDeg = 0,
    this.yawDeg = 0,
    this.mavType = 0,
    this.flightMode = '',
    this.armed = false,
    this.voltage = 0,
    this.battery = 0,
    this.satellites = 0,
    this.gpsFixType = 0,
  });

  static const zero = _AttitudeSample();

  final double rollDeg;
  final double pitchDeg;
  final double yawDeg;
  final int mavType;
  final String flightMode;
  final bool armed;
  final double voltage;
  final int battery;
  final int satellites;
  final int gpsFixType;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _AttitudeSample &&
          runtimeType == other.runtimeType &&
          rollDeg == other.rollDeg &&
          pitchDeg == other.pitchDeg &&
          yawDeg == other.yawDeg &&
          mavType == other.mavType &&
          flightMode == other.flightMode &&
          armed == other.armed &&
          voltage == other.voltage &&
          battery == other.battery &&
          satellites == other.satellites &&
          gpsFixType == other.gpsFixType;

  @override
  int get hashCode => Object.hash(
        rollDeg,
        pitchDeg,
        yawDeg,
        mavType,
        flightMode,
        armed,
        voltage,
        battery,
        satellites,
        gpsFixType,
      );
}

/// 设备详情页主视觉：实时 3D 姿态 + 三轴角度 + 飞行状态。
///
/// 复用通用 Three.js 姿态视图（[Attitude3DView]）；Windows 缺
/// WebView2 或加载失败时自动降级为 2D 姿态球。未连接 / MSP 链路时不挂载
/// WebView，避免空白页常驻一个原生视图进程。
class DeviceAttitudeCard extends StatefulWidget {
  const DeviceAttitudeCard({
    super.key,
    required this.connected,
    required this.connecting,
    required this.isMsp,
    this.isRemoteGuest = false,
    this.sampleInterval = kAttitudeSampleIntervalDesktop,
    this.onConnect,
    this.onOpenFlightControl,
  });

  final bool connected;
  final bool connecting;
  final bool isMsp;
  final bool isRemoteGuest;

  /// 由父页面按内容宽度决定：手机 5Hz，Pad / 桌面 10Hz。
  final Duration sampleInterval;

  final VoidCallback? onConnect;
  final VoidCallback? onOpenFlightControl;

  /// MAV_TYPE → INAV 3D 模型名。至少覆盖固定翼与多旋翼两大类，常见轴数细分到
  /// 对应模型；未识别机型不猜，回落 fallback（调用方另做机型粘性，避免
  /// HEARTBEAT 短暂丢失时模型闪成 BACK 卡片）。
  static String modelNameForMavType(int mavType) {
    switch (mavType) {
      // 固定翼 / VTOL 固定翼平台
      case 1: // FIXED_WING
      case 19: // VTOL_TAILSITTER_DUOROTOR
      case 20: // VTOL_TAILSITTER_QUADROTOR
      case 21: // VTOL_TILTROTOR
      case 22: // VTOL_FIXEDROTOR
      case 23: // VTOL_TAILSITTER
      case 24: // VTOL_TILTWING
        return 'twin_plane';
      // 多旋翼
      case 2: // QUADROTOR
      case 3: // COAXIAL
      case 4: // HELICOPTER
      case 14: // OCTOROTOR（无八轴模型，用四轴代表）
      case 29: // DODECAROTOR
      case 35: // DECAROTOR
      case 43:
        return 'quad_x';
      case 13: // HEXAROTOR
        return 'hex_x';
      case 15: // TRICOPTER
        return 'tricopter';
      default: // 0 GENERIC / 地面车辆 / 未识别
        return 'fallback';
    }
  }

  @override
  State<DeviceAttitudeCard> createState() => _DeviceAttitudeCardState();
}

class _DeviceAttitudeCardState extends State<DeviceAttitudeCard>
    with WidgetsBindingObserver {
  Timer? _sampler;
  Duration? _samplerInterval;
  bool _foreground = true;

  /// 路由是否可见。push 新页面后本卡片所在路由变 offstage，
  /// TickerMode.of(context) 会转 false —— 此时必须停掉 20Hz 采样与
  /// WebView2 executeScript（跨进程调用打到正在销毁的宿主会闪退）。
  bool _routeVisible = true;
  TelemetryProvider? _telemetryProvider;
  _AttitudeSample _sample = _AttitudeSample.zero;

  /// 3D 模型专用的平滑角度。
  ///
  /// 实测这条 BLE 链路 ATTITUDE 只有 5Hz 左右（飞控触发 stream_slowdown 把所有
  /// 流统一压到 5Hz），直接按原值刷新就是"每 200ms 猛跳一下"。这里每 50ms
  /// 向目标值逼近一段，把跳变摊成滑动 —— 和竞品观感接近，代价是几十毫秒的黏滞。
  double _s3dRoll = 0;
  String _probeLine = '';
  double _s3dPitch = 0;
  double _s3dYaw = 0;
  bool _s3dInit = false;
  bool _fallback2d = false;
  bool _cameraControl = false;

  /// HEARTBEAT 可能短暂无 mavType（0），此时沿用上一次有效机型，避免
  /// 采样抖动把 3D 模型切成 fallback 的 BACK 卡片。
  int _lastValidMavType = 0;

  int get _effectiveMavType =>
      _sample.mavType > 0 ? _sample.mavType : _lastValidMavType;

  bool get _live => widget.connected && !widget.isMsp;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final telemetry = context.read<TelemetryProvider>();
    _telemetryProvider = telemetry;
    telemetry.addListener(_onTelemetryChanged);
    if (_live) _sample = _readSample();
    _syncSampler();
  }

  void _onTelemetryChanged() {
    // 不 setState，只同步采样器开关；参数加载开始/结束时停/启 50ms 采样。
    _syncSampler();
  }

  @override
  void didUpdateWidget(covariant DeviceAttitudeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 断开/重连时重置平滑初值，避免从上一台设备的角度一路滑过去。
    if (oldWidget.connected != widget.connected) {
      _s3dInit = false;
    }
    // 重新连接时给 3D 一次重试机会（例如上一次只是临时加载失败）。
    if (!oldWidget.connected && widget.connected) _fallback2d = false;
    _syncSampler();
    // didUpdateWidget 后必然 rebuild，无需额外 setState。
    if (!_live && _sample != _AttitudeSample.zero) {
      _sample = _AttitudeSample.zero;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 路由被 push 覆盖后 TickerMode 转 false，停采样 + 停 JS 注入。
    final visible = TickerMode.of(context);
    if (visible != _routeVisible) {
      _routeVisible = visible;
      _syncSampler();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasForeground = _foreground;
    _foreground = state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (_foreground != wasForeground) {
      _syncSampler();
      // 回到前台立刻补一帧，避免等待下一个周期才恢复姿态。
      if (_foreground && _live) _tick();
    }
  }

  bool get _shouldPauseForParamLoad {
    try {
      return _telemetryProvider?.isLoadingParameters ?? false;
    } catch (_) {
      return false;
    }
  }

  void _syncSampler() {
    if (!_live || !_foreground || !_routeVisible || _shouldPauseForParamLoad) {
      _sampler?.cancel();
      _sampler = null;
      _samplerInterval = null;
      return;
    }
    if (_sampler != null && _samplerInterval == widget.sampleInterval) return;
    _sampler?.cancel();
    _samplerInterval = widget.sampleInterval;
    _sampler = Timer.periodic(widget.sampleInterval, (_) => _tick());
  }

  void _tick() {
    if (!mounted || !_live || !_routeVisible || _shouldPauseForParamLoad) {
      // 参数加载期间主动停掉 50ms 采样，把主线程还给 MAVFTP 解析与 UI 刷新。
      _sampler?.cancel();
      _sampler = null;
      _samplerInterval = null;
      return;
    }
    final next = _readSample();

    // 3D 角度平滑：3D 页面内部已有 18ms tau 指数平滑 + 角速度外推，
    // 这里原先用 0.45（每拍只逼近 45%）属于双重滤波：30° 阶跃要 400~800ms
    // 才收敛，还会低估角速度让外推变差。改成 0.85 只做极轻的抗抖，
    // 主体平滑交给 3D 内部——阶跃响应降到 ~100ms，肉眼明显跟手。
    if (!_s3dInit) {
      _s3dRoll = next.rollDeg;
      _s3dPitch = next.pitchDeg;
      _s3dYaw = next.yawDeg;
      _s3dInit = true;
    } else {
      _s3dRoll = _approachAngle(_s3dRoll, next.rollDeg, 0.85);
      _s3dPitch = _approachAngle(_s3dPitch, next.pitchDeg, 0.85);
      _s3dYaw = _approachAngle(_s3dYaw, next.yawDeg, 0.85);
    }

    // 数据没变但模型还在趋近 → 仍要刷新，否则会停在半途。
    // 门槛从 0.05° 抬到 0.15°：0.85 系数下一拍就收敛到 <15%，
    // 避免数据静止时仍以 20Hz 持续 setState + JS 注入（曾经的长尾巴）。
    final stillMoving = (_s3dRoll - next.rollDeg).abs() > 0.15 ||
        (_s3dPitch - next.pitchDeg).abs() > 0.15 ||
        (_s3dYaw - next.yawDeg).abs() > 0.15;
    // 全字段量化后相等 → 不 setState，也不触发 didUpdateWidget → 无 JS 注入。
    final probe = LatencyProbe.enabled ? LatencyProbe.latest : '';
    if (next != _sample || stillMoving || probe != _probeLine) {
      _probeLine = probe;
      setState(() => _sample = next);
    }
  }

  /// 角度逼近，处理 0/360 环绕（取最短弧）。
  static double _approachAngle(double from, double to, double t) {
    var diff = (to - from) % 360;
    if (diff > 180) diff -= 360;
    if (diff < -180) diff += 360;
    return from + diff * t;
  }

  _AttitudeSample _readSample() {
    final p = context.read<TelemetryProvider>();
    final t = p.telemetryData;
    if (t.mavType > 0) _lastValidMavType = t.mavType;
    return _AttitudeSample(
      // MAVLink ATTITUDE 在 provider 里以弧度存放；3D 视图 setAttitude 需要度。
      rollDeg: _quantize(t.roll * _kRadToDeg),
      pitchDeg: _quantize(t.pitch * _kRadToDeg),
      yawDeg: _quantize(_normalizeHeading(t.yaw * _kRadToDeg)),
      mavType: t.mavType,
      flightMode: t.flightMode,
      armed: p.isArmedForDisplay,
      voltage: (t.voltage * 10).roundToDouble() / 10,
      battery: t.batteryRemaining,
      satellites: t.satellitesVisible,
      gpsFixType: t.gpsFixType,
    );
  }

  static String _gpsLabel(int fix) {
    if (fix >= 6) return 'RTK FIX';
    if (fix == 5) return 'RTK';
    if (fix == 4) return 'DGPS';
    if (fix == 3) return '3D';
    if (fix == 2) return '2D';
    return 'NO FIX';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _telemetryProvider?.removeListener(_onTelemetryChanged);
    _sampler?.cancel();
    _sampler = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AgcSurface.sectionCard(context, radius: AgcRadius.md),
      padding: const EdgeInsets.all(AgcSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeader(context),
          const SizedBox(height: AgcSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final screenH = MediaQuery.sizeOf(context).height;
              final compact = AppBreakpoints.isCompactHeight(context);
              final wide = w >= kAttitudeSplitWidth &&
                  screenH >= kAttitudeSplitMinHeight;
              // 卡片高度由内容 + padding 自然撑开，不用 minHeight 凑数。
              final height = wide
                  ? (w >= AppBreakpoints.tablet ? 290.0 : 260.0) -
                      (compact ? 40 : 0)
                  : (compact ? 160.0 : 200.0);
              final viewer = _buildViewer(context, height);
              final metrics = SizedBox(
                height: wide ? height : null,
                child: _buildMetrics(context),
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: viewer),
                    const SizedBox(width: AgcSpacing.sm),
                    Expanded(flex: 2, child: metrics),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  viewer,
                  const SizedBox(height: AgcSpacing.sm),
                  metrics,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final accent = AgcSurface.accent(context);
    return Row(
      children: [
        Icon(Icons.flight, size: 16, color: accent),
        const SizedBox(width: 6),
        Text(
          AppText.tr('实时姿态', 'Live attitude'),
          style: TextStyle(
            color: AgcSurface.textPrimary(context),
            fontSize: AgcType.body,
            fontWeight: AgcType.semibold,
          ),
        ),
        const SizedBox(width: 8),
        _StatusChip(
          connected: widget.connected,
          connecting: widget.connecting,
          remoteGuest: widget.isRemoteGuest,
          noAttitudeStream: widget.isMsp && widget.connected,
        ),
        const SizedBox(width: 6),
        if (_live)
          Flexible(
            child: Text(
              DeviceAttitudeCard.modelNameForMavType(_effectiveMavType),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AgcSurface.textTertiary(context),
                fontSize: AgcType.micro,
                fontFamily: 'monospace',
              ),
            ),
          ),
        if (_probeLine.isNotEmpty)
          Expanded(
            flex: 3,
            child: Text(
              _probeLine,
              maxLines: 3,
              style: const TextStyle(fontSize: 9, height: 1.15, color: Color(0xFF8FD18F)),
            ),
          ),
        const Spacer(),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: AppText.tr(
            _cameraControl ? '关闭视角拖拽' : '允许拖拽旋转视角',
            _cameraControl ? 'Disable camera drag' : 'Enable camera drag',
          ),
          icon: Icon(
            Icons.rotate_right,
            size: 18,
            color: _cameraControl
                ? accent
                : AgcSurface.textTertiary(context),
          ),
          onPressed: _live && !_fallback2d
              ? () => setState(() => _cameraControl = !_cameraControl)
              : null,
        ),
      ],
    );
  }

  Widget _buildViewer(BuildContext context, double height) {
    final s = _sample;
    return SizedBox(
      height: height,
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: AgcSurface.panel(context)),
              if (!_live)
                _buildPlaceholder(context)
              else if (_fallback2d)
                Center(
                  child: AttitudeIndicatorWidget(
                    pitch: s.pitchDeg * _kDegToRad,
                    roll: s.rollDeg * _kDegToRad,
                    yaw: s.yawDeg * _kDegToRad,
                    size: math.min(180, height - 24),
                  ),
                )
              else
                Attitude3DView(
                  modelName: DeviceAttitudeCard.modelNameForMavType(
                      _effectiveMavType),
                  // 路由被覆盖/退后台时停推姿态，避免跨进程 JS 打到正在销毁的宿主。
                  active: _routeVisible && _foreground,
                  // 仅 3D 渲染层套用符号校准位，数值区保持真实角度。
                  // 角度用本地平滑值（数据只有 ~5Hz），数字仍用原始值。
                  rollDeg: _s3dRoll * kAttitudeSignRoll,
                  pitchDeg: _s3dPitch * kAttitudeSignPitch,
                  yawDeg: _s3dYaw * kAttitudeSignYaw,
                  yawFixDeg: 0,
                  enableCameraControl: _cameraControl,
                  onError: (_) {
                    if (mounted) setState(() => _fallback2d = true);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    final icon = widget.isMsp
        ? Icons.memory_outlined
        : (widget.connecting ? Icons.sync_rounded : Icons.link_off_rounded);
    final message = widget.isMsp
        ? AppText.tr('INAV/MSP 链路暂无实时姿态流', 'No live attitude stream on INAV/MSP')
        : (widget.connecting
            ? AppText.tr('正在连接设备…', 'Connecting to device…')
            : AppText.tr('连接设备后显示实时姿态', 'Connect a device to see live attitude'));
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 30, color: AgcSurface.textTertiary(context)),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AgcSurface.textSecondary(context),
                fontSize: AgcType.caption,
              ),
            ),
            if (widget.isMsp && widget.onOpenFlightControl != null) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: widget.onOpenFlightControl,
                icon: const Icon(Icons.tune, size: 16),
                label: Text(AppText.tr('打开 INAV 配置器', 'Open INAV configurator')),
              ),
            ] else if (!widget.connected &&
                !widget.connecting &&
                widget.onConnect != null) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: widget.onConnect,
                icon: const Icon(Icons.link, size: 16),
                label: Text(AppText.tr('连接', 'Connect')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMetrics(BuildContext context) {
    final s = _sample;
    final l10n = AppLocalizations.of(context)!;
    // MSP 链路没有姿态流，绝不能显示 0.0° / DISARMED / 0.0V 这类假的零值。
    final shown = _live;
    final modeLabel = shown
        ? FlightModeItem.getDisplayLabelForModeName(
            s.flightMode,
            context,
            mavType: s.mavType,
          )
        : '--';
    final armedLabel = shown ? (s.armed ? 'ARMED' : 'DISARMED') : '--';
    final batteryLabel = shown
        ? '${s.voltage.toStringAsFixed(1)}V · ${s.battery}%'
        : '--';
    final gpsLabel = shown
        ? '${s.satellites} · ${_gpsLabel(s.gpsFixType)}'
        : '--';

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _AxisValue(
                label: AppText.tr('俯仰', 'Pitch'),
                value: s.pitchDeg,
                shown: shown,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _AxisValue(
                label: AppText.tr('横滚', 'Roll'),
                value: s.rollDeg,
                shown: shown,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _AxisValue(
                label: AppText.tr('航向', 'Heading'),
                value: s.yawDeg,
                heading: true,
                shown: shown,
              ),
            ),
          ],
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    icon: Icons.flight_takeoff,
                    label: l10n.flightMode,
                    value: modeLabel,
                    accent: AgcPalette.mission,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _MiniStat(
                    icon: s.armed ? Icons.lock_open : Icons.lock_outline,
                    label: l10n.armStatus,
                    value: armedLabel,
                    accent: s.armed && shown
                        ? AgcStatus.danger
                        : AgcSurface.cyan(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    icon: Icons.battery_charging_full,
                    label: l10n.battery,
                    value: batteryLabel,
                    accent: AgcPalette.flightControl,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _MiniStat(
                    icon: Icons.satellite_alt,
                    label: 'GPS',
                    value: gpsLabel,
                    accent: AgcSurface.accent(context),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.connected,
    required this.connecting,
    required this.remoteGuest,
    required this.noAttitudeStream,
  });

  final bool connected;
  final bool connecting;
  final bool remoteGuest;

  /// INAV/MSP 链路没有实时姿态流，不能显示「实时」误导用户。
  final bool noAttitudeStream;

  @override
  Widget build(BuildContext context) {
    final color = noAttitudeStream
        ? AgcPalette.secondary
        : (connected
            ? AgcPalette.mission
            : (connecting ? AgcPalette.flightControl : AgcPalette.secondary));
    final label = noAttitudeStream
        ? AppText.tr('无姿态流', 'No attitude stream')
        : (connected
            ? (remoteGuest
                ? AppText.tr('远端实时', 'Remote live')
                : AppText.tr('实时', 'Live'))
            : (connecting
                ? AppText.tr('连接中', 'Connecting')
                : AppText.tr('离线', 'Offline')));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AgcRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: AgcType.micro,
              fontWeight: AgcType.medium,
            ),
          ),
        ],
      ),
    );
  }
}

class _AxisValue extends StatelessWidget {
  const _AxisValue({
    required this.label,
    required this.value,
    this.heading = false,
    this.shown = true,
  });

  final String label;
  final double value;
  final bool heading;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final text = !shown
        ? '--'
        : (heading
            ? '${value.toStringAsFixed(0)}°'
            : '${value.toStringAsFixed(1)}°');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: AgcSurface.carbon(context).withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AgcSurface.textTertiary(context),
              fontSize: AgcType.micro,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            text,
            maxLines: 1,
            style: TextStyle(
              color: AgcSurface.textPrimary(context),
              fontSize: 17,
              fontWeight: AgcType.semibold,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: AgcSurface.carbon(context).withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 11, color: accent),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AgcSurface.textTertiary(context),
                    fontSize: AgcType.micro,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AgcSurface.textPrimary(context),
              fontSize: AgcType.caption,
              fontWeight: AgcType.medium,
            ),
          ),
        ],
      ),
    );
  }
}
