import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'dart:math' as math;
import 'package:provider/provider.dart';
import '../models/telemetry_data.dart';
import '../providers/telemetry_speed_unit_provider.dart';
import '../widgets/telemetry_hud/telemetry_hud_top_bar_config.dart';
import '../utils/flight_duration_tracker.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// MP 地面站风格：单一矩形方块内集成姿态、航向、垂直速度、高度及底部状态数据，无独立底部栏。
class MpStyleAttitudeDisplayWidget extends StatelessWidget {
  final TelemetryData telemetry;
  final bool isArmed;
  final bool useRelativeAltitude;
  final double homeDistanceM;
  final double flightDistanceM;
  final Duration flightDuration;

  /// 是否具备「总时间 / 总航程」的真实累积数据。
  ///
  /// 地面站页持有飞行轨迹与 FlightDurationTracker，传 true 显示真实值；
  /// 飞控概览页没有这条累积链路，传 false 渲染 `--`，避免把 `00:00 / 0m`
  /// 误呈现成「本次没飞」。离家距离仍由 HOME 点自算，不受此开关影响。
  final bool showFlightStats;

  const MpStyleAttitudeDisplayWidget({
    super.key,
    required this.telemetry,
    required this.isArmed,
    this.useRelativeAltitude = true,
    this.homeDistanceM = 0,
    this.flightDistanceM = 0,
    this.flightDuration = Duration.zero,
    this.showFlightStats = true,
  });

  /// 1:1 正方形布局，支持左右上下移动、滚轮/双指缩放。
  static const double designSize = 300;
  static const double designWidth = designSize;
  static const double designHeight = designSize;
  static const double aspectRatio = 1.0; // 1:1

  static bool _isZh(BuildContext context) =>
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

  static String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

