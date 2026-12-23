import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/receiver_provider.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 虚拟摇杆页（对齐官方 `tabs/receiver_msp.html` + `receiver_msp.js`）。
///
/// 官方以独立浏览器窗口 420×760 打开，只有 `receiver_type == MSP` 时才显示入口
/// （`receiver.js:325-332`）。这里在桌面/平板用同尺寸对话框，手机用全屏页。
///
/// 行为对齐要点：
/// - 左摇杆 = 垂直 Throttle / 水平 Yaw；右摇杆 = 垂直 Pitch / 水平 Roll
///   （官方 `gimbals = [["Throttle","Yaw"],["Pitch","Roll"]]`）
/// - 通道值范围 1000~2000，中点 1500；CH5~CH12 各一根滑杆，默认 1000
/// - 未点「Enable controls」前**不发送**（官方 `if (!enableTX) return`）
/// - 启用后每 50ms 发一次 `MSP_SET_RAW_RC`（20Hz）
/// - 链路断开即关闭（官方 `if (!window.setRawRx(...)) window.current().close()`）
class InavSticksPage extends StatefulWidget {
  const InavSticksPage({super.key, this.embedded = false});

  /// 桌面/平板开对话框，手机开全屏页。
  static Future<void> show(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    if (!wide) {
      return Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const InavSticksPage(),
      ));
    }
    final size = MediaQuery.sizeOf(context);
    final height = (size.height * 0.92).clamp(420.0, 760.0);
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 420,
          height: height,
          child: const InavSticksPage(embedded: true),
        ),
      ),
    );
  }

  /// true 表示被包在对话框里（不画自己的 AppBar）。
  final bool embedded;

  @override
  State<InavSticksPage> createState() => _InavSticksPageState();
}

class _InavSticksPageState extends State<InavSticksPage> {
  /// MSP 通道索引 → 值。官方 `channelMSPIndexes`：Roll=0, Pitch=1, Throttle=2, Yaw=3。
  static const int _roll = 0;
  static const int _pitch = 1;
  static const int _throttle = 2;
  static const int _yaw = 3;

  static const int _minValue = 1000;
  static const int _maxValue = 2000;
  static const int _midValue = 1500;

  /// 官方初始值：Throttle=1000，其余摇杆=1500，CH5~12=1000。
  final Map<int, int> _values = <int, int>{
    _roll: _midValue,
    _pitch: _midValue,
    _throttle: _minValue,
    _yaw: _midValue,
    for (var i = 4; i < 12; i++) i: _minValue,
  };

