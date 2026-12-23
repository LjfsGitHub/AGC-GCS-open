import 'package:flutter/material.dart';
import 'osd_font_renderer.dart';

/// OSD文本Widget（显示符号字符+示例数据，参考Mission Planner的DoGetCaption方法）
class OsdTextWidget extends StatelessWidget {
  final String itemKey;
  final double? cellWidth;
  final double? cellHeight;

  /// 是否优先用 INAV `.mcm` 字库。ArduPilot OSD 用的是 Mission Planner
  /// 字符码（见本文件 `symbolToCharCode`），必须传 false 改用 clarity.png，
  /// 否则 `0x9A/0xA8/...` 会被画成 INAV 字库里的 `mph/7.0/...`（看起来像乱码）。
  final bool useMcmFont;

  const OsdTextWidget({
    super.key,
    required this.itemKey,
    this.cellWidth,
    this.cellHeight,
    this.useMcmFont = true,
  });

  double get _glyphWidth {
    if (cellWidth == null || cellHeight == null) return 12.0;
    final scaleW = cellWidth! / OsdFontRenderer.fontCharWidth;
    final scaleH = cellHeight! / OsdFontRenderer.fontCharHeight;
    return OsdFontRenderer.fontCharWidth * (scaleW < scaleH ? scaleW : scaleH);
  }

  double get _spaceWidth => _glyphWidth * 0.5;

  TextStyle get _textStyle => TextStyle(
        color: Colors.white,
        fontSize: _glyphWidth,
        fontFamily: 'monospace',
      );