  @override
  Widget build(BuildContext context) {
    const double width = designWidth;
    const double totalHeight = designHeight;
    // MP: 航向条高度 = Height/14（与 Mission Planner HUD.cs 一致）
    final double compassHeight = totalHeight / 14.0;
    // 底部状态栏高度，预留足够空间避免溢出
    final double bottomHeight = totalHeight / 2.5;
    final double mainHeight = totalHeight - compassHeight - bottomHeight;

    // 外形固定为正方形，不随姿态变化；超出部分裁切为正方形
    // Windows 125%/150% 文字缩放会把底部状态栏撑出 10+px，仪表按设计字号绘制
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: ClipRect(
        clipBehavior: Clip.hardEdge,
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: SizedBox(
            width: width,
            height: totalHeight,
            child: ClipRRect(
            borderRadius: BorderRadius.circular(AgcRadius.md),
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                // 整块：天空+地面+地平线+左右刻度（一体绘制且随横滚旋转，避免变形）
                Positioned.fill(
                  child: RepaintBoundary(
                    child: _MpAttitudeSmoother(
                      pitch: telemetry.pitch,
                      roll: telemetry.roll,
                      builder: (context, pitch, roll) => CustomPaint(
                        painter: _MpAttitudePainter(
                          pitch: pitch,
                          roll: roll,
                          totalHeight: totalHeight,
                          compassHeight: compassHeight,
                          mainHeight: mainHeight,
                          // 左侧黑框按需求显示地速（m/s）
                          verticalSpeedMps: telemetry.vz,
                          altitudeM: useRelativeAltitude
                              ? telemetry.relativeAltitudeM
                              : telemetry.altitudeM,
                          groundSpeedMps: telemetry.displayGroundSpeedMs,
                        ),
                        size: Size(width, totalHeight),
                      ),
                    ),
                  ),
                ),
                // 顶部航向（直接叠在天空上，无黑条）
                _buildCompassBar(context, width, compassHeight),
                // 右上角：信号强度（向下偏移15px避开航向）
                Positioned(
                  top: 19,
                  right: 8,
                  child: Builder(
                    builder: (context) {
                      // 与 Mission Planner 一致：优先显示 GCS 链路质量 linkQualityGcs（基于 MAVLink 收包/丢包统计）
                      final int linkQualityGcs = telemetry.linkQualityGcs;
                      final int lq = telemetry.lq;
                      final int rssi = telemetry.rssi;
                      final int displayLq = linkQualityGcs > 0
                          ? linkQualityGcs
                          : (lq > 0 ? lq : 0);
                      final String signalStr = displayLq > 0
                          ? 'LQ ${displayLq.clamp(0, 100)}%'
                          : (rssi > 0
                              ? 'RSSI $rssi%'
                              : _t(context, zh: '信号 --', en: 'Signal --'));
                      final bool signalOk = displayLq > 0 || rssi > 0;
                      return Text(
                        signalStr,
                        style: TextStyle(
                          color: signalOk
                              ? Colors.white.withValues(alpha: 0.95)
                              : Colors.red,
                          fontSize: AgcType.micro,
                        ),
                      );
                    },
                  ),
                ),
                // 底部数据（直接叠在地面色块上，内含解锁状态；中央大文字移到底部区域上一行中间）
                _buildBottomRow(
                    context, width, compassHeight, mainHeight, bottomHeight),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildCompassBar(BuildContext context, double w, double h) {
    double headingDeg = telemetry.heading / 100.0; // cdeg -> deg
    if (headingDeg < 0) headingDeg += 360;
    if (headingDeg >= 360) headingDeg -= 360;

    final labels = <String>[];
    for (int i = 0; i <= 8; i++) {
      final deg = (headingDeg - 90 + i * 30).round() % 360;
      if (deg % 90 == 0) {
        labels.add(const {0: 'N', 90: 'E', 180: 'S', 270: 'W'}[deg] ?? '$deg');
      } else {
        labels.add('$deg');
      }
    }
    final centerIndex = 4;
    final centerVal = headingDeg;

    // 与 MP 一致：地面航向（预测飞行轨迹方向）在航向条上画粗黑线
    double relDeg = telemetry.courseOverGround - headingDeg;
    while (relDeg > 180) relDeg -= 360;
    while (relDeg < -180) relDeg += 360;
    const double padH = 10.0;
    final double slotWidth = (w - padH * 2) / 9;
    final double cogX = w / 2 + (relDeg / 30.0) * slotWidth;

    return Positioned(
      left: 0,
      top: 0,
      width: w,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: padH, vertical: 3),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (int i = 0; i < labels.length; i++) ...[
                  if (i == centerIndex)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.arrow_drop_down,
                            color: Colors.red, size: 20),
                        Text(
                          centerVal.toStringAsFixed(1),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: AgcType.bodySmall,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      labels[i],
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.95),
                        fontSize: AgcType.micro,
                      ),
                    ),
                ],
              ],
            ),
          ),
          // 地面航向（COG）粗黑线：与 MP HUD 一致，表示预测/实际飞行轨迹方向
          if (telemetry.displayGroundSpeedMs > 0.5 &&
              cogX >= padH &&
              cogX <= w - padH)
            Positioned(
              left: cogX - 2,
              top: 0,
              width: 4,
              height: h,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBottomRow(
    BuildContext context,
    double w,
    double top,
    double mainH,
    double bottomH,
  ) {
    final localizations = AppLocalizations.of(context)!;
    final speedUnit = context.watch<TelemetrySpeedUnitProvider>().unit;
    final airSpeedText = TelemetrySpeedUnitProvider.formatMs(
      telemetry.displayAirSpeedMs,
      speedUnit,
      spaced: false,
    );
    final groundSpeedText = TelemetrySpeedUnitProvider.formatMs(
      telemetry.displayGroundSpeedMs,
      speedUnit,
      spaced: false,
    );
    final v = telemetry.voltage;
    final c = telemetry.current;
    final batPct = telemetry.batteryRemaining;
    final batteryS = context.select<TelemetryHudTopBarConfig, int>(
      (c) => c.batteryS,
    );
    final cellV = BatterySHelper.cellVoltage(v, batteryS);
    final resolvedS = BatterySHelper.resolvedS(v, batteryS);
    final batteryVoltText = cellV != null
        ? '${cellV.toStringAsFixed(2)}v${resolvedS != null ? '/${resolvedS}S' : ''}'
        : '${v.toStringAsFixed(2)}v';
    final flightTimeText = showFlightStats
        ? FlightDurationTracker.format(flightDuration)
        : '--';
    final rangeText =
        showFlightStats ? '${flightDistanceM.toStringAsFixed(0)}m' : '--';
    final rangeCompareText = showFlightStats
        ? '${flightDistanceM.toStringAsFixed(0)}m>${homeDistanceM.toStringAsFixed(0)}'
        : '--';
    final gpsOk = telemetry.gpsFixType >= 3 && telemetry.satellitesVisible > 0;
    // 与「更多数据」一致：fixType 0=未连接，1=未定位，≥3=有定位；不按卫星数区分
    final String gpsStatusText = gpsOk
        ? 'GPS:${telemetry.satellitesVisible}'
        : (telemetry.gpsFixType == 0
            ? _t(context, zh: 'GPS:未连接', en: 'GPS:Not connected')
            : _t(context, zh: 'GPS:未定位', en: 'GPS:No fix'));
    final rawMode = telemetry.flightMode;
    final modeStr = (_isZh(context) && rawMode.toUpperCase() == 'UNKNOWN')
        ? AppText.ui('未知')
        : rawMode;
    final statusText = isArmed
        ? localizations.armed
        : (telemetry.prearmOk
            ? localizations.readyToArm
            : localizations.notReadyToArm);
    final bool isNotReadyToArm = !isArmed && !telemetry.prearmOk;

    const TextStyle textStyle = TextStyle(color: Colors.white, fontSize: AgcType.bodySmall);
    const TextStyle warnStyle = TextStyle(color: Colors.red, fontSize: AgcType.bodySmall);

    const double rowSpacing = 2.0; // 上下行间距（收紧避免溢出）
    const double colSpacing = 2.0; // 左右列内每行间距

    return Positioned(
      left: 0,
      top: top + mainH,
      width: w,
      height: bottomH,
      child: ClipRect(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
          child: FittedBox(
            fit: BoxFit.contain,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: w - 20,
              child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              // 上一行：左侧空速/地速/离家，右侧飞行模式/距离/航程（三行一一对齐）
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                          '${_t(context, zh: '空速', en: 'Airspeed')} $airSpeedText',
                          style: textStyle),
                      SizedBox(height: colSpacing),
                      Text(
                          '${_t(context, zh: '地速', en: 'Ground speed')} $groundSpeedText',
                          style: textStyle),
                      SizedBox(height: colSpacing),
                      Text(
                          '${_t(context, zh: '总时间', en: 'Flight time')} $flightTimeText',
                          style: textStyle),
                      SizedBox(height: colSpacing),
                      Text(
                          '${_t(context, zh: '离家距离', en: 'Distance to home')} ${homeDistanceM.toStringAsFixed(0)}m',
                          style: textStyle),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(modeStr, style: textStyle),
                      SizedBox(height: colSpacing),
                      Text(rangeCompareText, style: textStyle),
                      SizedBox(height: colSpacing),
                      Text(
                          '${_t(context, zh: '总航程', en: 'Total range')} $rangeText',
                          style: textStyle),
                    ],
                  ),
                ],
              ),
              SizedBox(height: rowSpacing),
              // 中间一行：解锁状态居中（与 MP 一致：准备解锁/已解锁白色，未准备解锁红色）
              Center(
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: isNotReadyToArm ? Colors.red : Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(height: rowSpacing),
              // 底部一行：电池 | EKF Vibe | GPS
              // 三段文字在 280px 设计宽度下遇到大字体 / 长单位会横向溢出
              // （右侧内容被 ClipRect 裁掉）。按内容比例分配宽度并仅在超宽时
              // 等比缩小：正常字体下不缩放，视觉与原 spaceBetween 布局一致。
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    flex: 3,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${_t(context, zh: '电池1', en: 'Battery1')} $batteryVoltText ${c.toStringAsFixed(1)} A $batPct%',
                        style: textStyle,
                      ),
                    ),
                  ),
                  Flexible(
                    flex: 2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Text(_t(context, zh: 'EKF 振动', en: 'EKF Vibe'),
                          style: textStyle),
                    ),
                  ),
                  Flexible(
                    flex: 2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(gpsStatusText,
                          style: gpsOk ? textStyle : warnStyle),
                    ),
                  ),
                ],
              ),
            ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 姿态平滑外壳：把原始 ATTITUDE 频率（BLE 下 20Hz）铺成 60fps 连续运动。
