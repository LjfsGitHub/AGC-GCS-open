import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../models/inav/inav_led_strip.dart';
import 'inav_web_widgets.dart';

/// LED 16×16 布线画布。
///
/// 官方结构：`tabs/led_strip.html:18-42` 的 `.mainGrid`（256 个 `.gPoint`）+
/// `.gridSections` 16 块 + 布线控制按钮。官方交互由两套机制叠成：
///
/// 1. **布线模式**（`.funcWire`，`tabs/led_strip.js:435-439`）：点/拖过的
///    空格子按「最小空缺序号」分配导线号（`:489-515`），并按位置推荐朝向；
/// 2. **jQuery UI selectable**（`:488`）：在网格上**框选**一批格子，
///    方向按钮 / 功能下拉 / 叠加勾选框 / 颜色块都作用在这个集合上。
///
/// 我方把这两套合成一个 `GestureDetector`：单击 = 选一格（布线模式下 = 布线），
/// 拖拽 = 画选框（布线模式下 = 依次布线）。整格绘制走单个 `CustomPainter`，
/// 避免 256 个 Widget 在框选过程中反复重建。
///
/// 配色取官方 `src/css/tabs/led_strip.css:29`（`.gPoint` `#ececec`、1px
/// `#adadad`、圆角 7）与 `:40-86`（按**基础功能**上色的 8 种底色）。
class InavLedGridCanvas extends StatefulWidget {
  final List<InavLedStripLed> leds;
  final List<Color> palette;

  /// 选中格子集合，键 = `y * 16 + x`。
  final Set<int> selection;
  final bool wireMode;

  /// 单击某格。
  final void Function(int x, int y) onTapCell;

  /// 框选结果（按阅读顺序）。`additive` 表示按住 Shift 追加。
  final void Function(Set<int> cells) onBandSelect;

  const InavLedGridCanvas({
    super.key,
    required this.leds,
    required this.palette,
    required this.selection,
    required this.wireMode,
    required this.onTapCell,
    required this.onBandSelect,
  });

  @override
  State<InavLedGridCanvas> createState() => _InavLedGridCanvasState();
}

class _InavLedGridCanvasState extends State<InavLedGridCanvas> {
  Offset? _bandStart;
  Offset? _bandEnd;
  double _cellSize = 24;

  bool get _banding => _bandStart != null && _bandEnd != null;

  Rect? get _bandRect {
    if (!_banding) return null;
    return Rect.fromPoints(_bandStart!, _bandEnd!);
  }

  Set<int> _cellsIn(Rect rect) {
    final out = <int>{};
    const n = InavLedStripConstants.gridSize;
    final x0 = (rect.left / _cellSize).floor().clamp(0, n - 1);
    final x1 = (rect.right / _cellSize).ceil().clamp(1, n) - 1;
    final y0 = (rect.top / _cellSize).floor().clamp(0, n - 1);
    final y1 = (rect.bottom / _cellSize).ceil().clamp(1, n) - 1;
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        out.add(y * n + x);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final maxW = c.maxWidth.isFinite ? c.maxWidth : 420.0;
        // 官方 16 格 × (23px + 3px×2 边距) ≈ 464px；手机上按可用宽度缩。
        final side = maxW.clamp(220.0, 464.0);
        _cellSize = side / InavLedStripConstants.gridSize;

        return SizedBox(
          width: side,
          height: side,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // 不再用自定义的「按下即抢」PanGestureRecognizer：
            // 它在 addAllowedPointer 里同步 resolve(accepted)，会把鼠标指针
            // （Windows 上 id 恒为 1）留在 pointerRouter 里，之后整个 App
            // 只收得到 hover、收不到按下 —— 现场就是「点哪个小方格都没反应，
            // 连左侧导航也点不动，像卡死」。改用标准 GestureDetector：
            // 单击走 onTapUp（不参赛），拖拽走 onPan*（超过 slop 才参赛）。
            onTapUp: (d) => _tapAt(d.localPosition),
            onPanStart: (d) => setState(() {
              _bandStart = d.localPosition;
              _bandEnd = d.localPosition;
            }),
            onPanUpdate: (d) => setState(() => _bandEnd = d.localPosition),
            onPanEnd: (_) => _finishBand(),
            onPanCancel: _finishBand,
            child: CustomPaint(
              painter: _LedGridPainter(
                leds: widget.leds,
                palette: widget.palette,
                selection: widget.selection,
                wireMode: widget.wireMode,
                band: _bandRect,
                cell: _cellSize,
              ),
            ),
          ),
        );
      },
    );
  }

  /// 单击落点 → 单格；只在这里做，不再借 band 的空矩形兜底。
  void _tapAt(Offset local) {
    final x = (local.dx / _cellSize).floor();
    final y = (local.dy / _cellSize).floor();
    if (x < 0 || y < 0) return;
    if (x >= InavLedStripConstants.gridSize ||
        y >= InavLedStripConstants.gridSize) {
      return;
    }
    widget.onTapCell(x, y);
  }

  void _finishBand() {
    final rect = _bandRect;
    setState(() {
      _bandStart = null;
      _bandEnd = null;
    });
    if (rect == null || (rect.width < 4 && rect.height < 4)) return;
    widget.onBandSelect(_cellsIn(rect));
  }
}


