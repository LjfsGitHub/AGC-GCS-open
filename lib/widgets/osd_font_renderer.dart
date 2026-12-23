import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/inav/inav_osd_font.dart';

/// OSD 字体渲染器。
///
/// **首选**：官方随包字库 `assets/images/osd/default.mcm`（源自只读镜像
/// `resources/osd/analogue/default.mcm`，`tabs/osd.html:460` 的 `default` 按钮，
/// 也是 `tabs/osd.js:172` 的 `loaded_font_file` 初值）。解析口径见
/// `InavOsdFont`，共 **512 个字形**（MAX7456 两页 × 256），因此第二页符号
/// （`0x100..0x1FF`，如 `SYM_DIR_TO_HOME = 0x13C`）也能画真字形。
///
/// **兜底**：`assets/images/osd/clarity.png`（Mission Planner 那张 16×16 网格
/// 位图，207×303，格 12×18 间距 1）。只在 `.mcm` 缺失/解析失败时使用，
/// 且它只有第一页 256 个字形。
class OsdFontRenderer {
  static ui.Image? _fontImage;
  static InavOsdFont? _mcmFont;
  static bool _isLoading = false;

  /// 字形 Picture 缓存（按字符编码）。12×18 的 1px 方块录制一次，之后
  /// `drawPicture` + 缩放绘制，避免每帧重算上百个 `drawRect`。
  static final Map<int, ui.Picture> _glyphPictures = {};

  // 字体位图参数（参考Mission Planner的Visualizer.cs）
  static const int fontCharWidth = 12; // 每个字符的宽度（像素）
  static const int fontCharHeight = 18; // 每个字符的高度（像素）
  static const int horCount = 16; // 水平方向字符数量
  static const int vertCount = 16; // 垂直方向字符数量
  static const int margin = 1; // 字符间距

  /// 加载字库：先试官方 `.mcm`，再加载 PNG 兜底位图。
  static Future<void> loadFont() async {
    if (_isLoading) return;
    _isLoading = true;
    try {
      await _loadMcmFont();
      await _loadPngFont();
    } finally {
      _isLoading = false;
    }
  }

  static Future<void> _loadMcmFont() async {
    if (_mcmFont != null) return;
    try {
      final raw = await rootBundle.loadString('assets/images/osd/default.mcm');
      final font = InavOsdFont.parse(raw);
      if (font != null) {
        _mcmFont = font;
        _glyphPictures.clear();
      }
    } catch (e) {
      debugPrint('Failed to load OSD .mcm font: $e');
    }
  }

  static Future<void> _loadPngFont() async {
    if (_fontImage != null) return;
    try {
      final ByteData data =
          await rootBundle.load('assets/images/osd/clarity.png');
      final Uint8List bytes = data.buffer.asUint8List();
      final ui.Codec codec = await ui.instantiateImageCodec(bytes);
      final ui.FrameInfo frameInfo = await codec.getNextFrame();
      _fontImage = frameInfo.image;
    } catch (e) {
      debugPrint('Failed to load OSD font: $e');
    }
  }

  /// 已解析的官方 `.mcm` 字库（`null` 表示还没加载或加载失败）。
  static InavOsdFont? get mcmFont => _mcmFont;

  /// 已加载的字模位图（16×16 网格 = MAX7456 第一页 256 个字符）。
  static ui.Image? get fontImage => _fontImage;

