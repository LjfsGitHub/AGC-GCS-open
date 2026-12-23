import 'package:flutter/material.dart';
import '../../../theme/agc_tokens.dart';

/// 官方 `tabs/auxiliary.html` 每个 range 里的 `channel-slider`。
///
/// 官方控件是 noUiSlider（`tabs/auxiliary.js:181-200`）：
/// - `step: 25`、`margin: 50`、`behaviour: 'snap-drag'`
/// - `connect: true`，连接段颜色 `#37a8db`（`src/css/tabs/auxiliary.css:11`）
/// - `pips: { mode: 'values', values: [900,1000,1200,1400,1500,1600,1800,2000,2100], density: 4, stepped: true }`
/// - 轨道上方叠一条 `.marker`（`auxiliary.css:84`，6×13、`#37a8db`）表示当前通道位置
///
/// 这里用 `CustomPaint` 重画，交互只保留官方实际用到的「拖把手 + 拖区间」：
/// 抓到哪个把手拖哪个，两个把手之间整体拖动，`margin: 50` 保证最小间隔
/// （即 2 个 step，避免退化成一个点无法操作）。
class InavAuxRangeSlider extends StatefulWidget {
  final int start;
  final int end;

  /// 当前通道值；`null` 表示还没有实时数据，不画 marker。
  final int? channelValue;

  /// 为 null 表示只读。
  final void Function(int start, int end)? onChanged;

  /// 官方的 9 个刻度值（`auxiliary.js:191`）。
  static const pips = <int>[
    900,
    1000,
    1200,
    1400,
    1500,
    1600,
    1800,
    2000,
    2100,
  ];

  static const minValue = 900;
  static const maxValue = 2100;
  static const step = 25;
  static const minGap = 50;

  const InavAuxRangeSlider({
    super.key,
    required this.start,
    required this.end,
    this.channelValue,
    this.onChanged,
  });

  @override
  State<InavAuxRangeSlider> createState() => _InavAuxRangeSliderState();
}

class _InavAuxRangeSliderState extends State<InavAuxRangeSlider> {
  /// 0 = 接近起点把手，1 = 接近终点把手，2 = 两点之间（整体拖动）
  int _dragTarget = -1;
  int _dragOriginStart = 0;
  int _dragOriginEnd = 0;
  double _dragOriginX = 0;

  static const _trackHeight = 6.0;
  static const _handleW = 14.0;
  static const _handleH = 24.0;
  static const _trackCenterY = 15.0;
  static const _totalHeight = 48.0;

  int _snap(int v) {
    final snapped = (v / InavAuxRangeSlider.step).round() *
        InavAuxRangeSlider.step;
    return snapped.clamp(
        InavAuxRangeSlider.minValue, InavAuxRangeSlider.maxValue);
  }

  double _valueToX(int v, double trackLeft, double trackWidth) {
    final t = (v - InavAuxRangeSlider.minValue) /
        (InavAuxRangeSlider.maxValue - InavAuxRangeSlider.minValue);
    return trackLeft + t * trackWidth;
  }

  void _onDragStart(DragStartDetails d, double trackLeft, double trackWidth) {
    if (widget.onChanged == null) return;
    _dragOriginX = d.localPosition.dx;
    _dragOriginStart = widget.start;
    _dragOriginEnd = widget.end;
    final xs = _valueToX(widget.start, trackLeft, trackWidth);
    final xe = _valueToX(widget.end, trackLeft, trackWidth);
    final dx = d.localPosition.dx;
    if (dx >= xs - 8 && dx <= xe + 8 && dx > xs + 8 && dx < xe - 8) {
      _dragTarget = 2; // 区间内部：整体平移
    } else {
      _dragTarget = (dx - xs).abs() <= (dx - xe).abs() ? 0 : 1;
    }
    setState(() {});
  }

  void _onDragUpdate(DragUpdateDetails d, double trackLeft, double trackWidth) {
    final cb = widget.onChanged;
    if (cb == null || _dragTarget < 0) return;
    final deltaValue = ((d.localPosition.dx - _dragOriginX) / trackWidth *
            (InavAuxRangeSlider.maxValue - InavAuxRangeSlider.minValue))
        .round();
    var s = _dragOriginStart;
    var e = _dragOriginEnd;
    if (_dragTarget == 2) {
      // 整体平移：先钳制位移量，保证两端都不越界
      final span = e - s;
      final shiftedStart = (s + deltaValue).clamp(
          InavAuxRangeSlider.minValue,
          InavAuxRangeSlider.maxValue - span);
      s = _snap(shiftedStart);
      e = s + span;
    } else if (_dragTarget == 0) {
      s = _snap(_dragOriginStart + deltaValue);
      if (s > e - InavAuxRangeSlider.minGap) {
        s = e - InavAuxRangeSlider.minGap;
      }
      if (s < InavAuxRangeSlider.minValue) {
        s = InavAuxRangeSlider.minValue;
      }
    } else {
      e = _snap(_dragOriginEnd + deltaValue);
      if (e < s + InavAuxRangeSlider.minGap) {
        e = s + InavAuxRangeSlider.minGap;
      }
      if (e > InavAuxRangeSlider.maxValue) {
        e = InavAuxRangeSlider.maxValue;
      }
    }
    if (s != widget.start || e != widget.end) cb(s, e);
  }

