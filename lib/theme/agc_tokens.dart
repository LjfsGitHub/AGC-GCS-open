import 'package:flutter/material.dart';

/// AGC 设计 Token：间距、圆角、字体、功能分类色、语义状态色。
class AgcSpacing {
  AgcSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

class AgcRadius {
  AgcRadius._();

  /// 最小圆角：行内标签、徽标、1~2px 高的细条。
  static const double xs = 4;

  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  /// 卡片。14 / 16 / 18 三档在屏幕上肉眼不可分辨，合并为 16（同 lg）。
  static const double card = 16;
  static const double badge = 10;
  static const double pill = 999;

  /// 行式设备卡内的图标块 / 小缩略图。
  static const double tile = 12;

  /// 保留给引用方，值与 [lg] 相同 —— 18 与 16 视觉无差，不再单独存在。
  static const double cardLg = 16;

  /// 弹层 / 面板外壳。
  static const double sheet = 26;
}

/// AGC Space Mission Control 色彩体系。
class AgcSpaceColors {
  AgcSpaceColors._();

  static const Color voidBlack = Color(0xFF05070B);
  static const Color deepSpace = Color(0xFF080D14);
  static const Color carbon = Color(0xFF0D141D);
  static const Color panel = Color(0xFF111A24);
  static const Color panelElevated = Color(0xFF172331);
  static const Color panelGlass = Color(0xD9111A24);
  static const Color line = Color(0xFF263544);
  static const Color lineStrong = Color(0xFF3B5268);

  static const Color textPrimary = Color(0xFFF2F7FA);
  static const Color textSecondary = Color(0xFFA7B4C2);
  // 提亮到 5.73:1（原 #677688 只有 4.34）
  static const Color textTertiary = Color(0xFF7A8AA0);

  static const Color electricBlue = Color(0xFF3AA7FF);
  static const Color cyan = Color(0xFF00E5FF);
  static const Color missionGreen = Color(0xFF63F29A);
  static const Color warningAmber = Color(0xFFFFB84D);
  static const Color dangerRed = Color(0xFFFF4D5E);

  static const Color orbitalPurple = Color(0xFF8D7DFF);
  static const Color telemetryPink = Color(0xFFFF5FA2);
}

/// AGC 浅色（Daylight）控制台调色板：浅冷灰背景、白面板、深字。
/// 强调色沿用 AgcSpaceColors，但部分在白底上需更深以保证对比度。
class AgcDaylightColors {
  AgcDaylightColors._();

  static const Color scaffold = Color(0xFFEEF1F5);
  static const Color deepSpace = Color(0xFFFFFFFF);
  static const Color carbon = Color(0xFFF3F5F8);
  static const Color panel = Color(0xFFFFFFFF);
  static const Color panelElevated = Color(0xFFFFFFFF);
  static const Color panelGlass = Color(0xF2FFFFFF);
  static const Color line = Color(0xFFDCE1E7);
  static const Color lineStrong = Color(0xFFC2CAD3);

  static const Color textPrimary = Color(0xFF0F1722);
  static const Color textSecondary = Color(0xFF55606C);
  // 提亮到 5.08:1（原 #8A95A1 只有 2.69，正文级 WCAG AA 要 4.5）
  static const Color textTertiary = Color(0xFF5C6774);

  // 白底上对比度更高的强调色变体。
  static const Color electricBlue = Color(0xFF1573D6);
  static const Color cyan = Color(0xFF0E8FA8);
  static const Color missionGreen = Color(0xFF1E9E5A);
  static const Color warningAmber = Color(0xFFC97A0E);
  static const Color dangerRed = Color(0xFFE03048);
}

/// 品牌重色块的唯一来源（首屏主卡 / 主 CTA）。
///
/// 之前这段渐变直接写在 `mobile_hub_screen.dart` 里，同时 `agc_hero_card.dart`
/// 还留着 Material Blue（#1E88E5→#1565C0）当默认值 —— 一个 App 里出现三套品牌蓝，
/// 主卡和按钮并置时能看出「不是同一个品牌的蓝」。
///
/// 两端色对白字的实测对比度：亮端 5.64:1、暗端 5.26:1，均过 AA 正文级（4.5:1）。
/// **不要**换成 electricBlue(4.71) → cyan(3.81)：右半段会跌破 4.5，
/// 副标题与眉栏在卡片右侧会读不清。
class AgcBrand {
  AgcBrand._();

  static const List<Color> heroLight = <Color>[
    Color(0xFF1A66C2),
    Color(0xFF0B7595),
  ];

  static const List<Color> heroDark = <Color>[
    Color(0xFF164C8F),
    Color(0xFF0A6276),
  ];