  /// 取某个字符的 12×18 字形 `Picture`（逻辑尺寸 12×18，1 单位 = 1 像素）。
  ///
  /// 像素语义照官方 `FONT.constants.COLORS`（`tabs/osd.js:186-196`）：
  /// `0` 黑（预览底色本来就是黑，不画）、`1` 透明、`2` 白。
  /// 值 `3` 官方 COLORS 表里没有（canvas `fillStyle` 赋值失败会沿用上一个像素的
  /// 颜色，等于不确定），这里按 MAX7456 datasheet 的「透明」处理。
  static ui.Picture? glyphPicture(int charCode) {
    final cached = _glyphPictures[charCode];
    if (cached != null) return cached;
    final glyph = _mcmFont?.glyph(charCode);
    if (glyph == null) return null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final white = Paint()..color = const Color(0xFFFFFFFF);
    for (var y = 0; y < InavOsdFont.charHeight; y++) {
      final rowOffset = y * InavOsdFont.charWidth;
      for (var x = 0; x < InavOsdFont.charWidth; x++) {
        if (!InavOsdFont.isWhite(glyph[rowOffset + x])) continue;
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
          white,
        );
      }
    }
    final picture = recorder.endRecording();
    _glyphPictures[charCode] = picture;
    return picture;
  }

  /// 获取字符在 PNG 位图中的位置（仅兜底路径使用）。
  static Rect getCharRect(int charCode) {
    // 字符在16x16网格中的位置
    final row = charCode ~/ horCount;
    final col = charCode % horCount;

    // 计算在位图中的像素位置
    final x = col * (fontCharWidth + margin);
    final y = row * (fontCharHeight + margin);

    return Rect.fromLTWH(
      x.toDouble(),
      y.toDouble(),
      fontCharWidth.toDouble(),
      fontCharHeight.toDouble(),
    );
  }

  /// 绘制OSD符号字符
  static Widget buildSymbol(String itemKey,
      {double size = 14, bool preferMcm = true}) {
    // Mission Planner符号字符映射（Unicode字符码）
    final symbolCharMap = {
      'TEMP': 0x0E, // SYM_DEGREES_C
      'SATS': [0x1E, 0x1F], // SYM_SAT_L + SYM_SAT_R
      'HDOP': 0xBD, // SYM_HDOP_L (单独使用时显示左符号)
      'VSPEED': 0xA3, // SYM_UP
      'ASPEED': 0xE1, // SYM_ASPD
      'GSPEED': 0xE2, // SYM_GSPD
      'CURRENT': 0x9A, // SYM_AMP
      'BAT_VOLT': 0x91, // SYM_BATT_FULL + 1
      'AVGCELLV': 0x91, // SYM_BATT_FULL + 1
      'THROTTLE': 0x25, // SYM_PCNT
      'HEADING': 0xA8, // SYM_DEGR
      'FLTIME': 0x9C, // SYM_FLY
      'PITCH': 0xED, // SYM_PTCHDWN
      'ROLL': 0xEB, // SYM_ROLLL
      'ALTITUDE': 0xB1, // SYM_ALT_M
      'RSSI': 0x01, // SYM_RSSI
      'RPM': 0xE0, // SYM_RPM
      'ACRVOLT': 0x91, // SYM_BATT_FULL + 1
      'STATS': 0xF2, // SYM_EFF
      'POWER': 0x9A, // SYM_AMP
      'FLTMODE': 0xE9, // SYM_DISARMED
      'HOME': 0xBF, // SYM_HOME
      'HORIZON': 0xF3, // SYM_AH
      'COMPASS': 0x18, // SYM_HEADING_N
      'DIST': 0x22, // SYM_DIST
      'GPSLONG': 0xA7, // SYM_GPS_LONG
      'GPSLAT': 0xA6, // SYM_GPS_LAT
      'BATUSED': 0x07, // SYM_MAH
      'LINK_Q': 0xF8, // SYM_LQ
      'VTX_PWR': 0xF4, // SYM_MW
      'CURRENT2': 0x9A, // SYM_AMP
      'HOMEDIR': 0x60, // SYM_ARROW_START
      'HOMEDIST': 0x22, // SYM_DIST
      'BAT2_VLT': 0x91, // SYM_BATT_FULL + 1
      'ATEMP': 0x0E, // SYM_DEGREES_C
      'XTRACK': 0xEE, // SYM_XERR
      'WAYPOINT': 0xE5, // SYM_WPNO
      'ESCAMPS': 0x9A, // SYM_AMP
      'ESCRPM': 0xE0, // SYM_RPM
      'ESCTEMP': 0x0E, // SYM_DEGREES_C
      'RNGF': 0xF7, // SYM_RNGFD
      'FENCE': 0xF5, // SYM_FENCE_ENABLED
      'ARMING': 0x00, // SYM_ARMED
      'RESTVOLT': 0x91, // SYM_BATT_FULL + 1
      'BATTBAR': 0x90, // SYM_BATT_FULL
      'CELLVOLT': 0x91, // SYM_BATT_FULL + 1
      'CLK': 0xBC, // SYM_CLK
      'ASPD1': 0xE1, // SYM_ASPD
      'ASPD2': 0xE1, // SYM_ASPD
      'BTEMP': 0x0E, // SYM_DEGREES_C
      'EFF': 0xF2, // SYM_EFF
      'CLIMBEFF': 0xEC, // SYM_PTCHUP
      'WIND': 0x16, // SYM_WIND
      'TER_HGT': 0xEF, // SYM_TERALT
      'SIDEBARS': 0x13, // SYM_SIDEBAR_A
      // 直升机特有OSD项符号
      'COLLECTIVE': 0xEC, // SYM_PTCHUP (复用俯仰符号作为总距标识)
      'ROTOR_RPM': 0xE0, // SYM_RPM (复用RPM符号)
      'TAIL_RPM': 0xE0, // SYM_RPM (复用RPM符号)
    };

    final symbolData = symbolCharMap[itemKey];
    if (symbolData == null) {
      return const SizedBox.shrink();
    }

    // 如果是列表，绘制多个字符
    if (symbolData is List) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: symbolData
            .map((charCode) =>
                buildCharWidget(charCode, size, preferMcm: preferMcm))
            .toList(),
      );
    } else {
      return buildCharWidget(symbolData as int, size, preferMcm: preferMcm);
    }
  }

  /// 构建单个字符的 Widget（公开方法，供外部调用）。
  ///
  /// [preferMcm] 为 true（默认，INAV 页面）：用官方 `.mcm` 真字模，含第二页
  /// `0x100..0x1FF`；为 false（ArduPilot / Mission Planner OSD 预览）：
  /// 必须用 `clarity.png`。两套字库同一字符码含义不同，例如 `0x9A` 在
  /// MP 字库是安培、在 INAV `.mcm` 是 `mph`，混用会得到看似乱码的字形。
  static Widget buildCharWidget(int charCode, double size,
      {bool preferMcm = true}) {
    Widget build() {
      final mcmGlyph = _mcmFont?.glyph(charCode) != null;
      if (preferMcm && mcmGlyph) {
        return _OsdMcmCharWidget(charCode: charCode, size: size);
      }
      if (_fontImage != null) {
        return _OsdCharWidget(charCode: charCode, size: size);
      }
      // PNG 缺失时仍用 mcm 兜底，至少不会是空白。
      if (mcmGlyph) {
        return _OsdMcmCharWidget(charCode: charCode, size: size);
      }
      return SizedBox(width: size, height: size * 18.0 / 12.0);
    }

    if (_mcmFont == null && _fontImage == null) {
      // 字体还没加载完：触发加载并在完成后重建。
      return FutureBuilder<void>(
        future: loadFont(),
        builder: (context, snapshot) => build(),
      );
    }

    return build();
  }
}