  @override
  Widget build(BuildContext context) {
    // 根据MP的DoGetCaption方法，构建显示文本
    switch (itemKey) {
      case 'ASPEED':
        return _buildTextWithSymbols(['SYM_ASPD', '10', 'SYM_MS']);
      case 'ESCRPM':
        return _buildTextWithSymbols(['10', 'SYM_KILO', 'SYM_RPM']);
      case 'HDOP':
        return _buildTextWithSymbols(['SYM_HDOP_L', 'SYM_HDOP_R', '10.2']);
      case 'ALTITUDE':
        return _buildTextWithSymbols(['11', 'SYM_ALT_M']);
      case 'BAT_VOLT':
      case 'BAT2_VLT':
      case 'RESTVOLT':
        return _buildTextWithSymbols(['SYM_BATT_FULL+1', '11.8', 'SYM_VOLT']);
      case 'RSSI':
        return _buildTextWithSymbols(['SYM_RSSI', '93']);
      case 'CURRENT':
      case 'CURRENT2':
      case 'ESCAMPS':
        return _buildTextWithSymbols(['8.3', 'SYM_AMP']);
      case 'FLTMODE':
        return _buildTextWithSymbols(['STAB', 'SYM_DISARMED']);
      case 'SATS':
        return _buildTextWithSymbols(['SYM_SAT_L', 'SYM_SAT_R', '13']);
      case 'BATUSED':
      case 'BAT2USED':
        return _buildTextWithSymbols(['125', 'SYM_MAH']);
      case 'HOME':
        return _buildTextWithSymbols(
            ['SYM_HOME', 'SYM_ARROW_START', ' 101', 'SYM_M']);
      case 'GSPEED':
        return _buildTextWithSymbols(
            ['SYM_GSPD', 'SYM_ARROW_START', ' 17', 'SYM_KMH']);
      case 'PITCH':
        return _buildTextWithSymbols(['SYM_PTCHDWN', ' 10', 'SYM_DEGR']);
      case 'ROLL':
        return _buildTextWithSymbols(['SYM_ROLLL', '  3', 'SYM_DEGR']);
      case 'VSPEED':
        return _buildTextWithSymbols(['SYM_UP', ' 0', 'SYM_MS']);
      case 'THROTTLE':
        return _buildTextWithSymbols(['0', 'SYM_PCNT']);
      case 'HEADING':
        return _buildTextWithSymbols(['32', 'SYM_DEGR']);
      case 'LINK_Q':
        return _buildTextWithSymbols(['99', 'SYM_LQ']);
      case 'RNGF':
        return _buildTextWithSymbols(['SYM_RNGFD', ' 1.23', 'SYM_M']);
      case 'FENCE':
        return _buildTextWithSymbols(['SYM_FENCE_ENABLED']);
      case 'AVGCELLV':
      case 'CELLVOLT':
        return _buildTextWithSymbols(['SYM_BATT_FULL+1', '3.85', 'SYM_VOLT']);
      case 'VTX_PWR':
        return _buildTextWithSymbols(['25', 'SYM_MW']);
      case 'CLK':
        return _buildTextWithSymbols(['SYM_CLK', '12:00']);
      case 'ASPD1':
      case 'ASPD2':
        return _buildTextWithSymbols(['SYM_ASPD', '10', 'SYM_MS']);
      case 'ATEMP':
      case 'BTEMP':
      case 'TEMP':
      case 'ESCTEMP':
        return _buildTextWithSymbols(['25', 'SYM_DEGREES_C']);
      case 'EFF':
        return _buildTextWithSymbols(['SYM_EFF', '100', 'SYM_MAH']);
      case 'CLIMBEFF':
        return _buildTextWithSymbols(['SYM_PTCHUP', 'SYM_EFF', '2.1', 'SYM_M']);
      case 'FLTIME':
        return _buildTextWithSymbols(['SYM_FLY', '03:00']);
      case 'DIST':
        return _buildTextWithSymbols(['SYM_DIST']);
      case 'XTRACK':
        return _buildTextWithSymbols(['SYM_XERR']);
      case 'GPSLONG':
        return _buildTextWithSymbols(['SYM_GPS_LONG', '  30.5003901']);
      case 'GPSLAT':
        return _buildTextWithSymbols(['SYM_GPS_LAT', '  50.3534305']);
      case 'RPM':
        return _buildTextWithSymbols(['10', 'SYM_KILO', 'SYM_RPM']);
      case 'ACRVOLT':
        return _buildTextWithSymbols(['SYM_BATT_FULL+1', '11.8', 'SYM_VOLT']);
      case 'STATS':
        return _buildTextWithSymbols(['SYM_EFF', '100', 'SYM_MAH']);
      case 'HORIZON':
        // 水平仪：使用多个字符绘制水平线
        // 参考MP: xOffset=4, h = SYM_AH_H_START + 4 = 0x84
        // {h}{h}{h}{SYM_AH_CENTER_LINE_LEFT}{SYM_AH_CENTER}{SYM_AH_CENTER_LINE_RIGHT}{h}{h}{h}
        return _buildTextWithSymbols([
          'CHAR_0x84', // h = SYM_AH_H_START + 4
          'CHAR_0x84',
          'CHAR_0x84',
          'SYM_AH_CENTER_LINE_LEFT',
          'SYM_AH_CENTER',
          'SYM_AH_CENTER_LINE_RIGHT',
          'CHAR_0x84',
          'CHAR_0x84',
          'CHAR_0x84',
        ]);
      case 'COMPASS':
        // 罗盘：使用多个字符绘制罗盘方向
        // 参考MP: xOffset=4
        // SYM_HEADING_N + SYM_HEADING_LINE + SYM_HEADING_DIVIDED_LINE + SYM_HEADING_LINE +
        // SYM_HEADING_E + SYM_HEADING_LINE + SYM_HEADING_DIVIDED_LINE + SYM_HEADING_LINE + SYM_HEADING_S
        return _buildTextWithSymbols([
          'SYM_HEADING_N',
          'SYM_HEADING_LINE',
          'SYM_HEADING_DIVIDED_LINE',
          'SYM_HEADING_LINE',
          'SYM_HEADING_E',
          'SYM_HEADING_LINE',
          'SYM_HEADING_DIVIDED_LINE',
          'SYM_HEADING_LINE',
          'SYM_HEADING_S',
        ]);
      case 'CRSSHAIR':
        // 十字准星：使用字符绘制十字线（参考MP可能使用类似的符号）
        // 如果没有专门的符号，可以用线条字符绘制
        return _buildTextWithSymbols(['SYM_AH_CENTER']); // 暂时使用中心点，后续可以扩展
      case 'SIDEBARS':
        // 侧边栏：左右各一个侧边栏符号
        // 参考MP: xOffset=-4, SYM_SIDEBAR_A + 空格 + SYM_SIDEBAR_A
        return _buildTextWithSymbols([
          'SYM_SIDEBAR_A',
          ' ',
          ' ',
          ' ',
          ' ',
          ' ',
          ' ',
          ' ',
          ' ',
          ' ',
          ' ',
          ' ',
          'SYM_SIDEBAR_A'
        ]);
      // 直升机特有OSD项
      case 'COLLECTIVE':
        // 总距：显示百分比，带总距符号（复用俯仰符号作为总距标识）
        return _buildTextWithSymbols(['SYM_PTCHUP', '50', 'SYM_PCNT']);
      case 'ROTOR_RPM':
        // 主旋翼转速：区别于电调转速，显示格式与RPM类似
        return _buildTextWithSymbols(['15', 'SYM_KILO', 'SYM_RPM']);
      case 'TAIL_RPM':
        // 尾桨转速：通常比主旋翼低
        return _buildTextWithSymbols(['2.5', 'SYM_KILO', 'SYM_RPM']);
      default:
        return Text(
          itemKey,
          style: _textStyle,
        );
    }
  }