///
/// 2026-11-30：此前本 HUD 把 pitch/roll 直接交给 painter，数据一变就整帧跳值，
/// 20Hz 下肉眼可见「一跳一跳」，同一份遥测明显比 3D 姿态和地图姿态球更顿。
///
/// 采用与 3D 姿态（`assets/inav/setup_3d/index.html` 的 `SMOOTH_TAU`）**同一套
/// 时间基指数逼近**，而不是固定时长的缓动：
///   shown += (target - shown) * (1 - exp(-dt / tau))
/// 固定时长缓动在 20Hz 下每 50ms 就要从 0 重新加速一次，速度曲线呈锯齿状，
/// 会残留约 20Hz 的「脉动感」；指数逼近的速度是连续的，因此更接近 3D 的观感。
///
/// tau 随实测数据间隔自适应（interval * 0.45，夹在 15~110ms）：
/// - 20Hz（50ms）→ 22ms，3τ≈66ms 覆盖一个采样周期，额外迟滞可忽略；
/// - 5Hz（200ms）→ 90ms，把慢链路的台阶也铺满；上限 110ms 防止夸张滞后。
///
/// 2026-12-01 追加：平滑只解决「帧不够」，解决不了「目标本身是台阶」。
/// 概况页曾把弧度当度量化（0.5 rad ≈ 28.6°），HUD 每 28.6° 才收到一个目标，
/// 叠加本层插值后表现为「缓缓挪一下再卡住」。数据源侧的量化/采样已一并修正，
/// 本层只负责把 20~30Hz 的目标铺成 60fps。
///
/// 数据停止后会自动收敛并停掉 Ticker，不常驻刷帧。
class _MpAttitudeSmoother extends StatefulWidget {
  const _MpAttitudeSmoother({
    required this.pitch,
    required this.roll,
    required this.builder,
  });