/// 基础功能底色（`src/css/tabs/led_strip.css:40-86`）。
Color inavLedFunctionColor(int baseFunctionId) {
  switch (baseFunctionId.clamp(0, 7)) {
    case 1: // f 模式与朝向
      return const Color(0xFF32CD32);
    case 2: // a 锁定状态
      return const Color(0xFF349BFF);
    case 3: // l 电池
      return const Color(0xFFFF00FF);
    case 4: // s RSSI
      return const Color(0xFFA52A2A);
    case 5: // g GPS
      return const Color(0xFF008000);
    case 6: // r 环
      return const Color(0xFFACACAC);
    case 7: // h 通道
      return const Color(0xFF87CEEB);
    default: // c 颜色
      return const Color(0xFFECECEC);
  }
}

class _LedGridPainter extends CustomPainter {
  final List<InavLedStripLed> leds;
  final List<Color> palette;
  final Set<int> selection;
  final bool wireMode;
  final Rect? band;
  final double cell;

  _LedGridPainter({
    required this.leds,
    required this.palette,
    required this.selection,
    required this.wireMode,
    required this.band,
    required this.cell,
  });

  static final Map<String, TextPainter> _textCache = <String, TextPainter>{};

  static TextPainter _text(String text, double size, Color color,
      {bool bold = true}) {
    final key = '$text|${size.toStringAsFixed(1)}|${color.toARGB32()}|$bold';
    final hit = _textCache[key];
    if (hit != null) return hit;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          height: 1,
          shadows: const [
            Shadow(
                color: Color(0x99000000), blurRadius: 1, offset: Offset(1, 1))
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (_textCache.length > 512) _textCache.clear();
    _textCache[key] = tp;
    return tp;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 官方 `.mainGrid` 底色 `#dcdcdc`（`led_strip.css:26`）。
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFFDCDCDC));

    final byCell = <int, InavLedStripLed>{};
    for (final led in leds) {
      if (!led.isPlaced) continue;
      byCell[led.y * InavLedStripConstants.gridSize + led.x] = led;
    }