  /// 构建包含符号字符的文本
  Widget _buildTextWithSymbols(List<String> parts) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: parts.map((part) {
        // 处理CHAR_0xXX格式（直接使用字符码）
        if (part.startsWith('CHAR_0x')) {
          final hexStr = part.substring(7);
          final charCode = int.parse(hexStr, radix: 16);
          return OsdFontRenderer.buildCharWidget(charCode, _glyphWidth,
              preferMcm: useMcmFont);
        }

        // 处理空格字符
        if (part == ' ') {
          return SizedBox(width: _spaceWidth);
        }

        // 检查是否是符号字符
        if (part.startsWith('SYM_')) {
          // 处理特殊符号（如SYM_BATT_FULL+1）
          if (part.contains('+')) {
            // SYM_BATT_FULL+1 表示电池图标，使用BAT_VOLT的图标
            return OsdFontRenderer.buildSymbol('BAT_VOLT',
                size: _glyphWidth, preferMcm: useMcmFont);
          }

          // 映射符号名称到字符码（直接使用字符码，避免重复）
          final symbolToCharCode = {
            'SYM_ASPD': 0xE1,
            'SYM_MS': 0x9F,
            'SYM_KILO': 0x4B,
            'SYM_RPM': 0xE0,
            'SYM_HDOP_L': 0xBD,
            'SYM_HDOP_R': 0xBE,
            'SYM_ALT_M': 0xB1,
            'SYM_BATT_FULL': 0x90,
            'SYM_VOLT': 0x06,
            'SYM_RSSI': 0x01,
            'SYM_AMP': 0x9A,
            'SYM_DISARMED': 0xE9,
            'SYM_SAT_L': 0x1E,
            'SYM_SAT_R': 0x1F,
            'SYM_MAH': 0x07,
            'SYM_HOME': 0xBF,
            'SYM_ARROW_START': 0x60,
            'SYM_M': 0xB9,
            'SYM_GSPD': 0xE2,
            'SYM_KMH': 0xA1,
            'SYM_PTCHDWN': 0xED,
            'SYM_DEGR': 0xA8,
            'SYM_ROLLL': 0xEB,
            'SYM_UP': 0xA3,
            'SYM_PCNT': 0x25,
            'SYM_LQ': 0xF8,
            'SYM_RNGFD': 0xF7,
            'SYM_FENCE_ENABLED': 0xF5,
            'SYM_MW': 0xF4,
            'SYM_CLK': 0xBC,
            'SYM_DEGREES_C': 0x0E,
            'SYM_EFF': 0xF2,
            'SYM_PTCHUP': 0xEC,
            'SYM_FLY': 0x9C,
            'SYM_DIST': 0x22,
            'SYM_XERR': 0xEE,
            'SYM_GPS_LONG': 0xA7,
            'SYM_GPS_LAT': 0xA6,
            // 水平仪相关符号
            'SYM_AH_CENTER_LINE_LEFT': 0x26,
            'SYM_AH_CENTER': 0x7E,
            'SYM_AH_CENTER_LINE_RIGHT': 0x27,
            // 罗盘相关符号
            'SYM_HEADING_N': 0x18,
            'SYM_HEADING_S': 0x19,
            'SYM_HEADING_E': 0x1A,
            'SYM_HEADING_W': 0x1B,
            'SYM_HEADING_DIVIDED_LINE': 0x1C,
            'SYM_HEADING_LINE': 0x1D,
            // 侧边栏符号
            'SYM_SIDEBAR_A': 0x13,
          };

          // 处理CHAR_0xXX格式（直接使用字符码）
          if (part.startsWith('CHAR_0x')) {
            final hexStr = part.substring(7);
            final charCode = int.parse(hexStr, radix: 16);
            return OsdFontRenderer.buildCharWidget(charCode, _glyphWidth,
                preferMcm: useMcmFont);
          }

          final charCode = symbolToCharCode[part];
          if (charCode != null) {
            return OsdFontRenderer.buildCharWidget(charCode, _glyphWidth,
                preferMcm: useMcmFont);
          }

          // 如果找不到对应的itemKey，返回文本
          return Text(
            part,
            style: _textStyle,
          );
        } else {
          // 普通文本
          return Text(
            part,
            style: _textStyle,
          );
        }
      }).toList(),
    );
  }
}
