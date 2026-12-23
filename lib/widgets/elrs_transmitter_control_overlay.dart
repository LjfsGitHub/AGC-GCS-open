import 'dart:async' show unawaited, Timer;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../elrs/elrs_rc_pipeline.dart';
import '../elrs/joystick_hand_mode.dart';
import '../elrs/model/elrs_channel_models.dart';
import '../providers/crsf_usb_provider.dart';
import '../services/physical_joystick_service.dart';
import '../services/storage_service.dart';
import '../utils/rc_crsf_channels.dart';
import '../l10n/app_localizations.dart';
import '../widgets/elrs/elrs_model_dialogs.dart';
import 'elrs/elrs_aux_channel_slider.dart';
import 'rc_primary_channels_around_sticks.dart';
import 'shared_stick_ui.dart';
import 'virtual_joystick_stick.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// ELRS 高频头专用覆盖层：功率/LQ/微调入口叠在 CH5–8 上方卡片内；CH1/CH4 横条、CH9/CH10 拖动条（与 CH5–8 同款圆角底）、CH2–3 围摇杆、CH5–8 单行横排于双摇杆之间、双摇杆（可拖动垫区）、CRSF 输出；背景透明叠在地图上。
///
/// 与 [VirtualJoystickOverlay] 相同，挂在 [MaterialApp.builder] 的 Stack 中，**无** Navigator/Overlay
/// 祖先；不得使用 [SegmentedButton]、[Slider]（依赖 OverlayPortal）、带 tooltip 的 [IconButton]。
class ElrsTransmitterControlOverlay extends StatefulWidget {
  const ElrsTransmitterControlOverlay({
    super.key,
    required this.overlayHeight,
    required this.joystickHeight,
    this.onPositionChanged,
    this.navigatorKey,
  });

  /// 与 [ElrsTransmitterControlOverlayManager] 里 [Positioned] 高度一致。
  final double overlayHeight;

  /// 与管理器计算虚拟摇杆圆盘高度一致（0.25×屏高 clamp），用于 CH 框内摇杆尺寸。
  final double joystickHeight;

  final void Function(double dx, double dy)? onPositionChanged;

  /// 用于 [showDialog] 等需要位于 Navigator 子树内的 context（如摇杆微调）。
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  State<ElrsTransmitterControlOverlay> createState() =>
      _ElrsTransmitterControlOverlayState();
}

