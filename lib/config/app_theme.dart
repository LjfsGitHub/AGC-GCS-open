import 'package:flutter/material.dart';
import 'dart:ui';

import '../theme/agc_tokens.dart';
import '../widgets/agc/agc_backdrop_transitions.dart';

@immutable
class FrostedGlassTheme extends ThemeExtension<FrostedGlassTheme> {
  // 与 ThemeProvider 的范围保持一致
  static const double minStrength = 0.30;
  static const double maxStrength = 0.70;
  static const double defaultStrength = 0.70;

  final double blurSigma;

  /// 模糊后提升饱和度（1.0 = 不处理）。
  ///
  /// 这是"像不像原生 Liquid Glass"的分水岭：只做白雾不做饱和，
  /// 出来的就是 2018 年的 glassmorphism。暗色 1.6 / 浅色 1.35。
  final double saturation;

  /// 大面板（主菜单/设置等）毛玻璃底色
  final Color panelBackground;
  final Color panelBorder;

  /// 小控件（按钮/工具栏）毛玻璃底色
  final Color controlBackground;

  /// 文本与图标
  final Color textPrimary;
  final Color textSecondary;
  final Color iconColor;
  final Color iconBackground;

  /// 分割线/弱描边
  final Color dividerColor;

  /// 任务规划等“透明黑按钮背景”替换色
  final Color buttonBackground;

  /// 低性能模式：无 BackdropFilter，面板为实色以降低 GPU overdraw
  final bool lowPerformanceMode;

  /// 顶部高光渐变的起点色（向下渐隐到透明）。
  ///
  /// 玻璃"切面"的一半靠它：暗色用 white 10%，浅色必须更亮更窄，
  /// 因为白叠白几乎不可见。
  final Color topHighlight;

  /// 上边缘 1pt 内描边——玻璃最亮的刀口
  final Color innerStrokeTop;

  /// 下边缘 1pt 内描边——薄片的厚度感
  final Color innerStrokeBottom;

  /// 外描边 1pt。暗色用白、浅色必须用黑，浅色白描边等于没有。
  final Color outerStroke;

  /// 外投影。贴边的浮层（抽屉、标签栏）传空，不要投影。
  final List<BoxShadow> shadow;

  const FrostedGlassTheme({
    required this.blurSigma,
    required this.panelBackground,
    required this.panelBorder,
    required this.controlBackground,
    required this.textPrimary,
    required this.textSecondary,
    required this.iconColor,
    required this.iconBackground,
    required this.dividerColor,
    required this.buttonBackground,
    this.lowPerformanceMode = false,
    this.saturation = 1.0,
    this.topHighlight = const Color(0x14FFFFFF),
    this.innerStrokeTop = const Color(0x33FFFFFF),
    this.innerStrokeBottom = const Color(0x0AFFFFFF),
    this.outerStroke = const Color(0x1FFFFFFF),
    this.shadow = const <BoxShadow>[],
  });

  static double _clampStrength(double strength) {
    return strength.clamp(minStrength, maxStrength).toDouble();
  }

  static double _t(double strength) {
    final s = _clampStrength(strength);
    return ((s - minStrength) / (maxStrength - minStrength)).clamp(0.0, 1.0);
  }