  /// 主卡 CTA：白底胶囊上的品牌深蓝，对白 7.71:1。
  static const Color ctaInk = Color(0xFF10529E);
}

/// 主题感知 surface 取色：根据当前 brightness 返回深色或浅色 Space 值。
/// 供少数硬编码 AgcSpaceColors 的组件（页面壳/磁贴/Hero/Hub）使用，
/// 使其随明暗主题切换；多数组件仍优先读取 Theme.colorScheme。
class AgcSurface {
  AgcSurface._();

  static bool _light(BuildContext c) =>
      Theme.of(c).brightness == Brightness.light;

  static Color scaffold(BuildContext c) =>
      _light(c) ? AgcDaylightColors.scaffold : AgcSpaceColors.voidBlack;
  static Color deepSpace(BuildContext c) =>
      _light(c) ? AgcDaylightColors.deepSpace : AgcSpaceColors.deepSpace;
  static Color carbon(BuildContext c) =>
      _light(c) ? AgcDaylightColors.carbon : AgcSpaceColors.carbon;
  static Color panel(BuildContext c) =>
      _light(c) ? AgcDaylightColors.panel : AgcSpaceColors.panel;
  static Color panelElevated(BuildContext c) =>
      _light(c) ? AgcDaylightColors.panelElevated : AgcSpaceColors.panelElevated;
  static Color line(BuildContext c) =>
      _light(c) ? AgcDaylightColors.line : AgcSpaceColors.line;
  static Color lineStrong(BuildContext c) =>
      _light(c) ? AgcDaylightColors.lineStrong : AgcSpaceColors.lineStrong;
  static Color textPrimary(BuildContext c) =>
      _light(c) ? AgcDaylightColors.textPrimary : AgcSpaceColors.textPrimary;
  static Color textSecondary(BuildContext c) =>
      _light(c) ? AgcDaylightColors.textSecondary : AgcSpaceColors.textSecondary;
  static Color textTertiary(BuildContext c) =>
      _light(c) ? AgcDaylightColors.textTertiary : AgcSpaceColors.textTertiary;
  static Color accent(BuildContext c) =>
      _light(c) ? AgcDaylightColors.electricBlue : AgcSpaceColors.electricBlue;
  static Color cyan(BuildContext c) =>
      _light(c) ? AgcDaylightColors.cyan : AgcSpaceColors.cyan;

  /// PID / 快速设置等区域卡片装饰（随明暗主题切换）。
  /// 飞控设置各页的分区卡。
  ///
  /// 原来是不透明白底 + 1.5px 强调色边框 + 实心投影，与首页/设置页的玻璃卡
  /// 完全是两套材质 —— 升级固件那种"整页大白块套灰块"就是这么来的。
  /// 现在统一走 agcGlassCard：同款渐变、1px 发丝边、同一投影。
  static BoxDecoration sectionCard(
    BuildContext c, {
    double radius = AgcRadius.lg,
  }) {
    // 飞控设置这一族原来铺实色 panel（浅色即整页白）。
    // 统一走玻璃卡；真正让它发白的是外面那层 AgcFlatPanel，
    // 已在 firmware_update_settings 里去掉。
    return agcGlassCard(c, radius: radius);
  }

  /// 飞控设置内参数行卡片装饰。
  static BoxDecoration inputCard(
    BuildContext c, {
    double radius = 10,
  }) {
    final isLight = _light(c);
    return BoxDecoration(
      // 输入框原来填 panel（浅色即纯白）：压在玻璃卡上是一块块白补丁。
      // 改成比卡片略亮的半透明白，既保留"可输入"的层次，又不发死白。
      color: isLight
          ? Colors.white.withValues(alpha: 0.55)
          : Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: isLight
            ? const Color(0x1A102030)
            : Colors.white.withValues(alpha: 0.18),
        width: 1,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isLight ? 0.04 : 0.1),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ],
    );
  }
}

class AgcElevation {
  AgcElevation._();

  static const double panel = 0;
  static const double card = 1;
  static const double dialog = 2;
}

/// 字号 / 字重 scale（与 AppTheme.textTheme 对齐，供需要脱离 textTheme 的场景使用）。
class AgcType {
  AgcType._();

  static const double display = 28;
  static const double title = 20;
  static const double subtitle = 16;
  static const double body = 14;
  static const double label = 13;
  static const double caption = 11;

  /// 12 —— 列表副标题 / 密集信息的默认字号。
  /// 全库出现最多的一档。先固化成 Token，将来要把正文基准从 12 抬到 13/14 时，
  /// 改这一行就够，不必再动八百处调用。
  static const double bodySmall = 13;

