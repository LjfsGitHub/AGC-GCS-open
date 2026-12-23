import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/telemetry_data.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/alert_service.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/app_text.dart';
import '../alert_history_panel_widget.dart';
import '../mp_style_attitude_display.dart';
import 'fc_settings_ui.dart';

/// 分栏阈值：按卡片自身 LayoutBuilder.maxWidth 判定（不是 MediaQuery 全屏宽）。
/// 飞控设置页外层有左侧导航 / 手机独立布局，桌面宽窗口也可能只分到 560px。
/// 目视确认窗口约 1016px（卡片内容宽约 840px）时就该左右分屏，故从 900 下调；
/// 分栏时 HUD 固定 300，剩余宽度留给报警面板，≥800 时仍有 480px 以上可用。
const double kOverviewLiveSplitWidth = 800;

/// 横屏手机专用分栏阈值：短屏（高度 <560）时放宽到 520 就左右分栏。
/// 手机横屏纵向只有 400~500dp，HUD 与报警上下叠放会把报警挤出首屏，
/// 用户第一眼只能看到仪表；改为并排后右边直接露出报警列表。
const double kOverviewLiveSplitWidthCompact = 520;

/// 仪表采样周期。
///
/// 2026-12-01：原来手机 5Hz / 桌面 10Hz，本意是省重建，但这块 HUD 里画的是
/// **姿态**——ATTITUDE 在 BLE 下就有 20Hz。采样比数据源慢一倍以上时，插值拿不到
/// 中间值，只能看见隔帧的台阶，再怎么补帧都补不回来。故改为略快于 20Hz
/// （33ms / 40ms）：静止时 digest 相等不 setState，只有一次字段比较的开销；
/// 飞行时才按 25~30Hz 重建这个很小的子树。
const Duration kOverviewLiveSamplePhone = Duration(milliseconds: 40);
const Duration kOverviewLiveSampleDesktop = Duration(milliseconds: 33);

/// 短屏（横屏手机）判定阈值。
const double kOverviewLiveShortScreenHeight = 560;

/// 供布局回归测试定位：分栏 Row / 上下堆叠 Column / HUD 方框 / 报警区方框。
const Key kOverviewLiveSplitRowKey = Key('overview_live_split_row');
const Key kOverviewLiveStackColumnKey = Key('overview_live_stack_column');
const Key kOverviewHudBoxKey = Key('overview_live_hud_box');
const Key kOverviewAlertBoxKey = Key('overview_live_alert_box');

/// 一次采样得到的飞行帧。
///
/// 概览页是低频页（外层只在参数清单 / 加载态变化时重建），所以高频遥测
/// 不能进外层重建链：由 [OverviewFlightInstrument] 以固定间隔调用
/// frameBuilder 直接读取 Provider，量化后相等就完全不 setState。
class OverviewFlightFrame {
  const OverviewFlightFrame({
    required this.telemetry,
    required this.connected,
    required this.armed,
    required this.isMsp,
    required this.homeDistanceM,
  });

  final TelemetryData telemetry;
  final bool connected;
  final bool armed;
  final bool isMsp;

  /// 由 HOME_POSITION 与当前 GPS 用 Haversine 自算，概览页可得。
  final double homeDistanceM;

  /// 生产侧唯一入口：把 TelemetryProvider 压成一张低频帧。
  static OverviewFlightFrame fromProvider(TelemetryProvider provider) {
    final t = provider.telemetryData;
    return OverviewFlightFrame(
      telemetry: t,
      connected: provider.isConnected,
      armed: provider.isArmedForDisplay,
      isMsp: provider.isMspProtocol,
      homeDistanceM: distanceToHomeMeters(t),
    );
  }

  /// 与地面站同口径：HOME 或当前坐标任一为 0 视为未建立，返回 0。
  /// 与「总时间 / 总航程」不同，这个值是可以直接算出来的真实数据。
  static double distanceToHomeMeters(TelemetryData t) => _haversineMeters(
        t.latitude,
        t.longitude,
        t.homeLatitude,
        t.homeLongitude,
      );

