import 'dart:typed_data';

/// MAX7456 字模（`.mcm`）解析器 —— 逐行移植官方
/// `tabs/osd.js` 的 `FONT.parseMCMFontFile`（`:196-241`）与
/// `FONT.constants`（`:184-196`）。
///
/// 官方事实来源（只读）：
/// `官方镜像/inav-configurator/resources/osd/analogue/default.mcm`
/// （8 套字库之一；`tabs/osd.html:459-467` 的字体按钮首个就是 `default`，
/// 也是 `tabs/osd.js:172` 的 `loaded_font_file` 初值）。
///
/// 文件结构（官方 `:203-241` 逐字对应）：
/// * 第 1 行固定 `MAX7456`，否则整份放弃（`:214-218`）；
/// * 之后每 **64 行** 是一个字符（`:227` 的 `MAX_NVM_FONT_CHAR_FIELD_SIZE`）；
/// * 每行 8 个 `0`/`1` 字符 = 8 个像素 = 16 bit，按 **2 bit 一个像素**
///   拆成 4 个值（`:231-236` 的 `for (y = 0; y < 8; y += 2)`）；
/// * 一个字符共 64×4 = 256 个像素值，但 MAX7456 实际只有 12×18 = 216 个
///   （`drawCanvas` 的 `y * width + x` 上界，`:305-317`），尾部 40 个值不用；
/// * 像素值语义见 `COLORS`（`:186-196`）：`0` 黑、`1` 透明、`2` 白。
class InavOsdFont {
  InavOsdFont._(this.glyphs, this.rawBytes);

  /// 每个字形 216 个 2-bit 像素值（行优先，12 宽 × 18 高）。
  final List<Uint8List> glyphs;

  /// 每个字形在 `.mcm` 里的**原始 64 字节**（一行一个字节，官方
  /// `FONT.parseMCMFontFile` 的 `character_bytes`，`osd.js:245-250`）。
  ///
  /// 上传字库时只发前 [uploadBytesPerChar]（54）字节
  /// （官方 `FONT.msp.encode` 的 `MAX_NVM_FONT_CHAR_SIZE`，`osd.js:185/346`）。
  final List<Uint8List> rawBytes;

  /// 官方 `MAX_NVM_FONT_CHAR_SIZE`：真正写进 MAX7456 的字节数（12×18×2/8）。
  static const int uploadBytesPerChar = 54;

  /// 官方 `MAX_NVM_FONT_CHAR_FIELD_SIZE`：`.mcm` 里每个字符占的行数/字节数。
  static const int mcmBytesPerChar = 64;

  /// MAX7456 字符尺寸（官方 `FONT.constants.SIZES`，`:190-191`）。
  static const int charWidth = 12;
  static const int charHeight = 18;

  /// 每个字形实际使用的像素数。
  static const int pixelsPerChar = charWidth * charHeight;

  /// 官方每个字符吃掉的像素值总数：64 行（`MAX_NVM_FONT_CHAR_FIELD_SIZE`，
  /// `osd.js:190/227`）× 每行 4 个 2-bit 值 = 256。
  static const int _valuesPerChar = 64 * 4;

  int get charCount => glyphs.length;

  /// 按官方 `FONT.draw(charAddress)`（`osd.js:320-326`）取字形：
  /// 字符编码直接就是页内地址，`0..255` 第一页、`256..511` 第二页。
  Uint8List? glyph(int charCode) {
    if (charCode < 0 || charCode >= glyphs.length) return null;
    return glyphs[charCode];
  }

  /// 解析 `.mcm` 文本；首行不是 `MAX7456` 时返回 `null`（官方同样放弃，`:214-218`）。
  static InavOsdFont? parse(String raw) {
    final lines = raw.split('\n');
    if (lines.isEmpty || lines.first.trim() != 'MAX7456') return null;

    final glyphs = <Uint8List>[];
    final rawList = <Uint8List>[];
    var current = Uint8List(pixelsPerChar);
    var rawChar = Uint8List(mcmBytesPerChar);
    var consumed = 0; // 本字符已消费的 2-bit 值（官方 character_bits.length）

    for (var i = 1; i < lines.length; i++) {
      final line = lines[i].trim();
      // 官方不跳过空行（`parseInt('', 2)` 会给 NaN），这里跳过末尾空行避免脏值。
      if (line.isEmpty) continue;

      // 官方 `character_bytes.push(parseInt(line, 2))`：每行 8 个二进制位 = 1 字节。
      rawChar[(consumed ~/ 4) % mcmBytesPerChar] =
          int.tryParse(line, radix: 2) ?? 0;

      for (var y = 0; y < 8; y += 2) {
        final seg = y + 2 <= line.length
            ? line.substring(y, y + 2)
            : line.padRight(8, '0').substring(y, y + 2);
        final v = int.tryParse(seg, radix: 2) ?? 0;
        if (consumed < pixelsPerChar) current[consumed] = v;
        consumed++;
      }

      // 官方在「本字符已攒满 256 个值」时收一个字符（`osd.js:227` 的判据）。
      if (consumed == _valuesPerChar) {
        glyphs.add(current);
        rawList.add(rawChar);
        current = Uint8List(pixelsPerChar);
        rawChar = Uint8List(mcmBytesPerChar);
        consumed = 0;
      }
    }

    // 尾部不足一个字符的残行丢弃（官方会 push 最后一个不完整字符，这里不学）。
    return glyphs.isEmpty ? null : InavOsdFont._(glyphs, rawList);
  }

  /// 该像素是否点亮（`COLORS` 的 `2`）。
  static bool isWhite(int v) => v == 2;

  /// 该像素是否画黑底（`COLORS` 的 `0`；OSD 预览是黑底，故退化为「不画」）。
  static bool isBlack(int v) => v == 0;
}