class _ElrsTransmitterControlOverlayState
    extends State<ElrsTransmitterControlOverlay> {
  static const String _kGlobalOffsetDxKey = 'elrs_overlay_offset_dx';
  static const String _kGlobalOffsetDyKey = 'elrs_overlay_offset_dy';
  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  /// 与杆列里「CH4/CH1 横条 → 拖柄(18) → 摇杆」竖向小台阶等效：CH3/CH2 竖条与摇杆列水平间距。
  static const double _kElrsSideVertBarToStickGap = 2.0 + 10.0;

  /// 双摇杆与中间 CH5–8 轨道之间的额外拉开距离。
  static const double _kElrsJoystickToAuxRailGap = 10.0;

  final StorageService _storage = StorageService();
  bool _ready = false;
  double _leftX = 0, _leftY = 0, _rightX = 0, _rightY = 0;
  VirtualJoystickHandMode _hand = VirtualJoystickHandMode.american;
  Timer? _timer;

  /// 上次 [Timer.periodic] 的周期，与 [CrsfUsbProvider.elrsRcChannelPeriodMs] 同步以便扫参时降频。
  int? _timerPeriodMs;

  /// 左右摇杆垫整体水平微调（像素），持久化。
  double _padOffsetLeft = 0;
  double _padOffsetRight = 0;
  double _globalOffsetDx = 0;
  double _globalOffsetDy = 0;

  /// CH5 两态：false→低(172) / true→高(1811)。CH6–CH8 三态 0/1/2 → 172 / 992 / 1811。CH9/CH10 由侧栏拖动条连续输出。
  bool _ch5High = false;
  int _ch6Pos = 1;
  int _ch7Pos = 1;
  int _ch8Pos = 1;

  /// CH9/CH10：0…1 → 172…1811 μs 连续输出（附图式拖动条）。
  double _ch9Norm = 0.5;
  double _ch10Norm = 0.5;
  final Map<int, DateTime> _auxSliderMidHapticAt = {};

  static int _threePos(int p) {
    switch (p.clamp(0, 2)) {
      case 0:
        return 172;
      case 2:
        return 1811;
      default:
        return 992;
    }
  }

  static int _microsFromAuxNorm(double n) {
    return (172.0 + n.clamp(0.0, 1.0) * (1811.0 - 172.0))
        .round()
        .clamp(172, 1811);
  }

  List<int> _auxCh5to10Micros() => [
        _ch5High ? 1811 : 172,
        _threePos(_ch6Pos),
        _threePos(_ch7Pos),
        _threePos(_ch8Pos),
        _microsFromAuxNorm(_ch9Norm),
        _microsFromAuxNorm(_ch10Norm),
      ];

  void _setCh9Norm(double v) {
    final prev = _ch9Norm;
    final nn = v.clamp(0.0, 1.0);
    _maybeAuxSliderMidHaptic(prev, nn, 9);
    setState(() => _ch9Norm = nn);
  }

  void _setCh10Norm(double v) {
    final prev = _ch10Norm;
    final nn = v.clamp(0.0, 1.0);
    _maybeAuxSliderMidHaptic(prev, nn, 10);
    setState(() => _ch10Norm = nn);
  }

  void _maybeAuxSliderMidHaptic(double prev, double next, int key) {
    if ((prev - 0.5) * (next - 0.5) >= 0) return;
    final now = DateTime.now();
    final last = _auxSliderMidHapticAt[key];
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 260)) {
      return;
    }
    _auxSliderMidHapticAt[key] = now;
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_storage.isInitialized) await _storage.init();
    if (!mounted) return;
    final idx = _storage.getInt('virtual_joystick_hand_mode', 0);
    _padOffsetLeft =
        double.tryParse(_storage.getString('elrs_overlay_pad_left') ?? '0') ??
            0;
    _padOffsetRight =
        double.tryParse(_storage.getString('elrs_overlay_pad_right') ?? '0') ??
            0;
    _globalOffsetDx = _storage.getDouble(_kGlobalOffsetDxKey, 0.0);
    _globalOffsetDy = _storage.getDouble(_kGlobalOffsetDyKey, 0.0);
    setState(() {
      _ready = true;
      if (idx >= 0 && idx < VirtualJoystickHandMode.values.length) {
        _hand = VirtualJoystickHandMode.values[idx];
      }
    });
  }

  Future<void> _savePadOffsets() async {
    await _storage.setString(
        'elrs_overlay_pad_left', _padOffsetLeft.toStringAsFixed(1));
    await _storage.setString(
        'elrs_overlay_pad_right', _padOffsetRight.toStringAsFixed(1));
  }

  void _onGlobalDragStart() {
    _globalOffsetDx = _storage.getDouble(_kGlobalOffsetDxKey, 0.0);
    _globalOffsetDy = _storage.getDouble(_kGlobalOffsetDyKey, 0.0);
  }

  void _onGlobalDragUpdate(DragUpdateDetails details, Size screenSize) {
    final nextDx = (_globalOffsetDx + details.delta.dx)
        .clamp(-screenSize.width * 0.5, screenSize.width * 0.5);
    final nextDy =
        (_globalOffsetDy - details.delta.dy).clamp(-screenSize.height * 0.35, screenSize.height * 0.5);
    _globalOffsetDx = nextDx;
    _globalOffsetDy = nextDy;
    widget.onPositionChanged?.call(_globalOffsetDx, _globalOffsetDy);
  }

  Future<void> _onGlobalDragEnd() async {
    await _storage.setDouble(_kGlobalOffsetDxKey, _globalOffsetDx);
    await _storage.setDouble(_kGlobalOffsetDyKey, _globalOffsetDy);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _ensureTimer(CrsfUsbProvider crsf) {
    if (!crsf.isOpen) {
      _timer?.cancel();
      _timer = null;
      _timerPeriodMs = null;
      return;
    }
    final period = crsf.elrsRcChannelPeriodMs.clamp(16, 200);
    if (_timer == null || _timerPeriodMs != period) {
      _timer?.cancel();
      _timer = null;
      _timerPeriodMs = period;
      _timer =
          Timer.periodic(Duration(milliseconds: period), (_) => _send(crsf));
    }
  }

  ElrsRcConfigBundle _bundle() {
    return ElrsRcConfigBundle.fromStorageStrings(
      inputJson: _storage.getString(ElrsRcStorageKeys.input),
      mixJson: _storage.getString(ElrsRcStorageKeys.mix),
      outputJson: _storage.getString(ElrsRcStorageKeys.output),
      trimJson: _storage.getString(ElrsRcStorageKeys.trim),
    );
  }

  void _send(CrsfUsbProvider crsf) {
    if (PhysicalJoystickService.isActive) return;
    if (!crsf.isOpen) return;
    final cl = clampUnitDisk(_leftX, _leftY);
    final cr = clampUnitDisk(_rightX, _rightY);
    final ch = elrsBuildChannels(
      leftX: cl.$1,
      leftY: cl.$2,
      rightX: cr.$1,
      rightY: cr.$2,
      americanHand: _hand == VirtualJoystickHandMode.american,
      auxCh5to9: _auxCh5to10Micros(),
      config: _bundle(),
    );
    unawaited(crsf.sendChannels(ch));
  }

  List<int> _previewChannels() {
    final cl = clampUnitDisk(_leftX, _leftY);
    final cr = clampUnitDisk(_rightX, _rightY);
    return elrsBuildChannels(
      leftX: cl.$1,
      leftY: cl.$2,
      rightX: cr.$1,
      rightY: cr.$2,
      americanHand: _hand == VirtualJoystickHandMode.american,
      auxCh5to9: _auxCh5to10Micros(),
      config: _bundle(),
    );
  }

  List<bool> _outputReverseFlags() {
    final base = ElrsChannelOutputConfigV1.fromJsonString(
        _storage.getString(ElrsRcStorageKeys.output));
    return List.generate(4, (i) => base.rows[i]?.reverse ?? false);
  }

  Future<void> _toggleOutputReverse(int axis) async {
    final base = ElrsChannelOutputConfigV1.fromJsonString(
        _storage.getString(ElrsRcStorageKeys.output));
    final row = base.rows[axis] ?? const ElrsChannelOutputRow();
    final nextRows = Map<int, ElrsChannelOutputRow>.from(base.rows);
    nextRows[axis] = ElrsChannelOutputRow(
      minUs: row.minUs,
      maxUs: row.maxUs,
      reverse: !row.reverse,
    );
    final next = ElrsChannelOutputConfigV1(rows: nextRows);
    await _storage.setString(ElrsRcStorageKeys.output, next.toJsonString());
    if (mounted) setState(() {});
  }

  void _onOutputReverseTap(int axis) {
    unawaited(_toggleOutputReverse(axis));
  }

  static void _hapticSelect() {
    try {
      HapticFeedback.lightImpact();
    } catch (_) {}
  }

  static void _hapticValueChanged() {
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox.shrink();

    final h = widget.overlayHeight;
    if (!h.isFinite || h <= 0) {
      return const SizedBox.shrink();
    }

    // 必须同时给出有限宽高：仅 height 时宽向 max 为 Infinity，子树若未撑满会导致 RenderConstrainedBox size MISSING / hitTest 崩溃。
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final w = maxW.isFinite && maxW > 0
            ? maxW
            : (MediaQuery.sizeOf(context).width.isFinite
                ? MediaQuery.sizeOf(context).width
                : 360.0);
        return SizedBox(
          width: w,
          height: h,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Consumer<CrsfUsbProvider>(
              builder: (context, crsf, _) {
                _ensureTimer(crsf);
                final link = crsf.lastLinkStatistics;
                final t = Theme.of(context).colorScheme;
                final l10n = AppLocalizations.of(context)!;
                final jh = widget.joystickHeight;
                final screenSize = MediaQuery.sizeOf(context);
                final bottomPad = MediaQuery.paddingOf(context).bottom;
                final isPortrait = screenSize.height > screenSize.width;

                // 顶部长条已取消：链路信息叠在 CH5–8 上方，整块区域用于摇杆
                final maxStickHeight =
                    isPortrait ? math.min(jh, screenSize.height * 0.18) : jh;
                final stickH = math
                    .max(48.0, h - (isPortrait ? 198 : 158))
                    .clamp(48.0, maxStickHeight);
                final chPreview = _previewChannels();
                final revFlags = _outputReverseFlags();

                return SharedStickChannelsPanel(
                  chMicros: chPreview,
                  stickHeight: stickH,
                  contentPadding: EdgeInsets.fromLTRB(
                    18,
                    isPortrait ? 4 : 0,
                    18,
                    (isPortrait ? 2 : 6) + bottomPad,
                  ),
                  sideGap: _kElrsJoystickToAuxRailGap,
                  sideSpacingToSticks: _kElrsSideVertBarToStickGap,
                  sideVertBarTranslateXLeft: _padOffsetLeft,
                  sideVertBarTranslateXRight: _padOffsetRight,
                  reverseFlags: revFlags,
                  onReverseTap: (axis) {
                    _hapticSelect();
                    _onOutputReverseTap(axis);
                  },
                  leftColumn: Transform.translate(
                    offset: Offset(_padOffsetLeft, 0),
                    child: SizedBox(
                      width: stickH,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: stickH,
                            child: _elrsAuxRailCard(
                              t,
                              ElrsAuxChannelSlider(
                                title: _t(zh: '通道9（辅助3）', en: 'CH9 (AUX 3)'),
                                valueMicros: _microsFromAuxNorm(_ch9Norm),
                                width: math.max(40.0, stickH - 10),
                                value: _ch9Norm,
                                onChanged: _setCh9Norm,
                                onInteractionStart: () {
                                  try {
                                    HapticFeedback.lightImpact();
                                  } catch (_) {}
                                },
                              ),
                              padding: const EdgeInsets.fromLTRB(5, 6, 5, 6),
                            ),
                          ),
                          const SizedBox(height: 2),
                          RcPrimaryCompactHorizontalBar(
                            barWidth: stickH,
                            chLabel: 'CH4',
                            axisLabel: l10n.yaw,
                            value: chPreview[3],
                            barThickness: 8,
                            darkTranslucentMapOverlay: true,
                            reverse: revFlags.length > 3 ? revFlags[3] : null,
                            onReverseTap: () {
                              _hapticSelect();
                              _onOutputReverseTap(3);
                            },
                          ),
                          const SizedBox(height: 2),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: (d) {
                              setState(() {
                                _padOffsetLeft =
                                    (_padOffsetLeft + d.delta.dx).clamp(-140.0, 140.0);
                              });
                            },
                            onPanEnd: (_) => unawaited(_savePadOffsets()),
                            child: Icon(Icons.drag_indicator,
                                size: 10,
                                color: Colors.white.withValues(alpha: 0.45)),
                          ),
                          SizedBox(
                            width: stickH,
                            height: stickH,
                            child: VirtualJoystickStick(
                              yAxisPositiveRangeOnly:
                                  _hand == VirtualJoystickHandMode.american,
                              yAxisReCenter: _storage.getBool(
                                  'virtual_joystick_throttle_center', true),
                              onValuesChanged: (x, y) {
                                if (_hand == VirtualJoystickHandMode.american) {
                                  _leftX = x;
                                  _leftY = y;
                                } else {
                                  _rightX = x;
                                  _rightY = y;
                                }
                              },
                              onActiveChanged: (_) {},
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  centerColumn: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _linkRowEmbedded(context, crsf, link, t),
                          const SizedBox(height: 2),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanStart: (_) => _onGlobalDragStart(),
                            onPanUpdate: (d) =>
                                _onGlobalDragUpdate(d, screenSize),
                            onPanEnd: (_) => unawaited(_onGlobalDragEnd()),
                            child: Icon(Icons.drag_indicator,
                                size: 18,
                                color: Colors.white.withValues(alpha: 0.45)),
                          ),
                        const SizedBox(height: 6),
                        Center(child: _ch5to8BetweenSticksOneRow(t, stickH + 24)),
                      ],
                    ),
                  ),
                  rightColumn: Transform.translate(
                    offset: Offset(_padOffsetRight, 0),
                    child: SizedBox(
                      width: stickH,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          SizedBox(
                            width: stickH,
                            child: _elrsAuxRailCard(
                              t,
                              ElrsAuxChannelSlider(
                                title: _t(zh: '通道10（辅助4）', en: 'CH10 (AUX 4)'),
                                valueMicros: _microsFromAuxNorm(_ch10Norm),
                                width: math.max(40.0, stickH - 10),
                                value: _ch10Norm,
                                onChanged: _setCh10Norm,
                                onInteractionStart: () {
                                  try {
                                    HapticFeedback.lightImpact();
                                  } catch (_) {}
                                },
                              ),
                              padding: const EdgeInsets.fromLTRB(5, 6, 5, 6),
                            ),
                          ),
                          const SizedBox(height: 2),
                          RcPrimaryCompactHorizontalBar(
                            barWidth: stickH,
                            chLabel: 'CH1',
                            axisLabel: l10n.roll,
                            value: chPreview[0],
                            barThickness: 8,
                            darkTranslucentMapOverlay: true,
                            reverse: revFlags.isNotEmpty ? revFlags[0] : null,
                            onReverseTap: () {
                              _hapticSelect();
                              _onOutputReverseTap(0);
                            },
                          ),
                          const SizedBox(height: 2),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: (d) {
                              setState(() {
                                _padOffsetRight = (_padOffsetRight + d.delta.dx)
                                    .clamp(-140.0, 140.0);
                              });
                            },
                            onPanEnd: (_) => unawaited(_savePadOffsets()),
                            child: Icon(Icons.drag_indicator,
                                size: 10,
                                color: Colors.white.withValues(alpha: 0.45)),
                          ),
                          SizedBox(
                            width: stickH,
                            height: stickH,
                            child: VirtualJoystickStick(
                              yAxisPositiveRangeOnly:
                                  _hand == VirtualJoystickHandMode.japanese,
                              yAxisReCenter: true,
                              onValuesChanged: (x, y) {
                                if (_hand == VirtualJoystickHandMode.american) {
                                  _rightX = x;
                                  _rightY = y;
                                } else {
                                  _leftX = x;
                                  _leftY = y;
                                }
                              },
                              onActiveChanged: (_) {},
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// 链路功率 / LQ / 微调入口，叠在 CH5–8 上方（无整行灰底条）。
  Widget _linkRowEmbedded(BuildContext context, CrsfUsbProvider crsf,
      Map<String, dynamic>? link, ColorScheme t) {
    final p = link?['upRfPower'];
    final lqU = link?['upLq'];
    final lqD = link?['downLq'];
    final l10n = AppLocalizations.of(context)!;
    return _elrsAuxRailCard(
      t,
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 4,
        children: [
          Semantics(
            button: true,
            label: l10n.elrsStickTrimTitle,
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              icon: Icon(Icons.tune,
                  size: 17, color: Colors.white.withValues(alpha: 0.88)),
              onPressed: () {
                _hapticSelect();
                final navCtx = widget.navigatorKey?.currentContext;
                final ctx =
                    (navCtx != null && navCtx.mounted) ? navCtx : context;
                if (!ctx.mounted) return;
                showElrsStickTrimDialog(ctx, _storage);
              },
            ),
          ),
          Text(
            '${_t(zh: '上行功率', en: 'TX')} ${p ?? _t(zh: '无数据', en: 'N/A')}',
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: AgcType.micro,
                fontWeight: FontWeight.w600),
          ),
          Text('${_t(zh: '链路质量↑', en: 'LQ↑')} ${lqU ?? '—'}%',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82), fontSize: AgcType.micro)),
          Text('${_t(zh: '链路质量↓', en: 'LQ↓')} ${lqD ?? '—'}%',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82), fontSize: AgcType.micro)),
          if (crsf.isAuthorized)
            Icon(Icons.verified, size: 14, color: t.primary),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
    );
  }

  Widget _elrsAuxRailCard(ColorScheme _, Widget child,
      {EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(6, 6, 6, 6)}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }

  Widget _elrsAuxChTitleValue(ColorScheme t, int ch1Based,
      {bool dense = false}) {
    final ch = _previewChannels();
    final idx = ch1Based - 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _t(zh: '通道$ch1Based', en: 'CH$ch1Based'),
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.92),
            fontSize: dense ? 8.5 : 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          '${idx >= 0 && idx < ch.length ? ch[idx] : '—'}',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontSize: dense ? 7.5 : 9,
          ),
        ),
      ],
    );
  }

  Widget _elrsAuxTriColumn(ColorScheme t, int current, ValueChanged<int> onPick,
      {bool dense = false}) {
    final fs = dense ? 8.5 : 10.0;
    final pv = dense ? 3.5 : 5.0;
    final gap = dense ? 2.0 : 3.0;
    Widget row(String label, int pos) {
      final on = current == pos;
      return Material(
        color: on ? t.primary : Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        child: InkWell(
          onTap: () {
            final changed = current != pos;
            _hapticSelect();
            if (changed) _hapticValueChanged();
            onPick(pos);
          },
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: pv),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: fs,
                  fontWeight: FontWeight.w600,
                  color:
                      on ? t.onPrimary : Colors.white.withValues(alpha: 0.88),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(AppText.ui('低'), 0),
        SizedBox(height: gap),
        row(AppText.ui('中'), 1),
        SizedBox(height: gap),
        row(AppText.ui('高'), 2),
      ],
    );
  }

  Widget _elrsAuxBoolColumn(
      ColorScheme t, bool current, ValueChanged<bool> onPick,
      {bool dense = false}) {
    final fs = dense ? 8.5 : 10.0;
    final pv = dense ? 4.0 : 6.0;
    Widget row(String label, bool v) {
      final on = current == v;
      return Material(
        color: on ? t.primary : Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        child: InkWell(
          onTap: () {
            final changed = current != v;
            _hapticSelect();
            if (changed) _hapticValueChanged();
            onPick(v);
          },
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: pv),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: fs,
                  fontWeight: FontWeight.w600,
                  color:
                      on ? t.onPrimary : Colors.white.withValues(alpha: 0.88),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(AppText.ui('低'), false),
        SizedBox(height: dense ? 3 : 4),
        row(AppText.ui('高'), true),
      ],
    );
  }

  Widget _elrsAuxNarrowCol(
    ColorScheme t,
    int ch,
    Widget body, {
    double width = 58,
    EdgeInsetsGeometry railPadding = const EdgeInsets.fromLTRB(6, 6, 6, 6),
    bool denseTitle = false,
    double titleBodyGap = 6,
  }) {
    return SizedBox(
      width: width,
      child: _elrsAuxRailCard(
        t,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _elrsAuxChTitleValue(t, ch, dense: denseTitle),
            SizedBox(height: titleBodyGap),
            body,
          ],
        ),
        padding: railPadding,
      ),
    );
  }

  /// CH5–8：双摇杆之间单行横向排列；CH9/CH10 为杆列上方拖动条。
  Widget _ch5to8BetweenSticksOneRow(ColorScheme t, double maxCenterHeight) {
    const colW = 40.0;
    const hGap = 3.0;
    const pad = EdgeInsets.fromLTRB(2, 4, 2, 4);
    Widget cell(int ch, Widget body) {
      return _elrsAuxNarrowCol(
        t,
        ch,
        body,
        width: colW,
        railPadding: pad,
        denseTitle: true,
        titleBodyGap: 3,
      );
    }

    final block = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        cell(
            5,
            _elrsAuxBoolColumn(t, _ch5High, (v) => setState(() => _ch5High = v),
                dense: true)),
        const SizedBox(width: hGap),
        cell(
            6,
            _elrsAuxTriColumn(t, _ch6Pos, (v) => setState(() => _ch6Pos = v),
                dense: true)),
        const SizedBox(width: hGap),
        cell(
            7,
            _elrsAuxTriColumn(t, _ch7Pos, (v) => setState(() => _ch7Pos = v),
                dense: true)),
        const SizedBox(width: hGap),
        cell(
            8,
            _elrsAuxTriColumn(t, _ch8Pos, (v) => setState(() => _ch8Pos = v),
                dense: true)),
      ],
    );

    const midW = colW * 4 + hGap * 3 + 10;
    return SizedBox(
      width: midW,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxCenterHeight),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 2),
          child: block,
        ),
      ),
    );
  }
}