  static double _haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    if (lat1 == 0 || lon1 == 0 || lat2 == 0 || lon2 == 0) return 0;
    const earthRadiusM = 6371000.0;
    const degToRad = math.pi / 180.0;
    final p1 = lat1 * degToRad;
    final p2 = lat2 * degToRad;
    final dLat = (lat2 - lat1) * degToRad;
    final dLon = (lon2 - lon1) * degToRad;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(p1) *
            math.cos(p2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    if (a <= 0) return 0;
    return 2 *
        earthRadiusM *
        math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}

/// 飞控概览页的「实时飞行与告警」大卡。
///
/// 位置：系统状态卡之后、设备与配置详情卡之前，形成
/// 健康 → 实时 → 历史 → 配置 的信息梯度。HUD 与报警各自独立订阅，
/// 整页不订阅 50Hz 遥测。
class OverviewLiveFlightCard extends StatelessWidget {
  const OverviewLiveFlightCard({
    super.key,
    required this.frameBuilder,
    required this.alertService,
  });

  /// 由页面把 Provider 包成闭包传入；测试可注入轻量帧，无需构造
  /// TelemetryProvider（其构造函数会启动地面站引导链路）。
  final OverviewFlightFrame Function() frameBuilder;

  /// 全局单例，概览页与地面站天然共享同一份历史。
  final AlertService alertService;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final contentWidth = constraints.maxWidth;
      final shortScreen =
          MediaQuery.sizeOf(context).height < kOverviewLiveShortScreenHeight;
      final wideSplit = contentWidth >= kOverviewLiveSplitWidth;
      // 横屏手机：宽度不够桌面阈值，但纵向太矮，堆叠会把报警顶出首屏。
      final compactSplit = !wideSplit &&
          shortScreen &&
          contentWidth >= kOverviewLiveSplitWidthCompact;
      final split = wideSplit || compactSplit;

      double hudSize;
      double alertHeight;
      if (wideSplit) {
        hudSize = shortScreen ? 260 : 300;
        alertHeight = shortScreen ? 180 : 300;
      } else if (compactSplit) {
        // HUD 占四成宽并夹在 170~240，剩余宽度留给报警列表
        hudSize = (contentWidth * 0.40).clamp(170.0, 240.0).toDouble();
        alertHeight = 180;
      } else {
        final maxHud = contentWidth < 480
            ? 260.0
            : (contentWidth < 720 ? 280.0 : 300.0);
        // 减去卡片左右 padding(32) 再留 8px 余量，避免窄栏溢出。
        hudSize = math.max(120.0, math.min(contentWidth - 40, maxHud));
        alertHeight = contentWidth < 480
            ? 220.0
            : (contentWidth < 720 ? 260.0 : 280.0);
        if (shortScreen) {
          hudSize = math.max(120.0, hudSize - 40);
          alertHeight = 180;
        }
      }

      final sampleInterval = contentWidth < 600
          ? kOverviewLiveSamplePhone
          : kOverviewLiveSampleDesktop;

      final hud = OverviewFlightInstrument(
        frameBuilder: frameBuilder,
        sampleInterval: sampleInterval,
        size: hudSize,
      );
      final alerts = OverviewAlertHistory(
        alertService: alertService,
        height: alertHeight,
      );

      return FcSettingsSectionCard(
        title: AppText.tr('实时飞行与告警', 'Live Flight & Alerts'),
        icon: Icons.flight_outlined,
        children: [
          if (split)
            SizedBox(
              height: math.max(hudSize, alertHeight),
              child: Row(
                key: kOverviewLiveSplitRowKey,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  hud,
                  const SizedBox(width: AgcSpacing.md),
                  Expanded(child: alerts),
                ],
              ),
            )
          else
            Column(
              key: kOverviewLiveStackColumnKey,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                hud,
                const SizedBox(height: AgcSpacing.md),
                alerts,
              ],
            ),
        ],
      );
    });
  }
}