  final double pitch;
  final double roll;
  final Widget Function(BuildContext context, double pitch, double roll) builder;

  @override
  State<_MpAttitudeSmoother> createState() => _MpAttitudeSmootherState();
}

class _MpAttitudeSmootherState extends State<_MpAttitudeSmoother>
    with SingleTickerProviderStateMixin {
  /// rad；≈0.11°，低于此视为未变化，避免悬停时解析噪声触发无意义动画。
  static const double _angleEpsilon = 0.002;

  /// 收敛判定阈值（rad，≈0.011°）。
  static const double _settleEpsilon = 2e-4;

  /// 目标值静默多久后停掉 Ticker（秒）。20Hz 正常间隔 50ms，留足丢包容忍。
  static const double _idleStopSeconds = 0.3;

  late final Ticker _ticker;

  double _targetPitch = 0, _targetRoll = 0;
  double _shownPitch = 0, _shownRoll = 0;

  /// 指数逼近时间常数（秒），按数据间隔自适应。
  double _tau = 0.02;

  /// 自行累计的 ticker 时间（秒），用于判断静默时长；不依赖墙钟，便于测试。
  double _elapsedSeconds = 0;
  double _lastTargetAt = 0;
  Duration _lastFrameElapsed = Duration.zero;

  /// 上一次有效数据到达时刻（微秒），用于推断真实数据间隔。
  int? _lastSampleUs;

  @override
  void initState() {
    super.initState();
    // 必须在此创建：createTicker 依赖 TickerMode 祖先查找，惰性初始化若拖到
    // dispose 才首次触发，会因 State 已失活而断言失败。
    _ticker = createTicker(_onTick);
    _shownPitch = _targetPitch = widget.pitch;
    _shownRoll = _targetRoll = widget.roll;
  }

  @override
  void didUpdateWidget(covariant _MpAttitudeSmoother old) {
    super.didUpdateWidget(old);
    final pitchChanged = (widget.pitch - _targetPitch).abs() > _angleEpsilon;
    final rollChanged = (widget.roll - _targetRoll).abs() > _angleEpsilon;
    if (!pitchChanged && !rollChanged) return;

    _targetPitch = widget.pitch;
    _targetRoll = widget.roll;
    _tau = _resolveTau();
    _lastTargetAt = _elapsedSeconds;

    if (!_ticker.isActive) {
      _lastFrameElapsed = Duration.zero;
      _ticker.start();
    }
  }

  /// 按相邻两帧数据的实际间隔推导时间常数；异常间隔（首帧/断流恢复）回退默认值。
  double _resolveTau() {
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    final prevUs = _lastSampleUs;
    _lastSampleUs = nowUs;
    if (prevUs == null) return 0.02;
    final intervalSec = (nowUs - prevUs) / 1e6;
    if (intervalSec < 0.008 || intervalSec > 0.4) return 0.02;
    // 0.45 保证 3τ ≥ 一个采样周期：若 3τ 短于周期，动画会提前收敛然后干等到
    // 下一个目标，形成「动一半 → 冻住」的脉动，比不插值更难受。
    return (intervalSec * 0.45).clamp(0.015, 0.11);
  }

  void _onTick(Duration elapsed) {
    if (!mounted) return;

    final rawDt = (elapsed - _lastFrameElapsed).inMicroseconds / 1e6;
    _lastFrameElapsed = elapsed;
    // 首帧 dt=0；切后台/卡顿后的超长 dt 直接夹断，避免一步跳到目标。
    final dt = rawDt.clamp(0.0, 0.1);
    if (dt <= 0) return;

    _elapsedSeconds += dt;
    final k = 1 - math.exp(-dt / _tau);
    _shownPitch += (_targetPitch - _shownPitch) * k;
    _shownRoll += (_targetRoll - _shownRoll) * k;

    final converged = (_targetPitch - _shownPitch).abs() < _settleEpsilon &&
        (_targetRoll - _shownRoll).abs() < _settleEpsilon;
    final idleSeconds = _elapsedSeconds - _lastTargetAt;

    if (converged && idleSeconds > _idleStopSeconds) {
      // 对齐到精确目标后停帧，避免长期保留一个 ticker 白白刷新。
      _shownPitch = _targetPitch;
      _shownRoll = _targetRoll;
      _ticker.stop();
      _lastFrameElapsed = Duration.zero;
      if (mounted) setState(() {});
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _shownPitch, _shownRoll);

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// HUD 文字排版缓存。
///
/// 这块仪表每帧要画 30+ 段文字（俯仰梯两侧刻度、横滚刻度、左右数值框）。
/// 原来每段都是即席 `TextPainter(...)..layout()` —— 一次完整的字体解析 + 字形整形，
/// 20Hz 时还能忍，铺到 60fps 后就是单项最大开销，低端平板上直接把帧率拉下去，
/// 表现为「插值了反而更卡」。文字内容与字号都是有限集合，缓存住即可。
///
/// TextPainter 排好版后是不可变的，重复 paint 是安全的；字号由 totalHeight 推导，
/// 正常只有 3~4 个取值，缓存规模天然有界。
class _HudTextCache {
  static final Map<String, TextPainter> _pool = <String, TextPainter>{};

  static TextPainter of(String text, double fontSize) {
    final key = '$text|${fontSize.toStringAsFixed(2)}';
    final cached = _pool[key];
    if (cached != null) return cached;
    // 兜底：异常尺寸导致字号发散时清空重建，避免无界增长。
    if (_pool.length >= 256) _pool.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: _MpAttitudePainter._tick, fontSize: fontSize),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _pool[key] = painter;
    return painter;
  }
}

class _MpAttitudePainter extends CustomPainter {
  final double pitch;
  final double roll;
  final double totalHeight;
  final double compassHeight;
  final double mainHeight;
  final double verticalSpeedMps;
  final double altitudeM;

  /// 地速 m/s，与 MP 一致：转弯率由 roll 与 groundSpeed 计算，低空速时不跳动
  final double groundSpeedMps;

  // MP: _skyColor1=Blue, _skyColor2=LightBlue; _groundColor1=0x9bb824, _groundColor2=0x414f07
  static const Color _skyTop = Color(0xFF1E90FF); // 深蓝（上部）
  static const Color _skyBottom = Color(0xFF87CEEB); // 浅蓝（下部，靠近地平线）
  static const Color _ground = Color(0xFF9BB824); // MP groundColor1
  static const Color _horizon = Color(0xFF00FF00); // Green
  static const Color _tick = Colors.white;

  _MpAttitudePainter({
    required this.pitch,
    required this.roll,
    required this.totalHeight,
    required this.compassHeight,
    required this.mainHeight,
    required this.verticalSpeedMps,
    required this.altitudeM,
    this.groundSpeedMps = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 保证 CustomPaint 绘制不超出画布，连接飞控横滚时不变形
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final centerX = size.width / 2;
    // MP: 姿态中心为整块垂直中心 (Height/2)，与附图2一致
    final centerY = totalHeight / 2;
    final halfW = size.width / 2;
    // MP: every5deg = Height/65 → 1 度 = totalHeight/65 像素
    final double pixelsPerDeg = totalHeight / 65.0;

    // 防护：NaN/Infinity 会导致外形异常，连接飞控时遥测可能有瞬时异常
    final double safePitch = pitch.isFinite ? pitch : 0.0;
    final double safeRoll = roll.isFinite ? roll : 0.0;

    final double pitchDeg = safePitch * 180 / math.pi;
    final double horizonOffsetY = pitchDeg * pixelsPerDeg;

    canvas.save();
    canvas.translate(centerX, centerY);
    canvas.rotate(-safeRoll);
    canvas.translate(-centerX, -centerY);

    final horizonY = centerY + horizonOffsetY;

    // 扩展天空和地面区域，使横滚旋转后仍能完全覆盖正方形框，避免四角露出背景
    final double pad = math.max(size.width, size.height) * 0.6;
    // 天空与地面在 horizonY 处精确衔接，与 MP 一致
    final skyRect = Rect.fromLTRB(-pad, -pad, size.width + pad, horizonY);
    if (skyRect.height > 0) {
      final skyPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_skyTop, _skyBottom],
        ).createShader(skyRect);
      canvas.drawRect(skyRect, skyPaint);
    }
    final groundRect =
        Rect.fromLTRB(-pad, horizonY, size.width + pad, size.height + pad);
    if (groundRect.height > 0) {
      canvas.drawRect(groundRect, Paint()..color = _ground);
    }

    if (horizonY >= -pad && horizonY <= size.height + pad) {
      canvas.drawLine(
        Offset(-pad, horizonY),
        Offset(size.width + pad, horizonY),
        Paint()
          ..color = _horizon
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }

    // MP: -90~90 step 5, limit pitch±29; lengthshort=Width/14, lengthlong=Width/10; 线从中心向两侧延伸
    final double lengthShort = size.width / 14.0;
    final double lengthLong = size.width / 10.0;
    final double fontSize = (totalHeight / 30).clamp(8.0, 14.0);
    final double fontOffset = (fontSize - 10).clamp(0.0, 4.0);
    for (int a = -90; a <= 90; a += 5) {
      if (a >= pitchDeg - 29 && a <= pitchDeg + 20) {
        final tickY = centerY + (pitchDeg - a) * pixelsPerDeg;
        if (tickY >= 0 && tickY <= size.height) {
          final tickLen = (a % 10 == 0) ? lengthLong : lengthShort;
          final penColor = a == 0 ? _horizon : _tick;
          canvas.drawLine(
            Offset(centerX - tickLen, tickY),
            Offset(centerX + tickLen, tickY),
            Paint()
              ..color = penColor
              ..strokeWidth = 2
              ..style = PaintingStyle.stroke,
          );
          if (a % 10 == 0) {
            final label = a.toString();
            _drawText(
                canvas,
                label,
                Offset(centerX - tickLen - 30, tickY - 5 - fontOffset),
                fontSize + 2);
            _drawText(
                canvas,
                label,
                Offset(centerX + tickLen + 2, tickY - 5 - fontOffset),
                fontSize + 2);
          }
        }
      }
    }

    canvas.restore();

    // 垂直速度/高度条：在旋转外绘制，不随横滚倾斜，避免姿态变化导致外形变化
    _drawLeftVerticalSpeedScale(canvas, size, centerX, centerY, halfW);
    _drawRightAltitudeScale(canvas, size, centerX, centerY, halfW);

    // MP: 横滚弧与刻度、红色飞机参考三角，均以姿态中心为基准
    final double lengthlong = totalHeight / 66.0;
    final double extra = (totalHeight / 15.0) * 4.9;
    final double lengthlongex = lengthlong + 2;
    final double rollArcR = lengthlong * 3 + extra;
    final Offset rollArcCenter = Offset(centerX, centerY);
    final double rollDeg = safeRoll * 180 / math.pi;

    // MP: DrawArc(arcrect, 180+30+-_roll, 120) — 横滚弧随 roll 旋转
    final double startAngleDeg = 180 + 30 - rollDeg;
    canvas.drawArc(
      Rect.fromCircle(center: rollArcCenter, radius: rollArcR),
      startAngleDeg * math.pi / 180,
      120 * math.pi / 180,
      false,
      Paint()
        ..color = _tick
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // MP: 横滚刻度 array [-60,-45,-30,-20,-10,0,10,20,30,45,60]，每个在角 (a-roll) 处，线从弧内向弧外
    const List<int> rollTicks = [
      -60,
      -45,
      -30,
      -20,
      -10,
      0,
      10,
      20,
      30,
      45,
      60
    ];
    final double tickRadius = lengthlong * 3 + extra; // 刻度线在弧上
    final double numRadius = lengthlong * 8 + extra; // 数字在弧外
    final double fontSizeR = (totalHeight / 28).clamp(9.0, 14.0);
    final double fontOffsetR = (fontSizeR - 10).clamp(0.0, 2.0);
    for (final a in rollTicks) {
      final angleDeg = a - rollDeg;
      final angleRad = (270 + angleDeg) * math.pi / 180; // 0°=上，顺时针
      final cosA = math.cos(angleRad);
      final sinA = math.sin(angleRad);
      final tickStart =
          rollArcCenter + Offset(tickRadius * cosA, tickRadius * sinA);
      final tickEnd = tickStart + Offset(lengthlong * cosA, lengthlong * sinA);
      canvas.drawLine(
          tickStart,
          tickEnd,
          Paint()
            ..color = _tick
            ..strokeWidth = 1);
      final numPos = rollArcCenter + Offset(numRadius * cosA, numRadius * sinA);
      _drawText(canvas, '${a.abs()}'.padLeft(2),
          Offset(numPos.dx - 6 - fontOffsetR, numPos.dy - 5), fontSizeR);
    }

    // MP: 红色飞机参考三角（roll ind needle）— 在中心指上，不旋转
    final double triTipY = centerY - (lengthlongex * 2 + extra);
    final double triBaseY = centerY - (lengthlongex + extra);
    final Path aircraftTriangle = Path()
      ..moveTo(centerX, triTipY)
      ..lineTo(centerX - lengthlongex, triBaseY)
      ..lineTo(centerX + lengthlongex, triBaseY)
      ..close();
    canvas.drawPath(
        aircraftTriangle,
        Paint()
          ..color = Colors.red
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.drawPath(
        aircraftTriangle,
        Paint()
          ..color = Colors.red
          ..style = PaintingStyle.fill);

    // MP: 中心红色飞机机翼和机头指示（plane wings + nose，不随横滚旋转）；内缩避免遮挡左右速度/高度框
    final double halfH = totalHeight / 2;
    final double ccLeft = centerX - halfW / 2;
    final double ccRight = centerX + halfW / 2;
    final double wingOut = halfW / 10; // 机翼向外延伸长度（再内缩，避免遮挡左右速度/高度框内文字）
    final Paint redWingPaint = Paint()
      ..color = Colors.red.withValues(alpha: 0.8)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    // 左翼延伸（内缩）
    canvas.drawLine(Offset(ccLeft - wingOut, centerY), Offset(ccLeft, centerY),
        redWingPaint);
    // 右翼延伸（内缩）
    canvas.drawLine(Offset(ccRight, centerY),
        Offset(ccRight + wingOut, centerY), redWingPaint);
    // 机头：V 形顶点对准地平线（centerY），两腿向下延伸
    final double noseVertexY = centerY;
    final double wingY = centerY + halfH / 10;
    final double wingLeftX = centerX - halfW / 2 + halfW / 3;
    final double wingRightX = centerX + halfW / 2 - halfW / 3;
    canvas.drawLine(
        Offset(centerX, noseVertexY), Offset(wingLeftX, wingY), redWingPaint);
    canvas.drawLine(
        Offset(centerX, noseVertexY), Offset(wingRightX, wingY), redWingPaint);

    // MP: 左上角转弯协调指示器（绿条 + 横条随转弯率移动）
    _drawTurnCoordinator(canvas, size);
  }

  void _drawTurnCoordinator(Canvas canvas, Size size) {
    // 与 MP HUD.cs 完全一致：left = Width/10，xtspace = Width/10/3，pad = 10
    final double leftX = size.width / 10;
    final double topY = compassHeight + 8;
    final double trackH = totalHeight / 10;
    final double xtspace = size.width / 10.0 / 3.0; // MP: xtspace = Width/10/3
    const double pad = 10.0; // MP: pad = 10
    const double turnRateRangeDeg = 12.0; // MP: range = 12

    final double cx = leftX; // 中心参考在 Width/10，与 MP 一致

    // 中心粗绿条（固定参考 T 的竖边）：与附图1 MP 一致，粗绿色竖条
    canvas.drawLine(
      Offset(cx, topY + 5),
      Offset(cx, topY + trackH),
      Paint()
        ..color = _horizon
        ..strokeWidth = 4
        ..style = PaintingStyle.stroke,
    );
    // 两侧白刻度：MP 为 4 条竖线 at center±xtspace, center±xtspace*2，范围 pad 内缩
    for (final m in [-2, -1, 1, 2]) {
      final tx = cx + m * xtspace;
      canvas.drawLine(
        Offset(tx, topY + pad),
        Offset(tx, topY + trackH - pad),
        Paint()
          ..color = _tick
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke,
      );
    }
    // MP 底部 3 条白色横线（转弯率刻度）
    final double bottomY = topY + trackH + 10;
    final double hLineLen = xtspace;
    for (final xOff in [-2, 0, 2]) {
      final x = cx + xOff * xtspace - xtspace / 2;
      canvas.drawLine(
        Offset(x, bottomY),
        Offset(x + hLineLen, bottomY),
        Paint()
          ..color = _tick
          ..strokeWidth = 4
          ..style = PaintingStyle.stroke,
      );
    }

    // 转弯率：与 MP 一致，由 roll 与 groundSpeed 计算
    final double turnRateDeg = (groundSpeedMps <= 1.0)
        ? 0.0
        : (roll * 180 / math.pi * 9.80665 / (groundSpeedMps + 0.01))
            .clamp(-turnRateRangeDeg, turnRateRangeDeg);
    // MP: trwidth = 4*xtspace，loc = myturnrate/range * trwidth
    final double trwidth = 4 * xtspace;
    final double loc = (turnRateDeg / turnRateRangeDeg) * trwidth;
    final double barY = bottomY + 3;
    // 绿色横条（T 的横边）+ 下方短竖
    canvas.drawLine(
      Offset(cx + loc - xtspace / 2, barY),
      Offset(cx + loc + xtspace / 2, barY),
      Paint()
        ..color = _horizon
        ..strokeWidth = 4
        ..style = PaintingStyle.stroke,
    );
    canvas.drawLine(
      Offset(cx + loc, barY),
      Offset(cx + loc, barY + 10),
      Paint()
        ..color = _horizon
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  void _drawText(Canvas canvas, String text, Offset topLeft, double fontSize) {
    _HudTextCache.of(text, fontSize).paint(canvas, topLeft);
  }

  /// 测量文字宽度（用于右对齐等）
  double _measureText(String text, double fontSize) =>
      _HudTextCache.of(text, fontSize).width;

  void _drawLeftVerticalSpeedScale(
      Canvas canvas, Size size, double centerX, double centerY, double halfW) {
    const double minV = -10.0, maxV = 10.0;
    // 四舍五入到 0.1 m/s，减少数值抖动；黑框位置与右侧高度框一致，固定在垂直中心不随读数上下移动
    final double vzRaw = verticalSpeedMps.clamp(minV, maxV);
    final double vz = (vzRaw * 10).round() / 10.0;
    final double scaleH = totalHeight / 4.0;
    final double boxY = centerY;

    // 与右侧高度条对称：左侧贴边条带 + 数值框在条带水平中心
    const double stripWidth = 66.0;
    const double boxWidth = 44.0;
    final double stripLeft = 4.0;
    final double stripCenterX = stripLeft + stripWidth / 2.0;
    final double boxLeft = stripCenterX - boxWidth / 2.0;

    const double fontScale = 10.0;
    for (final tick in [10, 5, 0, -5, -10]) {
      final ty = centerY - (tick / 10.0) * scaleH;
      if (ty >= compassHeight - 4 && ty <= compassHeight + mainHeight + 4) {
        final numStr = '$tick';
        _drawText(canvas, numStr, Offset(stripLeft + 2.0, ty - 5), fontScale);
      }
    }
    final boxRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(boxLeft, boxY - 10, boxWidth, 20),
      const Radius.circular(4),
    );
    canvas.drawRRect(boxRect, Paint()..color = Colors.black);
    canvas.drawRRect(
        boxRect,
        Paint()
          ..color = _tick
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    _drawText(canvas, '${vz.toStringAsFixed(1)}m/s',
        Offset(boxLeft + 2, boxY - 8), 9);
  }

  /// 右侧高度条：刻度数字在右；数值框始终在上下中间位置（不随高度值移动），与 MP 观感一致
  void _drawRightAltitudeScale(
      Canvas canvas, Size size, double centerX, double centerY, double halfW) {
    final double scaleH = totalHeight / 4.0;
    // 数值框固定在垂直中心，不随高度上下移动
    final double boxY = centerY;
    // 条带区域：右侧贴边，数值框在条带中间（与 MP 一致，高度值不压住刻度）
    const double stripWidth = 66.0;
    const double boxWidth = 44.0;
    final double stripRight = size.width - 4.0;
    final double stripLeft = stripRight - stripWidth;
    final double stripCenterX = stripLeft + stripWidth / 2.0;
    final double boxLeft = stripCenterX - boxWidth / 2.0;

    const double fontScale = 10.0;
    for (final tick in [10, 5, 1, 0, -5, -10]) {
      final ty = centerY - (tick / 10.0) * scaleH;
      if (ty >= compassHeight - 4 && ty <= compassHeight + mainHeight + 4) {
        final numStr = '$tick';
        final numW = _measureText(numStr, fontScale);
        _drawText(
            canvas, numStr, Offset(stripRight - 2.0 - numW, ty - 5), fontScale);
      }
    }
    final boxRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(boxLeft, boxY - 10, boxWidth, 20),
      const Radius.circular(4),
    );
    canvas.drawRRect(boxRect, Paint()..color = Colors.black);
    canvas.drawRRect(
        boxRect,
        Paint()
          ..color = _tick
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    _drawText(canvas, '${altitudeM.toStringAsFixed(0)} m',
        Offset(boxLeft + 2, boxY - 8), 9);
  }

  @override
  bool shouldRepaint(_MpAttitudePainter old) =>
      old.pitch != pitch ||
      old.roll != roll ||
      old.totalHeight != totalHeight ||
      old.verticalSpeedMps != verticalSpeedMps ||
      old.altitudeM != altitudeM ||
      old.groundSpeedMps != groundSpeedMps;

  /// 便于调试与回归测试读取当前实际绘制的姿态（弧度）。
  @override
  String toString() => 'MpAttitudePainter(pitch: ${pitch.toStringAsFixed(5)}, '
      'roll: ${roll.toStringAsFixed(5)})';
}
