import 'package:flutter/material.dart';
import '../../theme/agc_tokens.dart';

/// ELRS 辅助通道横向拖动条：胶囊轨道、左右双色中位、黑底白描边拇指与三道握槽（不依赖 [Slider] / OverlayPortal）。
class ElrsAuxChannelSlider extends StatelessWidget {
  const ElrsAuxChannelSlider({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    required this.width,
    this.valueMicros,
    this.onInteractionStart,
  });

  final String title;

  /// 当前脉宽（μs），显示在标题下方小字。
  final int? valueMicros;

  /// 0…1，对应 CRSF 约 172…1811 μs（由父级换算）。
  final double value;
  final ValueChanged<double> onChanged;
  final double width;
  final VoidCallback? onInteractionStart;

  static const double _trackH = 22;
  static const double _thumbW = 24;
  static const double _thumbH = 26;
  static const double _laneH = 30;

  static double normFromLocalX(double x, double w) {
    if (w <= _thumbW) return 0.5;
    final span = w - _thumbW;
    return ((x - _thumbW * 0.5) / span).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final onBg = Colors.white.withValues(alpha: 0.92);
    final trackL = Colors.white.withValues(alpha: 0.12);
    final trackR = Colors.black.withValues(alpha: 0.55);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontSize: 9,
            fontWeight: FontWeight.w600,
            height: 1.05,
          ),
        ),
        if (valueMicros != null) ...[
          Text(
            '$valueMicros',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 8,
              height: 1.05,
            ),
          ),
        ],
        const SizedBox(height: 2),
        SizedBox(
          width: width,
          height: _laneH,
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              final v = value.clamp(0.0, 1.0);
              final thumbLeft = v * (w - _thumbW).clamp(0.0, double.infinity);

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) {
                  onInteractionStart?.call();
                  onChanged(normFromLocalX(d.localPosition.dx, w));
                },
                onHorizontalDragStart: (_) => onInteractionStart?.call(),
                onHorizontalDragUpdate: (d) {
                  onChanged(normFromLocalX(d.localPosition.dx, w));
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.centerLeft,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: (_laneH - _trackH) * 0.5),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AgcRadius.pill),
                        child: SizedBox(
                          height: _trackH,
                          width: w,
                          child: Row(
                            children: [
                              Expanded(child: ColoredBox(color: trackL)),
                              Expanded(child: ColoredBox(color: trackR)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: w * 0.5 - 0.5,
                      top: (_laneH - 12) * 0.5,
                      child: SizedBox(
                        width: 1,
                        height: 12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: thumbLeft,
                      top: (_laneH - _thumbH) * 0.5,
                      child: IgnorePointer(
                        child: _AuxSliderThumb(outline: onBg),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AuxSliderThumb extends StatelessWidget {
  const _AuxSliderThumb({required this.outline});

  final Color outline;

  static const double _w = ElrsAuxChannelSlider._thumbW;
  static const double _h = ElrsAuxChannelSlider._thumbH;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _w,
      height: _h,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(6),
          border:
              Border.all(color: outline.withValues(alpha: 0.95), width: 1.2),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 3,
                offset: const Offset(0, 1)),
          ],
        ),
        child: CustomPaint(
          painter: _GripLinesPainter(line: outline.withValues(alpha: 0.92)),
          size: const Size(_w, _h),
        ),
      ),
    );
  }
}

class _GripLinesPainter extends CustomPainter {
  _GripLinesPainter({required this.line});

  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final cx = size.width * 0.5;
    const gap = 3.5;
    final y0 = size.height * 0.28;
    final y1 = size.height * 0.72;
    for (var i = -1; i <= 1; i++) {
      final x = cx + i * gap;
      canvas.drawLine(Offset(x, y0), Offset(x, y1), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GripLinesPainter oldDelegate) =>
      oldDelegate.line != line;
}