  void _onDragEnd() {
    if (_dragTarget >= 0) setState(() => _dragTarget = -1);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    return SizedBox(
      height: _totalHeight,
      child: LayoutBuilder(builder: (context, c) {
        const trackLeft = _handleW / 2;
        final trackWidth = (c.maxWidth - _handleW).clamp(1.0, double.infinity);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: enabled
              ? (d) => _onDragStart(d, trackLeft, trackWidth)
              : null,
          onHorizontalDragUpdate: enabled
              ? (d) => _onDragUpdate(d, trackLeft, trackWidth)
              : null,
          onHorizontalDragEnd: enabled ? (_) => _onDragEnd() : null,
          onHorizontalDragCancel: enabled ? _onDragEnd : null,
          child: CustomPaint(
            painter: _AuxSliderPainter(
              start: widget.start,
              end: widget.end,
              channelValue: widget.channelValue,
              enabled: enabled,
            ),
          ),
        );
      }),
    );
  }
}

class _AuxSliderPainter extends CustomPainter {
  final int start;
  final int end;
  final int? channelValue;
  final bool enabled;

  static const _handleW = _InavAuxRangeSliderState._handleW;
  static const _handleH = _InavAuxRangeSliderState._handleH;
  static const _trackHeight = _InavAuxRangeSliderState._trackHeight;
  static const _trackCenterY = _InavAuxRangeSliderState._trackCenterY;

  _AuxSliderPainter({
    required this.start,
    required this.end,
    required this.channelValue,
    required this.enabled,
  });

  double _x(int v, double left, double width) {
    final t = (v - InavAuxRangeSlider.minValue) /
        (InavAuxRangeSlider.maxValue - InavAuxRangeSlider.minValue);
    return left + t * width;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const accent = Color(0xFF37A8DB);
    const trackFill = Color(0xFFFAFAFA);
    const trackBorder = Color(0xFFD3D3D3);

    const left = _handleW / 2;
    final width = (size.width - _handleW).clamp(1.0, double.infinity);
    const trackTop = _trackCenterY - _trackHeight / 2;
    final trackRect = Rect.fromLTWH(left, trackTop, width, _trackHeight);
    final rrect = RRect.fromRectAndRadius(trackRect, const Radius.circular(3));

    canvas.drawRRect(rrect, Paint()..color = trackFill);
    canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = trackBorder);

    // connect: true → 两把手之间填 accent 色
    final xs = _x(start, left, width);
    final xe = _x(end, left, width);
    if (xe > xs) {
      canvas.save();
      canvas.clipRRect(rrect);
      canvas.drawRect(
          Rect.fromLTRB(xs, trackTop, xe, trackTop + _trackHeight),
          Paint()..color = accent);
      canvas.restore();
    }

    // pips：9 个刻度线 + 数值（official pips values mode）
    final pipPaint = Paint()
      ..color = trackBorder
      ..strokeWidth = 1;
    for (final v in InavAuxRangeSlider.pips) {
      final x = _x(v, left, width);
      canvas.drawLine(
          Offset(x, trackTop + _trackHeight + 2),
          Offset(x, trackTop + _trackHeight + 6),
          pipPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: '$v',
          style: const TextStyle(
              fontSize: AgcType.micro, color: Color(0xFF999999), height: 1.0),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      // 两端数值向内收，避免被裁掉
      final tx = (x - tp.width / 2)
          .clamp(0.0, (size.width - tp.width).clamp(0.0, double.infinity));
      tp.paint(canvas, Offset(tx, trackTop + _trackHeight + 8));
    }

    // marker：当前通道值位置（auxiliary.css:84，6×13）
    if (channelValue != null) {
      final mv = channelValue!.clamp(
          InavAuxRangeSlider.minValue, InavAuxRangeSlider.maxValue);
      final mx = _x(mv, left, width);
      final rect = Rect.fromLTWH(mx - 3, _trackCenterY - 6.5, 6, 13);
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(3));
      canvas.drawRRect(rr, Paint()..color = accent);
      // 官方这个 marker 与 connect 同色，压在 connect 上会看不见；
      // 补一圈半透明白描边只为可辨识，不改变原尺寸与位置。
      canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = Colors.white.withValues(alpha: 0.85));
    }

    // 两个把手：白底 + #D9D9D9 边（noUiSlider 默认 handle 样式）
    for (final x in [xs, xe]) {
      final rect = Rect.fromLTWH(x - _handleW / 2, _trackCenterY - _handleH / 2,
          _handleW, _handleH);
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(3));
      canvas.drawRRect(
          rr,
          Paint()
            ..color = Colors.black.withValues(alpha: enabled ? 0.10 : 0.04));
      final inner = Rect.fromLTWH(
          rect.left, rect.top - 1, rect.width, rect.height);
      final irr = RRect.fromRectAndRadius(inner, const Radius.circular(3));
      canvas.drawRRect(irr, Paint()..color = const Color(0xFFFFFFFF));
      canvas.drawRRect(
          irr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0xFFD9D9D9));
    }
  }

  @override
  bool shouldRepaint(_AuxSliderPainter old) =>
      old.start != start ||
      old.end != end ||
      old.channelValue != channelValue ||
      old.enabled != enabled;
}