  bool _enabled = false;
  bool _linkLost = false;
  Timer? _timer;
  bool _sending = false;

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  void _enable() {
    setState(() => _enabled = true);
    // 官方 setInterval(transmitChannels, 50)
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) => _transmit());
  }

  Future<void> _transmit() async {
    if (!_enabled || _sending || !mounted) return;
    _sending = true;
    try {
      final channels = List<int>.generate(12, (i) => _values[i] ?? _minValue);
      final ok = await context.read<InavReceiverProvider>().sendRawRc(channels);
      if (!ok && mounted) {
        _timer?.cancel();
        _timer = null;
        setState(() {
          _enabled = false;
          _linkLost = true;
        });
      }
    } finally {
      _sending = false;
    }
  }

  void _setValue(int channel, int value) {
    final v = value.clamp(_minValue, _maxValue);
    if (_values[channel] == v) return;
    setState(() => _values[channel] = v);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final body = _buildBody(context, l10n);
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _titleBar(context, l10n),
          Expanded(child: body),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.inavVirtualJoystickTitle)),
      body: body,
    );
  }

  /// 仿官方 27px 标题条（与 InavWebSection 视觉一致）。
  Widget _titleBar(BuildContext context, AppLocalizations l10n) {
    return Container(
      height: 27,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: InavWebColors.panelHeaderBg,
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.inavVirtualJoystickTitle,
              style: const TextStyle(
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w600,
                color: InavWebColors.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          InkWell(
            onTap: () => Navigator.of(context).maybePop(),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close, size: 16, color: InavWebColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n) {
    return Container(
      color: InavWebColors.pageBg,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 双摇杆：官方 .control-gimbals
            LayoutBuilder(builder: (context, c) {
              final side = ((c.maxWidth - 16) / 2).clamp(110.0, 150.0);
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Gimbal(
                    size: side,
                    vertLabel: l10n.inavAxisThrottle,
                    horzLabel: l10n.inavAxisYaw,
                    vert: _values[_throttle]!,
                    horz: _values[_yaw]!,
                    onChanged: (vert, horz) {
                      _setValue(_throttle, vert);
                      _setValue(_yaw, horz);
                    },
                  ),
                  const SizedBox(width: 16),
                  _Gimbal(
                    size: side,
                    vertLabel: l10n.inavAxisPitch,
                    horzLabel: l10n.inavAxisRoll,
                    vert: _values[_pitch]!,
                    horz: _values[_roll]!,
                    onChanged: (vert, horz) {
                      _setValue(_pitch, vert);
                      _setValue(_roll, horz);
                    },
                  ),
                ],
              );
            }),
            const SizedBox(height: 18),
            // 8 根竖向滑杆 CH5~CH12（官方 .control-sliders）
            SizedBox(
              height: 170,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 4; i < 12; i++)
                    _ChannelSlider(
                      channel: i + 1,
                      value: _values[i]!,
                      min: _minValue,
                      max: _maxValue,
                      onChanged: (v) => _setValue(i, v),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_linkLost)
              InavWebInfoBlock(text: l10n.inavSticksLinkLost)
            else if (!_enabled)
              Container(
                decoration: BoxDecoration(
                  color: InavWebColors.warningBg,
                  border: Border.all(color: InavWebColors.warningBorder),
                  borderRadius: BorderRadius.circular(3),
                ),
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.inavSticksWarning1,
                      style: const TextStyle(
                        fontSize: AgcType.bodySmall,
                        height: 1.45,
                        color: InavWebColors.warningText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.inavSticksWarning2,
                      style: const TextStyle(
                        fontSize: AgcType.bodySmall,
                        height: 1.45,
                        color: InavWebColors.warningText,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        height: 28,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: InavWebColors.accent,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            textStyle: const TextStyle(fontSize: AgcType.bodySmall),
                          ),
                          onPressed: _enable,
                          child: Text(l10n.inavSticksEnable),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF2E9E4F),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l10n.inavSticksActive,
                    style: const TextStyle(
                      fontSize: AgcType.bodySmall,
                      color: InavWebColors.textSecondary,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// 单个摇杆：`#EEEEEE` 方块 + 十字线 + 红色圆点（官方 120×120、点 20px）。
class _Gimbal extends StatelessWidget {
  const _Gimbal({
    required this.size,
    required this.vertLabel,
    required this.horzLabel,
    required this.vert,
    required this.horz,
    required this.onChanged,
  });

  final double size;
  final String vertLabel;
  final String horzLabel;
  final int vert;
  final int horz;
  final void Function(int vert, int horz) onChanged;

  double get _hx => ((horz - 1000) / 1000).clamp(0.0, 1.0);
  double get _vy => ((vert - 1000) / 1000).clamp(0.0, 1.0);

  void _handle(Offset local) {
    final h = ((local.dx / size) * 1000 + 1000).round().clamp(1000, 2000);
    // 官方：stickValues[...] = 1.0 - (pageY - top) / size
    final v =
        ((1 - (local.dy / size)) * 1000 + 1000).round().clamp(1000, 2000);
    onChanged(v, h);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 14,
              height: size,
              child: RotatedBox(
                quarterTurns: 3,
                child: Center(
                  child: Text(
                    vertLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      color: InavWebColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => _handle(d.localPosition),
              onPanUpdate: (d) => _handle(d.localPosition),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEEEEE),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: InavWebColors.panelBorder),
                ),
                child: Stack(
                  children: [
                    // 十字线（官方 #DDD，1px 居中）
                    Positioned(
                      left: size / 2,
                      top: 0,
                      bottom: 0,
                      child: Container(width: 1, color: const Color(0xFFDDDDDD)),
                    ),
                    Positioned(
                      top: size / 2,
                      left: 0,
                      right: 0,
                      child: Container(height: 1, color: const Color(0xFFDDDDDD)),
                    ),
                    // 摇杆点：20px 红圆，中心跟随
                    Positioned(
                      left: _hx * size - 10,
                      top: (1 - _vy) * size - 10,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF3232),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: size,
          child: Text(
            horzLabel,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              color: InavWebColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// 竖向通道滑杆（替代官方 noUiSlider，尺寸 30×150，数值常显）。
class _ChannelSlider extends StatelessWidget {
  const _ChannelSlider({
    required this.channel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final int channel;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  static const double _trackHeight = 120;

  void _handle(double dy) {
    final t = (1 - (dy / _trackHeight)).clamp(0.0, 1.0);
    onChanged((t * (max - min) + min).round());
  }

  @override
  Widget build(BuildContext context) {
    final t = ((value - min) / (max - min)).clamp(0.0, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: _trackHeight,
          width: 30,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: (d) => _handle(d.localPosition.dy),
            onPanUpdate: (d) => _handle(d.localPosition.dy),
            child: Center(
              child: Container(
                width: 6,
                height: _trackHeight,
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E2E2),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      bottom: t * (_trackHeight - 10),
                      left: -4,
                      child: Container(
                        width: 14,
                        height: 10,
                        decoration: BoxDecoration(
                          color: InavWebColors.accent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$value',
          style: const TextStyle(
            fontSize: AgcType.micro,
            color: InavWebColors.textPrimary,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          'CH$channel',
          style: const TextStyle(
            fontSize: AgcType.micro,
            color: InavWebColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