/// 独立采样的 MP 风格仪表。静止时零重建，退后台暂停采样。
class OverviewFlightInstrument extends StatefulWidget {
  const OverviewFlightInstrument({
    super.key,
    required this.frameBuilder,
    required this.sampleInterval,
    required this.size,
  });

  final OverviewFlightFrame Function() frameBuilder;
  final Duration sampleInterval;
  final double size;

  @override
  State<OverviewFlightInstrument> createState() =>
      _OverviewFlightInstrumentState();
}

class _OverviewFlightInstrumentState extends State<OverviewFlightInstrument>
    with WidgetsBindingObserver {
  Timer? _sampler;
  Duration? _samplerInterval;
  bool _foreground = true;
  late OverviewFlightFrame _frame;
  late Object _digest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _frame = widget.frameBuilder();
    _digest = _digestOf(_frame);
    _syncSampler();
  }

  @override
  void didUpdateWidget(covariant OverviewFlightInstrument oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 外层低频重建会生成新闭包，直接换引用，不额外 setState。
    _frame = widget.frameBuilder();
    _digest = _digestOf(_frame);
    _syncSampler();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasForeground = _foreground;
    _foreground = state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (_foreground != wasForeground) {
      _syncSampler();
      // 回前台立刻补一帧，避免等一个周期才恢复仪表。
      if (_foreground) _tick();
    }
  }

  void _syncSampler() {
    if (!_foreground) {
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
    if (!mounted) return;
    final next = widget.frameBuilder();
    final nextDigest = _digestOf(next);
    if (nextDigest == _digest) return;
    setState(() {
      _frame = next;
      _digest = nextDigest;
    });
  }

  /// 量化后组成 record（值相等）。角度 0.2°、速度/电压 0.1、距离 1m，
  /// 其余离散字段原样纳入；静止时整张仪表不重建、不重绘。
  ///
  /// 注意：`roll/pitch/yaw` 是**弧度**，必须先转成度再按 0.2 量化。
  /// 2026-12-01 之前直接写 `_q(t.roll, 0.5)`，0.5 被当成 0.5 rad ≈ **28.6°**，
  /// 姿态仪每转 28.6° 才收到一个新目标——叠加帧间插值后表现为「缓缓挪一下再卡住」，
  /// 比不插值更难受。这是概况页 HUD 明显比 3D / 姿态球顿的根本原因。
  static Object _digestOf(OverviewFlightFrame f) {
    final t = f.telemetry;
    return (
      _q(_deg(t.roll), 0.2),
      _q(_deg(t.pitch), 0.2),
      _q(_deg(t.yaw), 0.5),
      _q(t.heading.toDouble(), 1),
      _q(t.vz, 0.1),
      _q(t.relativeAltitudeM, 0.5),
      _q(t.altitudeM, 0.5),
      _q(t.displayAirSpeedMs, 0.1),
      _q(t.displayGroundSpeedMs, 0.1),
      _q(t.voltage, 0.1),
      _q(t.current, 0.1),
      t.batteryRemaining,
      t.gpsFixType,
      t.satellitesVisible,
      t.linkQualityGcs,
      t.lq,
      t.rssi,
      t.flightMode,
      t.prearmOk,
      f.armed,
      f.connected,
      f.isMsp,
      f.homeDistanceM.round(),
    );
  }

  static double _q(double v, double step) {
    if (v.isNaN || v.isInfinite) return 0;
    return (v / step).roundToDouble() * step;
  }

  /// 弧度 → 度。摘要里的角度量化一律按度，避免把 0.5 当成 0.5 rad。
  static double _deg(double rad) =>
      (rad.isNaN || rad.isInfinite) ? 0.0 : rad * 180.0 / math.pi;

  /// 连接后但一条遥测都还没到达时显示占位，不挂载 CustomPaint。
  /// 用「任一真实字段非零」宽泛判定，避免把静止时的 0° 姿态误判为无数据。
  static bool _hasTelemetry(TelemetryData t) =>
      t.voltage > 0 ||
      t.heading != 0 ||
      t.satellitesVisible > 0 ||
      t.gpsFixType > 0 ||
      t.altitudeM != 0 ||
      t.relativeAltitudeM != 0 ||
      (t.flightMode.isNotEmpty && t.flightMode.toUpperCase() != 'UNKNOWN');

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sampler?.cancel();
    _sampler = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    final live = frame.connected && !frame.isMsp && _hasTelemetry(frame.telemetry);

    return Semantics(
      label: live
          ? AppText.tr(
              '飞行姿态仪表：横滚 ${(frame.telemetry.roll * 180 / math.pi).toStringAsFixed(1)} 度，俯仰 ${(frame.telemetry.pitch * 180 / math.pi).toStringAsFixed(1)} 度',
              'Flight attitude: roll ${(frame.telemetry.roll * 180 / math.pi).toStringAsFixed(1)} deg, pitch ${(frame.telemetry.pitch * 180 / math.pi).toStringAsFixed(1)} deg')
          : AppText.tr('飞行仪表暂无数据', 'Flight instrument unavailable'),
      child: SizedBox(
        key: kOverviewHudBoxKey,
        width: widget.size,
        height: widget.size,
        child: live ? _buildHud(frame) : _buildPlaceholder(frame),
      ),
    );
  }

  Widget _buildHud(OverviewFlightFrame frame) {
    return RepaintBoundary(
      child: ClipRect(
        clipBehavior: Clip.hardEdge,
        child: FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.center,
          child: SizedBox(
            width: MpStyleAttitudeDisplayWidget.designWidth,
            height: MpStyleAttitudeDisplayWidget.designHeight,
            child: MpStyleAttitudeDisplayWidget(
              telemetry: frame.telemetry,
              isArmed: frame.armed,
              homeDistanceM: frame.homeDistanceM,
              // 总时间 / 总航程是地面站页私有累积值，概览页没有 → 显示 --。
              showFlightStats: false,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder(OverviewFlightFrame frame) {
    final message = !frame.connected
        ? AppText.tr('连接设备后显示飞行仪表', 'Connect a device to see flight data')
        : (frame.isMsp
            ? AppText.tr('INAV/MSP 链路暂无实时姿态流',
                'No live attitude stream on INAV/MSP')
            : AppText.tr('等待遥测数据', 'Waiting for telemetry'));
    final icon = !frame.connected
        ? Icons.link_off_rounded
        : (frame.isMsp ? Icons.memory_outlined : Icons.hourglass_top_rounded);
    return Container(
      decoration: BoxDecoration(
        color: AgcSurface.panel(context),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: AgcSurface.line(context)),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AgcSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 26, color: AgcSurface.textTertiary(context)),
              const SizedBox(height: AgcSpacing.sm),
              Text(
                message,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AgcSurface.textSecondary(context),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 只读历史报警：独立订阅 AlertService，洪峰只重建这一小块。
class OverviewAlertHistory extends StatelessWidget {
  const OverviewAlertHistory({
    super.key,
    required this.alertService,
    required this.height,
  });

  final AlertService alertService;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: kOverviewAlertBoxKey,
      width: double.infinity,
      height: height,
      child: ListenableBuilder(
        listenable: alertService,
        builder: (context, _) => AlertHistoryPanelWidget(
          alerts: alertService.alertHistory,
          variant: AlertHistoryPanelVariant.surface,
          // clearHistory() 清的是全局单例，会连带清掉地面站历史 → 概览页只读。
          showClearButton: false,
          maxWidth: double.infinity,
          maxHeight: height,
        ),
      ),
    );
  }
}
