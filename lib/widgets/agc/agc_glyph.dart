import 'package:flutter/material.dart';

/// 全站统一的线性图标：24 视觉盒 + 1.5 笔画 + 圆头端点。
///
/// 之前图标是 Material 图标和自绘线稿混用，Material 在 24 盒里是 2px 笔画，
/// 放进同一屏就显得重一档。这一套覆盖导航和首页入口，笔画可控。
/// 标签栏的四枚图标，统一 24 视觉盒 + 1.5 笔画。
///
/// 之前用 Material 图标，和页面里的自绘线稿、彩色方底图标是三套笔重；
/// 这一组是自绘的，笔画和端点风格一致，放在一起才"成套"。
enum AgcGlyph {
  home,
  tools,
  forum,
  settings,
  connect,
  importConfig,
  sparkle,
  tune,
  book,
  shieldCheck,
  history,

  /// 列表行的"可进入"箭头。替代 Icons.chevron_right：
  /// Material 在 18~20px 时的视觉笔画约 2px，和 1.5px 的自绘图标并排会重一档。
  chevron,
}

class AgcGlyphIcon extends StatelessWidget {
  const AgcGlyphIcon({
    super.key,
    required this.glyph,
    required this.color,
    this.size = 24,
  });

  final AgcGlyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: AgcGlyphPainter(glyph, color)),
      );
}

class AgcGlyphPainter extends CustomPainter {
  AgcGlyphPainter(this.glyph, this.color);

  final AgcGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24.0;
    canvas.save();
    canvas.scale(k);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;

    switch (glyph) {
      case AgcGlyph.home:
        canvas.drawPath(
          Path()
            ..moveTo(4, 10.2)
            ..lineTo(12, 4.2)
            ..lineTo(20, 10.2)
            ..lineTo(20, 18.6)
            ..quadraticBezierTo(20, 20, 18.6, 20)
            ..lineTo(5.4, 20)
            ..quadraticBezierTo(4, 20, 4, 18.6)
            ..close(),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(9.8, 20)
            ..lineTo(9.8, 15.2)
            ..lineTo(14.2, 15.2)
            ..lineTo(14.2, 20),
          p,
        );
      case AgcGlyph.tools:
        for (final o in const <Offset>[
          Offset(4, 4),
          Offset(13.6, 4),
          Offset(4, 13.6),
          Offset(13.6, 13.6),
        ]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(o.dx, o.dy, 6.4, 6.4),
              const Radius.circular(2),
            ),
            p,
          );
        }
      case AgcGlyph.forum:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 4.5, 17, 12.4),
            const Radius.circular(3.6),
          ),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(8.6, 16.9)
            ..lineTo(8.6, 20.4)
            ..lineTo(12.6, 16.9),
          p,
        );
      case AgcGlyph.settings:
      case AgcGlyph.tune:
        for (final y in const <double>[7.5, 12, 16.5]) {
          canvas.drawLine(Offset(3.5, y), Offset(20.5, y), p);
        }
        final knobs = glyph == AgcGlyph.settings
            ? const <Offset>[Offset(9, 7.5), Offset(15, 12), Offset(8, 16.5)]
            : const <Offset>[Offset(15, 7.5), Offset(9, 12), Offset(14, 16.5)];
        for (final c in knobs) {
          canvas.drawCircle(c, 2.1, p);
        }
      case AgcGlyph.connect:
        // 链环：两个交叠的圆角环，比"插头"在小尺寸下更容易认
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(3.4, 8.4, 10, 7.2),
              const Radius.circular(3.6)),
          p,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(10.6, 8.4, 10, 7.2),
              const Radius.circular(3.6)),
          p,
        );
      case AgcGlyph.importConfig:
        // 下载进托盘
        canvas.drawLine(const Offset(12, 4), const Offset(12, 13.6), p);
        canvas.drawPath(
          Path()
            ..moveTo(8.4, 10.2)
            ..lineTo(12, 13.8)
            ..lineTo(15.6, 10.2),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(4.2, 15.6)
            ..lineTo(4.2, 18.4)
            ..quadraticBezierTo(4.2, 20, 5.8, 20)
            ..lineTo(18.2, 20)
            ..quadraticBezierTo(19.8, 20, 19.8, 18.4)
            ..lineTo(19.8, 15.6),
          p,
        );
      case AgcGlyph.book:
        canvas.drawPath(
          Path()
            ..moveTo(4.5, 5.6)
            ..quadraticBezierTo(12, 4.4, 19.5, 5.6)
            ..lineTo(19.5, 18.4)
            ..quadraticBezierTo(12, 17.2, 4.5, 18.4)
            ..close(),
          p,
        );
        canvas.drawLine(const Offset(12, 6.0), const Offset(12, 18.0), p);
      case AgcGlyph.shieldCheck:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3.6)
            ..lineTo(19, 6.4)
            ..lineTo(19, 11.4)
            ..quadraticBezierTo(19, 17.2, 12, 20.2)
            ..quadraticBezierTo(5, 17.2, 5, 11.4)
            ..lineTo(5, 6.4)
            ..close(),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(9, 11.8)
            ..lineTo(11.2, 14)
            ..lineTo(15.2, 9.8),
          p,
        );
      case AgcGlyph.history:
        canvas.drawCircle(const Offset(12, 12), 7.6, p);
        canvas.drawPath(
          Path()
            ..moveTo(12, 7.8)
            ..lineTo(12, 12.2)
            ..lineTo(15.2, 13.8),
          p,
        );
      case AgcGlyph.chevron:
        canvas.drawPath(
          Path()
            ..moveTo(9.6, 5.8)
            ..lineTo(15.9, 12)
            ..lineTo(9.6, 18.2),
          p,
        );
      case AgcGlyph.sparkle:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3.6)
            ..lineTo(13.7, 9.3)
            ..lineTo(19.4, 11)
            ..lineTo(13.7, 12.7)
            ..lineTo(12, 18.4)
            ..lineTo(10.3, 12.7)
            ..lineTo(4.6, 11)
            ..lineTo(10.3, 9.3)
            ..close(),
          p,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant AgcGlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}

/// 标签栏的单项（图标 + 文字）
