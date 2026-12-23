import 'package:flutter/material.dart';

import 'inav_web_metrics.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 官方 INAV Configurator 的视觉密度基准。
///
/// 这里的数字不是"看起来差不多"，而是直接对着官方 CSS 取的：
///
/// | 官方定义 | 值 | 来源 |
/// |---|---|---|
/// | `body { font-size }` | 12px | `src/css/main.css:15` |
/// | `input { font-size }` | 11px | `src/css/main.css:2176` |
/// | `.gui_box_titlebar { height }` | 27px | `src/css/main.css:1538` |
/// | `.gui_box_titlebar { font-size }` | 13px | `src/css/main.css:1536` |
/// | `.gui_box { margin-bottom }` | 10px | `src/css/main.css:1497` |
/// | `.gui_box { border-radius }` | 4px | `src/css/main.css:1493` |
/// | `.spacer_box { padding }` | 10px | `src/css/main.css:1545` |
/// | `.cf_table td { padding-bottom }` | 5px | `src/css/main.css:1730` |
/// | `select { border-radius }` | 3px | `src/css/main.css:2222` |
///
/// 之前 INAV 页面沿用的是 AGC 的深色主题（body 14px、输入框 contentPadding
/// 12、按钮 48 最小高），落到 12px 的官方排版里就是整体大一圈、控件高一半。
/// 把内容区单独套一层本主题即可，顶栏/侧栏仍是深色，不受影响。
class InavWebTheme {
  const InavWebTheme._();

  // ---- 密度标尺（定义在 InavWebMetrics，这里只做转发，避免两处数字漂移）----

  static const double controlHeight = InavWebMetrics.controlHeight;
  static const Size buttonMinSize = InavWebMetrics.buttonMinSize;
  static const double sectionPadding = InavWebMetrics.sectionPadding;
  static const double titleBarHeight = InavWebMetrics.titleBarHeight;
  static const double sectionGap = InavWebMetrics.sectionGap;
  static const double fieldRowGap = InavWebMetrics.fieldRowGap;
  static const double tableCellPaddingH = InavWebMetrics.tableCellPaddingH;
  static const double tableCellPaddingV = InavWebMetrics.tableCellPaddingV;
  static const double radius = InavWebMetrics.radius;

  static ThemeData build() {
    final scheme = ColorScheme.fromSeed(
      seedColor: InavWebColors.accent,
      brightness: Brightness.light,
    ).copyWith(
      primary: InavWebColors.accent,
      onPrimary: Colors.white,
      surface: InavWebColors.panelBg,
      onSurface: InavWebColors.textPrimary,
      onSurfaceVariant: InavWebColors.textSecondary,
      outline: InavWebColors.panelBorder,
      outlineVariant: InavWebColors.panelBorder,
      error: const Color(0xFFC62828),
    );

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: const BorderSide(color: Color(0xFFB4B4B4)),
    );