    final margin = cell * 0.06;
    final radius = Radius.circular(cell * 0.3);
    for (var i = 0; i < InavLedStripConstants.gridCells; i++) {
      final x = i % InavLedStripConstants.gridSize;
      final y = i ~/ InavLedStripConstants.gridSize;
      final rect = Rect.fromLTWH(x * cell + margin, y * cell + margin,
              cell - margin * 2, cell - margin * 2)
          .deflate(0.5);
      final led = byCell[i];
      final selected = selection.contains(i);

      var bg = const Color(0xFFECECEC);
      if (led != null) bg = inavLedFunctionColor(led.baseFunctionId);
      // 布线模式下未布线的格子给一点绿色提示（官方整块网格 `.gridWire`
      // 变绿，`led_strip.css:173`；逐格提示更清楚哪个格子还能点）。
      if (led == null && wireMode) bg = const Color(0xFFD8F0D8);

      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, radius),
        Paint()..color = bg,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, radius),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 2.2 : 1
          ..color = selected ? InavWebColors.accent : const Color(0xFFADADAD),
      );

      if (led == null) continue;

      // 颜色类功能（c / r）在格子里画一小块真实调色板颜色
      // （官方 `.overlay-color`，`led_strip.css:88-96`）。
      if (led.baseFunctionId == 0 || led.baseFunctionId == 6) {
        final c = (led.color >= 0 && led.color < palette.length)
            ? palette[led.color]
            : const Color(0xFF000000);
        final s = cell * 0.42;
        final chip = Rect.fromCenter(
          center: Offset(rect.left + s * 0.62, rect.top + s * 0.62),
          width: s,
          height: s,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(chip, Radius.circular(s * 0.25)),
          Paint()..color = c,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(chip, Radius.circular(s * 0.25)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = const Color(0x66000000),
        );
      }

      // 导线序号（官方 `.wire`，`led_strip.css:159-172`：白色粗体 + 黑影）。
      final tp = _text('${led.index}', cell * 0.46, Colors.white);
      tp.paint(
        canvas,
        Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2),
      );

      _paintDirections(canvas, rect, led);
      _paintOverlays(canvas, rect, led);
    }

    final b = band;
    if (b != null) {
      canvas.drawRect(b, Paint()..color = const Color(0x332C8CCB));
      canvas.drawRect(
        b,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = InavWebColors.accent,
      );
    }
  }

  /// 朝向标记：四边画小三角，`u`/`d` 画在左上/右上角
  /// （官方 `.indicators` 的 CSS 三角，`led_strip.css:277-320`）。
  void _paintDirections(Canvas canvas, Rect rect, InavLedStripLed led) {
    final p = Paint()..color = const Color(0xCC000000);
    final t = cell * 0.2;
    final mask = led.directionMask;
    bool has(int bit) => ((mask >> bit) & 1) != 0;

    if (has(0)) {
      final path = Path()
        ..moveTo(rect.center.dx - t / 2, rect.top + 1)
        ..lineTo(rect.center.dx + t / 2, rect.top + 1)
        ..lineTo(rect.center.dx, rect.top + 1 + t * 0.8)
        ..close();
      canvas.drawPath(path, p);
    }
    if (has(2)) {
      final path = Path()
        ..moveTo(rect.center.dx - t / 2, rect.bottom - 1)
        ..lineTo(rect.center.dx + t / 2, rect.bottom - 1)
        ..lineTo(rect.center.dx, rect.bottom - 1 - t * 0.8)
        ..close();
      canvas.drawPath(path, p);
    }
    if (has(3)) {
      final path = Path()
        ..moveTo(rect.left + 1, rect.center.dy - t / 2)
        ..lineTo(rect.left + 1, rect.center.dy + t / 2)
        ..lineTo(rect.left + 1 + t * 0.8, rect.center.dy)
        ..close();
      canvas.drawPath(path, p);
    }
    if (has(1)) {
      final path = Path()
        ..moveTo(rect.right - 1, rect.center.dy - t / 2)
        ..lineTo(rect.right - 1, rect.center.dy + t / 2)
        ..lineTo(rect.right - 1 - t * 0.8, rect.center.dy)
        ..close();
      canvas.drawPath(path, p);
    }
    if (has(4)) {
      final tp = _text('U', cell * 0.28, const Color(0xCC000000));
      tp.paint(canvas, Offset(rect.left + 1, rect.top + 1));
    }
    if (has(5)) {
      final tp = _text('D', cell * 0.28, const Color(0xCC000000));
      tp.paint(canvas,
          Offset(rect.right - tp.width - 1, rect.bottom - tp.height - 1));
    }
  }

  /// 叠加标记：官方用 4 个角的彩色小圆点（`led_strip.css:98-150`：
  /// w 红、i 黄、t 橙、o 棕、s 棕、b 蓝、n 深蓝）。
  void _paintOverlays(Canvas canvas, Rect rect, InavLedStripLed led) {
    const dotColors = <Color>[
      Color(0xFFFFA500), // t 油门 橙
      Color(0xFFA52A2A), // o Larson  棕
      Color(0xFF349BFF), // b 持续闪烁 蓝
      Color(0xFF0000FF), // n 着陆闪烁 深蓝
      Color(0xFFFFFF00), // i 指示灯 黄
      Color(0xFFFF0000), // w 警告 红
      Color(0xFFA52A2A), // e 闪光灯 棕
    ];
    final r = (cell * 0.09).clamp(1.0, 2.4);
    var slot = 0;
    for (var bit = 0; bit < 7; bit++) {
      if (((led.overlayMask >> bit) & 1) == 0) continue;
      final dx = rect.left + r * 1.6 + (slot % 2) * (rect.width - r * 3.2);
      final dy = rect.top + r * 1.6 + (slot ~/ 2 % 2) * (rect.height - r * 3.2);
      canvas.drawCircle(Offset(dx, dy), r, Paint()..color = dotColors[bit]);
      slot++;
    }
  }

  @override
  bool shouldRepaint(covariant _LedGridPainter old) =>
      old.cell != cell ||
      old.wireMode != wireMode ||
      old.band != band ||
      old.selection.length != selection.length ||
      !_setEquals(old.selection, selection) ||
      !_ledsEqual(old.leds, leds) ||
      old.palette != palette;

  static bool _setEquals(Set<int> a, Set<int> b) {
    if (a.length != b.length) return false;
    for (final v in a) {
      if (!b.contains(v)) return false;
    }
    return true;
  }

  static bool _ledsEqual(List<InavLedStripLed> a, List<InavLedStripLed> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.x != y.x ||
          x.y != y.y ||
          x.index != y.index ||
          x.baseFunctionId != y.baseFunctionId ||
          x.overlayMask != y.overlayMask ||
          x.directionMask != y.directionMask ||
          x.color != y.color) {
        return false;
      }
    }
    return true;
  }
}