  /// 根据“玻璃强度”生成暗色毛玻璃主题（避免叠加后出现实心黑块）
  static FrostedGlassTheme darkForStrength(double strength) {
    final t = _t(strength);

    // 透明度：强度越大越“实”。上限压到 0.50 —— 超过这个值玻璃就退化成实色块，
    // 背景光晕也会被彻底盖住。
    final panelOpacity = lerpDouble(0.34, 0.50, t) ?? 0.44;
    final controlOpacity = lerpDouble(0.18, 0.36, t) ?? 0.28;
    final buttonOpacity = lerpDouble(0.20, 0.35, t) ?? 0.30;

    // 模糊不再跟强度联动：σ 小于 20 时无论怎么调都只是“半透明色块”。
    // 苹果那层实际是 30~40 逻辑像素的高斯模糊，Flutter 侧对应 σ 24。
    const blur = 24.0;

    return FrostedGlassTheme(
      blurSigma: blur,
      saturation: 1.6,
      // Space 色相（偏蓝深空）覆盖面板，与全应用扁平面板统一。
      panelBackground:
          AgcSpaceColors.panel.withValues(alpha: panelOpacity),
      // 拆成内外两层描边：纯白 1px 全周是“线框”，不是玻璃刀口。
      panelBorder: const Color(0x1FFFFFFF),
      outerStroke: const Color(0x1FFFFFFF),
      innerStrokeTop: const Color(0x38FFFFFF),
      innerStrokeBottom: const Color(0x0BFFFFFF),
      topHighlight: const Color(0x1AFFFFFF),
      shadow: const <BoxShadow>[
        BoxShadow(
          color: Color(0x99000000),
          blurRadius: 32,
          spreadRadius: -10,
          offset: Offset(0, 14),
        ),
        BoxShadow(
          color: Color(0x40000000),
          blurRadius: 6,
          offset: Offset(0, 2),
        ),
      ],
      controlBackground:
          AgcSpaceColors.carbon.withValues(alpha: controlOpacity),
      textPrimary: AgcSpaceColors.textPrimary,
      textSecondary: AgcSpaceColors.textSecondary,
      iconColor: AgcSpaceColors.textPrimary,
      iconBackground: const Color(0x1AFFFFFF),
      dividerColor: const Color(0x3DFFFFFF), // white24
      buttonBackground:
          AgcSpaceColors.voidBlack.withValues(alpha: buttonOpacity),
      lowPerformanceMode: false,
    );
  }

  /// 浅色主题一般不需要太强“玻璃强度”调节；保留轻微变化以便统一体验
  static FrostedGlassTheme lightForStrength(double strength) {
    final t = _t(strength);

    // 浅色底下本来就是白，染色必须更“实”才立得住面板；
    // 但上限压到 0.74，太高就变成一块纯白卡，玻璃感全丢。
    final panelOpacity = lerpDouble(0.58, 0.74, t) ?? 0.66;
    final controlOpacity = lerpDouble(0.05, 0.12, t) ?? 0.08;
    final buttonOpacity = lerpDouble(0.20, 0.35, t) ?? 0.30;

    // 浅底亮，糊过头会摊成一片灰，比暗色低一档。
    const blur = 20.0;

    return FrostedGlassTheme(
      blurSigma: blur,
      // 白底过饱和会把背景染成脏色，1.35 足够拉开色彩。
      saturation: 1.35,
      panelBackground: const Color(0xFFFFFFFF)
          .withValues(alpha: panelOpacity),
      // 浅色用白描边等于没有，必须用冷灰黑线来切断边界。
      panelBorder: const Color(0x0F102030),
      outerStroke: const Color(0x0F102030),
      innerStrokeTop: const Color(0xFFFFFFFF),
      innerStrokeBottom: const Color(0x0D000000),
      topHighlight: const Color(0x8CFFFFFF),
      shadow: const <BoxShadow>[
        BoxShadow(
          color: Color(0x42102030),
          blurRadius: 30,
          spreadRadius: -12,
          offset: Offset(0, 14),
        ),
        BoxShadow(
          color: Color(0x0F102030),
          blurRadius: 6,
          offset: Offset(0, 2),
        ),
      ],
      controlBackground:
          const Color(0xFF000000).withValues(alpha: controlOpacity),
      textPrimary: const Color(0xFF1A1A1A),
      textSecondary: const Color(0xFF666666),
      iconColor: const Color(0xFF1A1A1A),
      iconBackground: const Color(0x0F000000), // black 0.06
      dividerColor: const Color(0x1F000000), // black12
      buttonBackground:
          const Color(0xFFFFFFFF).withValues(alpha: buttonOpacity),
      lowPerformanceMode: false,
    );
  }