    const labelStyle = TextStyle(
      fontSize: AgcType.bodySmall,
      height: 1.2,
      color: InavWebColors.textSecondary,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      // 官方是 12px 的桌面排版，Material 默认 14px 会把所有行撑高。
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      scaffoldBackgroundColor: InavWebColors.pageBg,
      canvasColor: InavWebColors.panelBg,
      dividerColor: InavWebColors.panelBorder,
      dividerTheme: const DividerThemeData(
        color: InavWebColors.panelBorder,
        thickness: 1,
        space: 1,
      ),
      fontFamily: 'Segoe UI',
      fontFamilyFallback: const [
        'Microsoft YaHei UI',
        'Microsoft YaHei',
        'PingFang SC',
        'sans-serif',
      ],
      iconTheme: const IconThemeData(size: 16, color: InavWebColors.textSecondary),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: false,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: InavWebColors.accent),
        ),
        disabledBorder: border.copyWith(
          borderSide: const BorderSide(color: Color(0xFFDDDDDD)),
        ),
        hintStyle: labelStyle,
        labelStyle: labelStyle,
        floatingLabelStyle: const TextStyle(
          fontSize: 11,
          color: InavWebColors.accent,
        ),
        errorStyle: const TextStyle(fontSize: 11, height: 1.1),
        helperStyle: const TextStyle(fontSize: 11, height: 1.1),
        suffixIconConstraints:
            const BoxConstraints(minWidth: 28, minHeight: 24),
        prefixIconConstraints:
            const BoxConstraints(minWidth: 28, minHeight: 24),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        inputDecorationTheme: InputDecorationTheme(
          isDense: true,
          filled: false,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          border: border,
          enabledBorder: border,
        ),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: InavWebColors.panelBg,
        textStyle: TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: InavWebColors.panelBg,
        surfaceTintColor: Colors.transparent,
      ),
      sliderTheme: const SliderThemeData(
        trackHeight: 3,
        overlayShape: RoundSliderOverlayShape(overlayRadius: 12),
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
        rangeThumbShape: RoundRangeSliderThumbShape(enabledThumbRadius: 7),
        rangeTrackShape: RoundedRectRangeSliderTrackShape(),
        activeTrackColor: InavWebColors.accent,
        inactiveTrackColor: Color(0xFFDDDDDD),
        thumbColor: InavWebColors.accent,
        showValueIndicator: ShowValueIndicator.never,
      ),
      checkboxTheme: const CheckboxThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        side: BorderSide(color: Color(0xFF9E9E9E), width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(2)),
        ),
      ),
      switchTheme: SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Colors.white
              : const Color(0xFFF2F2F2),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? InavWebColors.accent
              : const Color(0xFFC9C9C9),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: InavWebColors.accent,
          minimumSize: buttonMinSize,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          textStyle: const TextStyle(fontSize: AgcType.bodySmall),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: InavWebColors.accent,
          foregroundColor: Colors.white,
          minimumSize: buttonMinSize,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          textStyle: const TextStyle(fontSize: AgcType.bodySmall, fontWeight: FontWeight.w600),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: InavWebColors.textPrimary,
          minimumSize: buttonMinSize,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          textStyle: const TextStyle(fontSize: AgcType.bodySmall),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: const BorderSide(color: Color(0xFFB4B4B4)),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(26, 26),
          padding: const EdgeInsets.all(4),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          iconSize: 18,
        ),
      ),
      chipTheme: const ChipThemeData(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 0),
        labelStyle: TextStyle(fontSize: 11),
      ),
      tooltipTheme: const TooltipThemeData(
        textStyle: TextStyle(fontSize: 11, color: Colors.white),
        waitDuration: Duration(milliseconds: 400),
      ),
      snackBarTheme: const SnackBarThemeData(
        contentTextStyle: TextStyle(fontSize: AgcType.bodySmall),
        behavior: SnackBarBehavior.floating,
      ),
    );

    final t = base.textTheme;
    return base.copyWith(
      textTheme: t.copyWith(
        titleLarge: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          height: 1.2,
          color: InavWebColors.textPrimary,
        ),
        titleMedium: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: InavWebColors.textPrimary,
        ),
        titleSmall: const TextStyle(
          fontSize: AgcType.bodySmall,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: InavWebColors.textPrimary,
        ),
        bodyLarge: const TextStyle(
          fontSize: 13,
          height: 1.25,
          color: InavWebColors.textPrimary,
        ),
        bodyMedium: const TextStyle(
          fontSize: AgcType.bodySmall,
          height: 1.25,
          color: InavWebColors.textPrimary,
        ),
        bodySmall: const TextStyle(
          fontSize: 11,
          height: 1.25,
          color: InavWebColors.textSecondary,
        ),
        labelLarge: const TextStyle(
          fontSize: AgcType.bodySmall,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: InavWebColors.textPrimary,
        ),
        labelMedium: const TextStyle(
          fontSize: 11,
          height: 1.2,
          color: InavWebColors.textSecondary,
        ),
        labelSmall: const TextStyle(
          fontSize: AgcType.micro,
          height: 1.2,
          color: InavWebColors.textSecondary,
        ),
      ),
    );
  }
}

/// INAV 内容区包装：紧凑浅色主题 + 默认深色正文。
///
/// 为什么不能只套 `Theme`：`DefaultTextStyle` 由上层 `Material`（Scaffold 那一层）
/// 用**全局主题**的 `bodyMedium` 建立，内层 `Theme` 不会重建它。INAV 内容区是固定
/// 浅色底，一旦 app 处于深色模式（手机/平板常跟随系统），任何没显式写 `color`
/// 的 `Text` 都会继承白字 → 白底白字看不见（配置页「功能」勾选项即此）。
///
/// 顶栏 / 侧栏 / 状态栏仍是深色，不套本组件。
class InavContentTheme extends StatelessWidget {
  final Widget child;

  const InavContentTheme({super.key, required this.child});

  /// ThemeData 构建有开销，缓存复用；切页不再重建。
  static final ThemeData _theme = InavWebTheme.build();

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _theme,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: InavWebColors.textPrimary),
        child: child,
      ),
    );
  }
}