  /// 10 —— 纯数字、单位、参数缩写。中文在 10 以下笔画会粘连，
  /// 新代码不要再往 9 / 8 走。
  static const double micro = 10;

  static const FontWeight regular = FontWeight.w400;
  static const FontWeight medium = FontWeight.w500;
  static const FontWeight semibold = FontWeight.w600;
  static const FontWeight bold = FontWeight.w700;
}

/// 功能模块固定强调色（Hub 磁贴 / 设置分组 / 行内图标）。
///
/// **分类色与状态色是两套东西，不能共用同一批色。**
/// 之前 flightControl 直接用 warningAmber、mission 直接用 missionGreen，
/// 于是「绿色」既可以是「地图缓存管理」的图标底色，又必须是「连接正常」的信号 ——
/// 真报警时就没有更强的颜色可用了。
///
/// 现在这六个色相**避开**红(350~15°)、黄(30~50°)、绿(95~160°) 三个状态区，
/// 只取 169~327° 的冷色区，状态语义交还给 [AgcStatus]。
///
/// 取值依据：分类色是常驻小面积（≤21px 笔画），必须同时活在浅色玻璃和深色面板上。
/// 旧值是按深色底选的，在浅色下最低只有 1.43:1（missionGreen），基本看不见；
/// 现在每个色对白底 ≥3.8:1、对深色面板 ≥3.4:1。
///
/// | 槽位 | 值 | 色相 | 对白 | 对 #111A24 |
/// |---|---|---|---|---|
/// | connection | #2A7BE0 | 213° | 4.19 | 4.18 |
/// | flightControl | #6A5AE0 | 247° | 5.06 | 3.47 |
/// | mission | #0C947C | 169° | 3.79 | 4.63 |
/// | video | #A15CE8 | 270° | 4.03 | 4.35 |
/// | data | #D14A94 | 327° | 4.10 | 4.28 |
/// | system | #5C8496 | 199° | 4.04 | 4.34 |
class AgcPalette {
  AgcPalette._();

  static const Color connection = Color(0xFF2A7BE0);
  static const Color flightControl = Color(0xFF6A5AE0);
  static const Color mission = Color(0xFF0C947C);
  static const Color video = Color(0xFFA15CE8);
  static const Color data = Color(0xFFD14A94);
  static const Color system = Color(0xFF5C8496);
  static const Color secondary = AgcSpaceColors.textTertiary;

  /// 「另一类能力」（AI 入口）用的色相。
  /// 与 [video] 同色，别名而不另写 hex —— 否则页面上会冒出第七个紫。
  static const Color ai = video;

  static const List<Color> hubTileColors = [
    connection,
    flightControl,
    mission,
    video,
    data,
    system,
  ];

  /// 各模块对应的渐变色（用于 Hub / 飞控分类宫格磁贴），从浅到深。
  /// 亮端与上面的分类色一致，暗端按同一色相压到 L≈16%，保证白字可读。
  static const List<List<Color>> hubTileGradients = [
    [connection, Color(0xFF0B2A52)], // connection
    [flightControl, Color(0xFF1E1852)], // flightControl
    [mission, Color(0xFF073A30)], // mission
    [video, Color(0xFF3A1A5C)], // video
    [data, Color(0xFF4E1638)], // data
    [system, Color(0xFF1C3038)], // system
  ];

  /// 根据强调色生成渐变（用于任意自定义磁贴）。
  ///
  /// 亮端就用 accent 本身，不做 +0.08 提亮：提亮后对比度会掉到 3:1 以下，
  /// 浅色主题里图标就发白了。
  static List<Color> gradientFor(Color accent) {
    final hsl = HSLColor.fromColor(accent);
    final darker = hsl
        .withLightness((hsl.lightness - 0.18).clamp(0.0, 1.0))
        .toColor();
    return [accent, darker];
  }

  static Color badgeBackground(Color accent) => accent.withValues(alpha: 0.12);

  static Color selectedBackground(BuildContext context) =>
      Theme.of(context).colorScheme.primary.withValues(alpha: 0.12);
}

/// 语义状态色：成功 / 警告 / 危险 / 信息 / 中性，以及连接态。
class AgcStatus {
  AgcStatus._();

  static const Color success = AgcSpaceColors.missionGreen;
  static const Color warning = AgcSpaceColors.warningAmber;
  static const Color danger = AgcSpaceColors.dangerRed;
  static const Color info = AgcSpaceColors.electricBlue;
  static const Color neutral = AgcSpaceColors.textTertiary;

  /// 连接态：已连接 = 绿，连接中 = 橙，未连接 = 灰。
  static Color connection({required bool connected, bool connecting = false}) {
    if (connected) return success;
    if (connecting) return warning;
    return neutral;
  }