  static const FrostedGlassTheme dark = FrostedGlassTheme(
    blurSigma: 24,
    saturation: 1.6,
    // Space 偏蓝深空面板（#111A24，约 55% 不透明）
    panelBackground: Color(0x8C111A24),
    panelBorder: Color(0x1FFFFFFF),
    outerStroke: Color(0x1FFFFFFF),
    innerStrokeTop: Color(0x38FFFFFF),
    innerStrokeBottom: Color(0x0BFFFFFF),
    topHighlight: Color(0x1AFFFFFF),
    shadow: <BoxShadow>[
      BoxShadow(
        color: Color(0x99000000),
        blurRadius: 32,
        spreadRadius: -10,
        offset: Offset(0, 14),
      ),
    ],
    // 内层控件用 carbon（#0D141D）更透明一点，避免叠加后过黑
    controlBackground: Color(0x4D0D141D), // 0.30 opacity
    textPrimary: Color(0xFFF2F7FA),
    textSecondary: Color(0xFFA7B4C2),
    iconColor: Color(0xFFF2F7FA),
    iconBackground: Color(0x1AFFFFFF),
    dividerColor: Color(0x3DFFFFFF), // white24
    buttonBackground: Color(0x4D05070B), // voidBlack 0.3
    lowPerformanceMode: false,
  );

  static const FrostedGlassTheme light = FrostedGlassTheme(
    blurSigma: 20,
    saturation: 1.35,
    panelBackground: Color(0xB3FFFFFF), // 0.70 opacity
    panelBorder: Color(0x0F102030),
    outerStroke: Color(0x0F102030),
    innerStrokeTop: Color(0xFFFFFFFF),
    innerStrokeBottom: Color(0x0D000000),
    topHighlight: Color(0x8CFFFFFF),
    shadow: <BoxShadow>[
      BoxShadow(
        color: Color(0x42102030),
        blurRadius: 30,
        spreadRadius: -12,
        offset: Offset(0, 14),
      ),
    ],
    controlBackground: Color(0x14000000), // black 0.08
    textPrimary: Color(0xFF1A1A1A),
    textSecondary: Color(0xFF666666),
    iconColor: Color(0xFF1A1A1A),
    iconBackground: Color(0x0F000000), // black 0.06
    dividerColor: Color(0x1F000000), // black12
    buttonBackground: Color(0x4DFFFFFF), // white 0.3
    lowPerformanceMode: false,
  );

  static FrostedGlassTheme of(BuildContext context) {
    return Theme.of(context).extension<FrostedGlassTheme>() ??
        (Theme.of(context).brightness == Brightness.dark
            ? FrostedGlassTheme.dark
            : FrostedGlassTheme.light);
  }