/// 按官方 `.mcm` 字形绘制的字符 Widget。
class _OsdMcmCharWidget extends StatelessWidget {
  final int charCode;
  final double size;

  const _OsdMcmCharWidget({required this.charCode, required this.size});

  @override
  Widget build(BuildContext context) {
    // 12×18 的宽高比 = 2:3（`FONT.constants.SIZES`，`tabs/osd.js:190-191`）。
    return CustomPaint(
      size: Size(size, size * 18.0 / 12.0),
      painter: _OsdMcmCharPainter(charCode: charCode),
    );
  }
}

class _OsdMcmCharPainter extends CustomPainter {
  final int charCode;

  _OsdMcmCharPainter({required this.charCode});

  @override
  void paint(Canvas canvas, Size size) {
    final picture = OsdFontRenderer.glyphPicture(charCode);
    if (picture == null) return;
    canvas.save();
    canvas.scale(size.width / 12.0, size.height / 18.0);
    canvas.drawPicture(picture);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OsdMcmCharPainter oldDelegate) =>
      oldDelegate.charCode != charCode;
}

/// OSD字符Widget（使用CustomPaint绘制）
class _OsdCharWidget extends StatelessWidget {
  final int charCode;
  final double size;

  const _OsdCharWidget({
    required this.charCode,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    // OSD字符实际尺寸是12x18（宽x高），宽高比为2/3
    // 如果传入的size是宽度，则高度应该是size * 18 / 12 = size * 1.5
    final charWidth = size;
    final charHeight = size * 18.0 / 12.0; // 保持正确的宽高比
    return CustomPaint(
      size: Size(charWidth, charHeight),
      painter: _OsdCharPainter(charCode: charCode),
    );
  }
}

/// OSD字符绘制器
class _OsdCharPainter extends CustomPainter {
  final int charCode;

  _OsdCharPainter({required this.charCode});

  @override
  void paint(Canvas canvas, Size size) {
    final fontImage = OsdFontRenderer._fontImage;
    if (fontImage == null) return;

    final srcRect = OsdFontRenderer.getCharRect(charCode);
    final dstRect = Rect.fromLTWH(0, 0, size.width, size.height);

    canvas.drawImageRect(
      fontImage,
      srcRect,
      dstRect,
      Paint(),
    );
  }

  @override
  bool shouldRepaint(_OsdCharPainter oldDelegate) {
    return oldDelegate.charCode != charCode;
  }
}