  static Color background(Color base) => base.withValues(alpha: 0.16);
}

/// 深色扁平 surface token（对齐设置稿，无毛玻璃）。供 AGC 组件在需要脱离
/// colorScheme 时使用；多数组件仍优先读取 Theme.colorScheme。
class AgcColors {
  AgcColors._();

  static const Color darkScaffold = AgcSpaceColors.voidBlack;
  static const Color darkSurface = AgcSpaceColors.panel;
  static const Color darkSurfaceAlt = AgcSpaceColors.panelElevated;
  static const Color darkOutline = AgcSpaceColors.line;
  static const Color darkOnSurface = AgcSpaceColors.textPrimary;
  static const Color darkOnSurfaceMuted = AgcSpaceColors.textSecondary;
}

/// 卡片层级。
///
/// 全站卡片等重时，页面没有第二层 —— 用户扫视找不到「先看哪里」。
/// 厚玻璃留给主内容与可操作面（主卡、快捷格、磁贴），
/// 薄玻璃留给信息列表（教程、文档、最近使用），让它们退到背景里。
enum AgcCardTier {
  /// 厚：亮边 0.9 + 投影。
  primary,

  /// 薄：亮边 0.55、无投影、填充更透。
  quiet,
}

/// 统一玻璃卡底：白霜渐变 + 亮边 + 轻投影。
///
/// 首页主卡、教程卡、四格，以及工具/论坛/设置的卡片都用这一套——
/// 同屏出现两种材质，玻璃感会立刻崩。
/// 玻璃卡描边：明暗必须用不同的东西。
///
/// 深色下背景偏亮，描边要「反光」——白色微透明；
/// 浅色下背景也亮，白色描边等于没有边界，卡片会散成一片白，
/// 必须换成一条极轻的深色发丝边（10% 墨蓝）。
Color agcGlassEdge(BuildContext context) {
  final isLight = Theme.of(context).brightness == Brightness.light;
  return isLight
      ? const Color(0x1A102030)
      : Colors.white.withValues(alpha: 0.13);
}

BoxDecoration agcGlassCard(
  BuildContext context, {
  double radius = 16,
  AgcCardTier tier = AgcCardTier.primary,
  bool elevated = true,
}) {
  final isLight = Theme.of(context).brightness == Brightness.light;
  final quiet = tier == AgcCardTier.quiet;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    // 斜向（左上受光 → 右下背光），和首页主卡同一口径
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const <double>[0.0, 0.55, 1.0],
      colors: isLight
          // 浅色下原来 65% 白起，压在浅蓝光斑上仍然是一块白 ——
          // 用户看到的"大白块"就是这个。降到 50%/35%/28%，
          // 背景色才透得出来，同时深色文字对比反而更好。
          ? (quiet
              ? const <Color>[
                  Color(0x66FFFFFF),
                  Color(0x48FFFFFF),
                  Color(0x3CFFFFFF),
                ]
              : const <Color>[
                  // 实测：50% 白压在偏灰的背景上仍然是 237 的"白"。
                  // 再降一档到 35%/25%/20%，背景色相才真的透出来。
                  Color(0x5AFFFFFF),
                  Color(0x40FFFFFF),
                  Color(0x33FFFFFF),
                ])
          // 深色下用「黑色半透明」而不是白色：
          // 背景是明亮的高饱和渐变（实测 #0A5D6F），再用白 alpha 提亮，
          // 卡片就和背景同亮度，白字对比度掉到 1.9:1 —— 看久了费眼。
          // 压暗之后卡片比背景低一档，白字才有立足点。
          : (quiet
              ? const <Color>[
                  Color(0x26000000),
                  Color(0x1A000000),
                  Color(0x12000000),
                ]
              : const <Color>[
                  Color(0x38000000),
                  Color(0x2E000000),
                  Color(0x24000000),
                ]),
    ),
    border: Border.all(
      color: isLight
          ? (quiet
              ? const Color(0x12102030)
              : const Color(0x1A102030))
          : Colors.white.withValues(alpha: quiet ? 0.08 : 0.13),
    ),
    boxShadow: (elevated && !quiet)
        ? <BoxShadow>[
            BoxShadow(
              color: isLight
                  ? const Color(0x24102030)
                  : const Color(0x4D000000),
              blurRadius: 24,
              spreadRadius: -10,
              offset: const Offset(0, 10),
            ),
          ]
        : null,
  );
}

/// 玻璃卡片的平铺底色（Container/Material 不支持渐变时用这个）
Color agcGlassFill(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
        ? const Color(0x8AFFFFFF)
        : Colors.white.withValues(alpha: 0.10);