  @override
  FrostedGlassTheme copyWith({
    double? blurSigma,
    double? saturation,
    Color? panelBackground,
    Color? panelBorder,
    Color? controlBackground,
    Color? textPrimary,
    Color? textSecondary,
    Color? iconColor,
    Color? iconBackground,
    Color? dividerColor,
    Color? buttonBackground,
    bool? lowPerformanceMode,
    Color? topHighlight,
    Color? innerStrokeTop,
    Color? innerStrokeBottom,
    Color? outerStroke,
    List<BoxShadow>? shadow,
  }) {
    return FrostedGlassTheme(
      blurSigma: blurSigma ?? this.blurSigma,
      saturation: saturation ?? this.saturation,
      panelBackground: panelBackground ?? this.panelBackground,
      panelBorder: panelBorder ?? this.panelBorder,
      controlBackground: controlBackground ?? this.controlBackground,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      iconColor: iconColor ?? this.iconColor,
      iconBackground: iconBackground ?? this.iconBackground,
      dividerColor: dividerColor ?? this.dividerColor,
      buttonBackground: buttonBackground ?? this.buttonBackground,
      lowPerformanceMode: lowPerformanceMode ?? this.lowPerformanceMode,
      topHighlight: topHighlight ?? this.topHighlight,
      innerStrokeTop: innerStrokeTop ?? this.innerStrokeTop,
      innerStrokeBottom: innerStrokeBottom ?? this.innerStrokeBottom,
      outerStroke: outerStroke ?? this.outerStroke,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  FrostedGlassTheme lerp(ThemeExtension<FrostedGlassTheme>? other, double t) {
    if (other is! FrostedGlassTheme) return this;
    return FrostedGlassTheme(
      blurSigma: lerpDouble(blurSigma, other.blurSigma, t) ?? blurSigma,
      panelBackground: Color.lerp(panelBackground, other.panelBackground, t) ??
          panelBackground,
      panelBorder: Color.lerp(panelBorder, other.panelBorder, t) ?? panelBorder,
      controlBackground:
          Color.lerp(controlBackground, other.controlBackground, t) ??
              controlBackground,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      iconColor: Color.lerp(iconColor, other.iconColor, t) ?? iconColor,
      iconBackground:
          Color.lerp(iconBackground, other.iconBackground, t) ?? iconBackground,
      dividerColor:
          Color.lerp(dividerColor, other.dividerColor, t) ?? dividerColor,
      buttonBackground:
          Color.lerp(buttonBackground, other.buttonBackground, t) ??
              buttonBackground,
      lowPerformanceMode:
          t < 0.5 ? lowPerformanceMode : other.lowPerformanceMode,
      saturation: lerpDouble(saturation, other.saturation, t) ?? saturation,
      topHighlight: Color.lerp(topHighlight, other.topHighlight, t) ??
          topHighlight,
      innerStrokeTop: Color.lerp(innerStrokeTop, other.innerStrokeTop, t) ??
          innerStrokeTop,
      innerStrokeBottom:
          Color.lerp(innerStrokeBottom, other.innerStrokeBottom, t) ??
              innerStrokeBottom,
      outerStroke:
          Color.lerp(outerStroke, other.outerStroke, t) ?? outerStroke,
      // 投影列表长度不一致时无法逐项插值，直接切换：
      // 主题切换本身是瞬时的，这里不会产生可见跳变。
      shadow: t < 0.5 ? shadow : other.shadow,
    );
  }

  /// 毛玻璃面板上的输入框/下拉框：半透明底 + 细描边，避免主题默认实心白/黑块。
  InputDecoration fieldDecoration({
    required BuildContext context,
    String? labelText,
    String? hintText,
    String? suffixText,
    Widget? prefixIcon,
    bool isDense = true,
    EdgeInsetsGeometry? contentPadding,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: panelBorder.withValues(alpha: 0.45)),
    );
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      suffixText: suffixText,
      prefixIcon: prefixIcon,
      isDense: isDense,
      filled: true,
      fillColor: controlBackground,
      contentPadding: contentPadding,
      suffixStyle: TextStyle(color: textSecondary, fontSize: 12),
      labelStyle: TextStyle(color: textSecondary, fontSize: 12),
      hintStyle: TextStyle(color: textSecondary, fontSize: 12),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
    );
  }
}

class AppTheme {
  // 主色调
  static const Color primaryColor = AgcSpaceColors.electricBlue;
  static const Color secondaryColor = AgcSpaceColors.cyan;
  static const Color accentColor = AgcSpaceColors.cyan;

  /// 下拉框/弹出菜单在暗色模式下必须使用不透明背景（避免“透底”）
  static const Color darkDropdownMenuBackground = AgcSpaceColors.panelElevated;
  static const Color darkDropdownFieldBackground = AgcSpaceColors.carbon;
  static const Color lightDropdownMenuBackground = Color(0xFFFFFFFF);

  /// 下拉菜单弹出层底色（全不透明）。勿用 [FrostedGlassTheme.panelBackground] 等半透明色作 [DropdownButton.dropdownColor]。
  static Color dropdownMenuBackground(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkDropdownMenuBackground
        : lightDropdownMenuBackground;
  }

  // 背景色
  static const Color backgroundColor = AgcSpaceColors.voidBlack;
  static const Color surfaceColor = AgcSpaceColors.panel;

  // 文字颜色
  static const Color textPrimary = AgcSpaceColors.textPrimary;
  static const Color textSecondary = AgcSpaceColors.textSecondary;

  // 错误和成功颜色
  static const Color errorColor = AgcSpaceColors.dangerRed;
  static const Color successColor = AgcSpaceColors.missionGreen;
  static const Color warningColor = AgcSpaceColors.warningAmber;

  // 浅色主题
  static ThemeData lightTheme({
    double glassStrength = FrostedGlassTheme.defaultStrength,
    bool lowPerformanceMode = false,
  }) {
    // 一致的浅色（Daylight）Space 主题：浅冷灰背景 + 白面板 + 深字 + 浅毛玻璃。
    var glass = FrostedGlassTheme.lightForStrength(glassStrength);
    if (lowPerformanceMode) {
      glass = glass.copyWith(
        lowPerformanceMode: true,
        blurSigma: 0,
        panelBackground: lightDropdownMenuBackground,
        controlBackground: const Color(0xFFE8ECF1),
        buttonBackground: const Color(0xFFF0F3F6),
        iconBackground: const Color(0xFFE3E8EE),
      );
    }
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: Brightness.light,
    ).copyWith(
      primary: AgcDaylightColors.electricBlue,
      secondary: AgcDaylightColors.cyan,
      tertiary: AgcDaylightColors.missionGreen,
      surface: AgcDaylightColors.panel,
      surfaceContainerLowest: AgcDaylightColors.scaffold,
      surfaceContainerLow: AgcDaylightColors.carbon,
      surfaceContainer: AgcDaylightColors.panel,
      surfaceContainerHigh: AgcDaylightColors.panelElevated,
      surfaceContainerHighest: const Color(0xFFEDF1F5),
      onSurface: AgcDaylightColors.textPrimary,
      onSurfaceVariant: AgcDaylightColors.textSecondary,
      outline: AgcDaylightColors.lineStrong,
      outlineVariant: AgcDaylightColors.line,
      error: AgcDaylightColors.dangerRed,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: <ThemeExtension<dynamic>>[
        glass,
      ],
      brightness: Brightness.light,
      // 透明：让 MaterialApp 那一层的光斑透上来，所有页面共用同一片背景
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: lightDropdownMenuBackground,
      // 转场底图：Flutter 的 ZoomPageTransitionsBuilder 默认把
      // colorScheme.surface 铺在「进来的页面」后面（浅色下就是纯白）。
      // 本工程页面是透明壳、背景来自 MaterialApp 那一层，
      // 于是进子页面会先闪一帧白再露出背景。这里把底图设为透明；
      // iOS/macOS 保留系统原生滑动（Cupertino 不画底图）。
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          // 全平台统一 Cupertino 滑动：它既不画转场底色、也不做页面快照，
          // 结构上就不会出现"闪一帧白"。也符合本工程 iOS 26 的整体气质。
          TargetPlatform.android: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.fuchsia: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.windows: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.linux: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.iOS: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.macOS: AgcBackdropPageTransitionsBuilder(),
        },
      ),
      textTheme: _buildTextTheme(Brightness.light),
      appBarTheme: const AppBarTheme(
        elevation: 0,
        centerTitle: true,
        backgroundColor: AgcDaylightColors.deepSpace,
        foregroundColor: AgcDaylightColors.textPrimary,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
          }
          return const TextStyle(fontSize: 12);
        }),
        backgroundColor: AgcDaylightColors.deepSpace,
        indicatorColor: AgcDaylightColors.electricBlue.withValues(alpha: 0.14),
      ),
      listTileTheme: ListTileThemeData(
        minVerticalPadding: 8,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      // 全局卡片 = 玻璃基线：白霜底 + 亮边。
      // 页面壳已经铺了光斑背景，卡片直接透，不再用不透明 panel 盖住。
      cardTheme: CardThemeData(
        color: const Color(0x8AFFFFFF),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.9)),
        ),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: lightDropdownMenuBackground,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: AgcDaylightColors.panel,
          foregroundColor: AgcDaylightColors.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: const BorderSide(color: AgcDaylightColors.lineStrong),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        filled: true,
        fillColor: AgcDaylightColors.carbon,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }

  // 深色主题
  static ThemeData darkTheme({
    double glassStrength = FrostedGlassTheme.defaultStrength,
    bool lowPerformanceMode = false,
  }) {
    var glass = FrostedGlassTheme.darkForStrength(glassStrength);
    if (lowPerformanceMode) {
      glass = glass.copyWith(
        lowPerformanceMode: true,
        blurSigma: 0,
        panelBackground: darkDropdownMenuBackground,
        controlBackground: darkDropdownFieldBackground,
        buttonBackground: const Color(0xFF333333),
        iconBackground: const Color(0xFF3D3D3D),
      );
    }
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: Brightness.dark,
    ).copyWith(
      // 扁平实色 surface / outline，对齐设置稿（无毛玻璃）。
      primary: AgcSpaceColors.electricBlue,
      secondary: AgcSpaceColors.cyan,
      tertiary: AgcSpaceColors.missionGreen,
      surface: AgcColors.darkSurface,
      surfaceContainerLowest: AgcColors.darkScaffold,
      surfaceContainerLow: AgcColors.darkSurface,
      surfaceContainer: AgcColors.darkSurface,
      surfaceContainerHigh: AgcColors.darkSurfaceAlt,
      surfaceContainerHighest: AgcColors.darkSurfaceAlt,
      onSurface: AgcColors.darkOnSurface,
      onSurfaceVariant: AgcColors.darkOnSurfaceMuted,
      outlineVariant: AgcColors.darkOutline,
      outline: AgcSpaceColors.lineStrong,
      error: AgcSpaceColors.dangerRed,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: <ThemeExtension<dynamic>>[
        glass,
      ],
      scaffoldBackgroundColor: Colors.transparent,
      // 让 DropdownButton / PopupMenuButton 等弹出层底色不透明
      canvasColor: darkDropdownMenuBackground,
      // 全平台统一 Cupertino 滑动：它既不画转场底色、也不做页面快照，
      // 结构上就不会出现"闪一帧白"。也符合本工程 iOS 26 的整体气质。
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.fuchsia: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.windows: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.linux: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.iOS: AgcBackdropPageTransitionsBuilder(),
          TargetPlatform.macOS: AgcBackdropPageTransitionsBuilder(),
        },
      ),
      textTheme: _buildTextTheme(Brightness.dark),
      appBarTheme: const AppBarTheme(
        elevation: 0,
        centerTitle: true,
        backgroundColor: AgcSpaceColors.deepSpace,
        foregroundColor: AgcSpaceColors.textPrimary,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
          }
          return const TextStyle(fontSize: 12);
        }),
        backgroundColor: AgcSpaceColors.deepSpace,
        indicatorColor: primaryColor.withValues(alpha: 0.16),
      ),
      listTileTheme: ListTileThemeData(
        minVerticalPadding: 8,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white.withValues(alpha: 0.10),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.13)),
        ),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: darkDropdownMenuBackground,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: AgcSpaceColors.panelElevated,
          foregroundColor: AgcSpaceColors.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: const BorderSide(color: AgcSpaceColors.lineStrong),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        filled: true,
        fillColor: darkDropdownFieldBackground,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }

  static TextTheme _buildTextTheme(Brightness brightness) {
    final base = brightness == Brightness.dark
        ? Typography.material2021(platform: TargetPlatform.android).white
        : Typography.material2021(platform: TargetPlatform.android).black;
    return base.copyWith(
      titleLarge: base.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.15,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.12,
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      bodySmall: base.bodySmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w400,
      ),
      labelLarge: base.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.18,
      ),
    );
  }
}
