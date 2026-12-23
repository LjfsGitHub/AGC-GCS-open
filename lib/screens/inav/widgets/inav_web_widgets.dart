import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'inav_web_metrics.dart';

import '../../../l10n/app_localizations.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

/// 轻量复刻 INAV Configurator（Web）内容区的基础视觉组件。
/// 注意：用于“看起来像 INAV”的布局/风格，不强制所有页面同一布局。
class InavWebColors {
  static const pageBg = Color(0xFFF2F2F2);
  static const panelBg = Color(0xFFFFFFFF);
  static const panelBorder = Color(0xFFD7D7D7);
  static const panelHeaderBg = Color(0xFFE6E6E6);
  static const accent = Color(0xFF2C8CCB);

  /// 官方品牌蓝 `rgb(55,168,219)`：GVAR 方块、当前子标签底、逻辑条件激活圆点、
  /// `info-box` 背景都是这个值（`src/css/tabs/programming.css:16-25`、
  /// `src/css/main.css:2425-2430`、`src/css/logic.css:61-63`）。
  static const brandBlue = Color(0xFF37A8DB);

  static const textPrimary = Color(0xFF222222);
  static const textSecondary = Color(0xFF666666);

  static const warningBg = Color(0xFFFFF3CD);
  static const warningBorder = Color(0xFFFFE8A1);
  static const warningText = Color(0xFF7A5B00);

  // Neutral info background (used by INAV for helper notes).
  static const infoBg = Color(0xFFF7F7F7);

  /// INAV PID tuning axis background colors (from inav-configurator pid_tuning.css).
  static const pidAxisRoll = Color(0xFF8ECAE6);
  static const pidAxisPitch = Color(0xFF00B4D8);
  static const pidAxisYaw = Color(0xFFE9C46A);
}

/// 飞控设置 / INAV 配置器范围内使用的统一断点（手机 / 平板 / 桌面）。
///
/// 与全局 `AppBreakpoints` 保持同一套数值，避免同一屏在两套断点间反复横跳。
class InavWebBreakpoints {
  /// 宽度 < 600：手机，使用 Drawer 导航。
  static const double phone = 600;

  /// 600 ≤ 宽度 < 1024：平板，侧栏收为图标 Rail。
  /// 与 `AppBreakpoints.tablet` 对齐（历史值 900 会造成双轨冲突）。
  static const double tablet = 1024;

  /// 两栏布局切换：子页内宽于此值时使用两栏，否则单栏。
  static const double twoColumn = 980;

  /// 平板单栏时建议使用的最小内容宽度（用于内边距等）。
  static const double tabletMinContent = 768;

  /// 可用高度低于此值视为「矮屏」（手机横屏），需要压缩顶栏/去掉底部导航。
  static const double compactHeight = 560;

  /// 桌面形态：≥ 平板断点。
  static bool isDesktopWidth(double w) => w >= tablet;

  /// 平板形态：手机断点 ~ 平板断点之间。
  static bool isTabletWidth(double w) => w >= phone && w < tablet;

  /// 手机形态。
  static bool isPhoneWidth(double w) => w < phone;

  /// 行内流式布局用：是否横屏。
  static bool isLandscape(Size size) => size.width >= size.height;

  /// 横屏但高度紧张（例如手机横屏 844×390）。
  static bool isCompactHeight(double h) => h < compactHeight;

  /// 矮屏下提前进入双列的宽度阈值（纵向空间稀缺时优先横向并排）。
  static const double compactTwoColumn = 720;
}

/// 页面级「方向感知」布局助手。
///
/// 断点回答的是「这是手机 / 平板 / 桌面」，本类回答的是「给定可用宽高该怎么排」。
/// 页面内不要再自己写 980 / 860 这类数字，统一走这里，横竖屏行为才会一致。
///
/// 关键一条：**矮屏（手机横屏）反而更早进双列**。因为此时瓶颈是高度，
/// 左右并排能明显减少纵向滚动；而宽屏但很高的窗口（如竖放的显示器）
/// 即使超过 980 也可能更适合单列，交给页面按需覆盖。
class InavLayout {
  const InavLayout._({
    required this.width,
    required this.height,
    required this.isPhone,
    required this.isTablet,
    required this.isDesktop,
    required this.isLandscape,
    required this.isCompactHeight,
  });

  factory InavLayout.of(BuildContext context) =>
      InavLayout.fromSize(MediaQuery.sizeOf(context));

  /// 页面内的标准判断：给定**容器**可用宽度，是否放得下两栏。
  ///
  /// 用容器宽度而不是屏幕宽度，因为桌面侧栏 / 平板 Rail 会吃掉 64~196px。
  /// 同时叠加矮屏下调阈值的规则，横屏才有正确行为。
  static bool fitsTwoColumn(
    BuildContext context,
    double availableWidth, [
    double preferred = InavWebBreakpoints.twoColumn,
  ]) =>
      availableWidth >= InavLayout.of(context).twoColumnThreshold(preferred);

  factory InavLayout.fromSize(Size size) {
    final w = size.width;
    return InavLayout._(
      width: w,
      height: size.height,
      isPhone: InavWebBreakpoints.isPhoneWidth(w),
      isTablet: InavWebBreakpoints.isTabletWidth(w),
      isDesktop: InavWebBreakpoints.isDesktopWidth(w),
      isLandscape: InavWebBreakpoints.isLandscape(size),
      isCompactHeight: InavWebBreakpoints.isCompactHeight(size.height),
    );
  }

  final double width;
  final double height;
  final bool isPhone;
  final bool isTablet;
  final bool isDesktop;
  final bool isLandscape;
  final bool isCompactHeight;

  /// 两栏的实际触发阈值：矮屏时下调，但不会把页面要求的阈值抬高。
  double twoColumnThreshold([double preferred = InavWebBreakpoints.twoColumn]) {
    if (!isCompactHeight) return preferred;
    return preferred < InavWebBreakpoints.compactTwoColumn
        ? preferred
        : InavWebBreakpoints.compactTwoColumn;
  }

  /// 是否使用两栏布局。
  ///
  /// [preferred] 是页面自己期望的常规阈值（默认 980）。矮屏时会自动下调到
  /// [InavWebBreakpoints.compactTwoColumn]。
  bool useTwoColumn([double preferred = InavWebBreakpoints.twoColumn]) =>
      width >= twoColumnThreshold(preferred);

  /// 页面内容内边距：对齐官方 `.spacer_box` 的 10px（桌面取 8，更紧凑）。
  EdgeInsetsGeometry get pagePadding {
    if (isPhone) {
      return EdgeInsets.all(isCompactHeight ? 6 : 8);
    }
    if (isTablet) {
      return EdgeInsets.all(isCompactHeight ? 6 : 8);
    }
    return const EdgeInsets.all(8);
  }

  /// 区块之间的纵向间距（官方 `.gui_box` margin-bottom 10，取 8）。
  double get sectionGap {
    if (isCompactHeight) return 6;
    if (isPhone) return 8;
    return InavWebMetrics.sectionGap;
  }

  /// 常规控件的目标高度。桌面按官方 12px 正文 + 5px 内边距算出来约 26px。
  double get controlHeight {
    if (isPhone) return 34;
    if (isTablet) return 30;
    return InavWebMetrics.controlHeight;
  }

  /// 图表 / 预览区高度：矮屏必须让位给可操作控件。
  double chartHeight(double desktopHeight, {double min = 140}) {
    if (isCompactHeight) return min;
    if (isPhone) return desktopHeight * 0.75;
    return desktopHeight;
  }

  /// 页面标题栏的纵向内边距（矮屏收窄，把像素让给内容）。
  EdgeInsetsGeometry get headerPadding => isCompactHeight
      ? const EdgeInsets.fromLTRB(8, 1, 8, 2)
      : const EdgeInsets.fromLTRB(10, 3, 10, 3);
}

class InavWebPage extends StatelessWidget {
  final String title;

  /// 附图介绍：显示在标题右侧的说明文案（原页面顶部独立介绍块）
  final String? intro;
  final List<Widget> actions;
  final Widget child;
  final bool scroll;

  /// 为 null 时按设备形态自动取值（见 [InavLayout.pagePadding]）。
  final EdgeInsetsGeometry? contentPadding;
  final Widget? bottomBar;

  /// 为 true 时，保存栏放入可滚动区域底部，不占用固定底部空间
  final bool bottomBarInScroll;

  const InavWebPage({
    super.key,
    required this.title,
    this.intro,
    required this.child,
    this.actions = const [],
    this.scroll = true,
    this.contentPadding,
    this.bottomBar,
    this.bottomBarInScroll = false,
  });

  @override
  Widget build(BuildContext context) {
    final layout = InavLayout.of(context);
    final padding = contentPadding ?? layout.pagePadding;
    // bottomBarInScroll: 将 child 与 bottomBar 放入同一可滚动或固定底部区域。
    // 若 child 内含 Expanded（如模式页），必须赋予有界高度，否则 Expanded 会坍缩为 0 导致界面空白。
    final bool useBoundedHeight = bottomBar != null && bottomBarInScroll;
    final Widget contentArea = useBoundedHeight
        ? Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: child),
                const SizedBox(height: 8),
                bottomBar!,
                const SizedBox(height: 8),
              ],
            ),
          )
        : (scroll
            ? SingleChildScrollView(
                padding: padding,
                child: child,
              )
            : Padding(
                padding: padding,
                child: child,
              ));

    return Container(
      color: InavWebColors.pageBg,
      child: Column(
        children: [
          Padding(
            padding: layout.headerPadding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: InavWebColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                // 手机宽度下介绍文案会把标题和操作按钮挤爆，直接省略。
                if (intro != null && intro!.isNotEmpty && !layout.isPhone) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: InavWebColors.infoBg,
                        border: Border.all(color: InavWebColors.panelBorder),
                        borderRadius: BorderRadius.circular(AgcRadius.xs),
                      ),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        intro!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: InavWebColors.textSecondary,
                          fontSize: 11,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ),
                ],
                if (actions.isEmpty)
                  const Spacer()
                else
                  // reverse 让内容不足时右对齐，内容过多时可横向滚动
                  // （手机窄屏下多个操作按钮不会把标题挤爆）。
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: actions,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(height: 1, color: InavWebColors.accent),
          Expanded(child: contentArea),
          if (bottomBar != null && !bottomBarInScroll) bottomBar!,
        ],
      ),
    );
  }
}

/// A reusable two-column layout helper.
///
/// When narrow, renders as a vertical Column: left then right.
/// When wide, renders as a Row with spacing.
class InavWebTwoColumn extends StatelessWidget {
  final Widget left;
  final Widget right;
  final double breakpoint;
  final double spacing;
  final int leftFlex;
  final int rightFlex;

  const InavWebTwoColumn({
    super.key,
    required this.left,
    required this.right,
    this.breakpoint = InavWebBreakpoints.twoColumn,
    this.spacing = 14,
    this.leftFlex = 1,
    this.rightFlex = 1,
  });

  @override
  Widget build(BuildContext context) {
    final layout = InavLayout.of(context);
    final double threshold = layout.twoColumnThreshold(breakpoint);
    return LayoutBuilder(
      builder: (context, c) {
        final isNarrow = c.maxWidth < threshold;
        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              SizedBox(height: spacing),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: leftFlex, child: left),
            SizedBox(width: spacing),
            Expanded(flex: rightFlex, child: right),
          ],
        );
      },
    );
  }
}

class InavWebSection extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const InavWebSection({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.padding = const EdgeInsets.all(InavWebMetrics.sectionPadding),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: InavWebColors.panelBg,
        border: Border.all(color: InavWebColors.panelBorder),
        borderRadius: BorderRadius.circular(InavWebMetrics.radius + 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: InavWebMetrics.titleBarHeight,
            decoration: const BoxDecoration(
              color: InavWebColors.panelHeaderBg,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(InavWebMetrics.radius),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            // 标题条的 trailing 在窄屏下必须同时限高、限宽：原先只约束了
            // 高度，5~6 个按钮的 Row 会把 Expanded 标题挤成 0 后继续溢出
            // （390px 手机 / 326px 真实手机内容宽都会触发）。这里用
            // LayoutBuilder 把 trailing 限到标题条 60% 宽，FittedBox 只缩小
            // 不放大，超宽按钮组会被等比压进标题条而不是画到边框外。
            child: LayoutBuilder(
              builder: (context, tc) => Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: InavWebColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (trailing != null)
                    // 官方 `.gui_box_titlebar` 固定 27px 高，条内只放 22px 的
                    // `.btn` 与图标链接。ConstrainedBox 直接包住 trailing，
                    // 保持「固定尺寸控件被压进 23px 高」的既有契约；外层宽限
                    // + FittedBox 只缩小不放大，避免宽按钮组把标题行挤出屏幕
                    // （390px 手机 / 326px 真实内容宽都会触发）。
                    ConstrainedBox(
                      constraints:
                          BoxConstraints(maxWidth: tc.maxWidth * 0.6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxHeight: InavWebMetrics.titleBarHeight - 4,
                          ),
                          child: Center(child: trailing!),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

class InavWebWarning extends StatelessWidget {
  final String text;

  const InavWebWarning({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: InavWebColors.warningBg,
        border: Border.all(color: InavWebColors.warningBorder),
      ),
      padding: const EdgeInsets.all(8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline,
              size: 15, color: InavWebColors.warningText),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                  color: InavWebColors.warningText, fontSize: AgcType.bodySmall, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }
}

/// INAV-like neutral helper strip (often used as a short note on top of a page/section).
class InavWebInfoStrip extends StatelessWidget {
  final String text;
  final IconData icon;

  const InavWebInfoStrip({
    super.key,
    required this.text,
    this.icon = Icons.info_outline,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: InavWebColors.infoBg,
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      padding: const EdgeInsets.all(8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: InavWebColors.textSecondary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                  color: InavWebColors.textSecondary,
                  fontSize: AgcType.bodySmall,
                  height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// 表单控件的统一外观（直角、浅灰边框），用于复刻 INAV Web 的输入风格。
class InavWebInputDecorations {
  static const _borderSide = BorderSide(color: InavWebColors.panelBorder);
  static const _border = OutlineInputBorder(
      borderRadius: BorderRadius.zero, borderSide: _borderSide);

  static InputDecoration outlined({
    required String labelText,
    String? hintText,
    Widget? prefixIcon,
    Widget? suffixIcon,
    bool dense = true,
  }) {
    return InputDecoration(
      isDense: dense,
      labelText: labelText,
      hintText: hintText,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      border: _border,
      enabledBorder: _border,
      focusedBorder: _border.copyWith(
          borderSide: const BorderSide(color: InavWebColors.accent)),
    );
  }

  /// 官方表格内的紧凑数值输入框（`calibration.css:160-171`：高 20、1px silver、圆角 3、左内边距 3）。
  /// 用于「标签 + 窄数值框」这种一行两列的老式表格（calibration 的 OpflowScale）。
  static InputDecoration compact() {
    return InputDecoration(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      border: _border,
      enabledBorder: _border,
      focusedBorder: _border.copyWith(
          borderSide: const BorderSide(color: InavWebColors.accent)),
      counterText: '',
    );
  }

  /// 官方 `.select` / 表格内输入框：不带 label、内容 12px。
  ///
  /// 官方把 label 画在控件**下方**（`<select>` 紧跟 `<label>`），
  /// 用 `outlined(labelText:)` 会把 label 浮动进输入框并吃掉高度，
  /// 27px 标题条 + 28px 控件这种紧凑排版下会挤变形。
  /// [error] 只改边框颜色，不额外占高度（`errorStyle` 高度置 0）。
  static InputDecoration flat({String? hint, bool error = false}) {
    return InputDecoration(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      hintText: hint,
      hintStyle:
          const TextStyle(fontSize: 11, color: InavWebColors.textSecondary),
      border: _border,
      enabledBorder: _border,
      focusedBorder: _border.copyWith(
          borderSide: const BorderSide(color: InavWebColors.accent)),
      errorText: error ? '' : null,
      errorStyle: const TextStyle(height: 0, fontSize: 0),
      errorBorder: _border.copyWith(
          borderSide: const BorderSide(color: Color(0xFFCC0000))),
      focusedErrorBorder: _border.copyWith(
          borderSide: const BorderSide(color: Color(0xFFCC0000))),
      counterText: '',
    );
  }
}

/// A standard "label + field" row used by many INAV tabs.
class InavWebFieldRow extends StatelessWidget {
  final String label;
  final Widget field;
  final String? help;
  final double labelWidth;
  final double gap;
  final CrossAxisAlignment crossAxisAlignment;

  const InavWebFieldRow({
    super.key,
    required this.label,
    required this.field,
    this.help,
    this.labelWidth = 190,
    this.gap = 8,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: InavWebMetrics.fieldRowGap),
      child: Row(
        crossAxisAlignment: crossAxisAlignment,
        children: [
          SizedBox(width: labelWidth, child: field),
          SizedBox(width: gap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                      color: InavWebColors.textPrimary,
                      fontSize: AgcType.bodySmall,
                      height: 1.2),
                ),
                if (help != null && help!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    help!,
                    style: const TextStyle(
                        color: InavWebColors.textSecondary,
                        fontSize: 11,
                        height: 1.2),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 用于区块内的“灰标题条”（不需要完整 Section 容器时使用）。
/// 官方 `div.tab_subtitle`（`src/css/main.css:1279-1287`）：
/// 18px 细体、25px 高、底部 1px `#37a8db` 分隔线，块与块之间留 8px。
///
/// `pid_tuning` 的 `Mechanics` / `Filters` 子页、`advanced_tuning` 的通用块
/// 都用同一个类，所以收在公共组件里，避免每个页面各写一份。
class InavTabSubTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const InavTabSubTitle({super.key, required this.text, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 25,
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFF37A8DB))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w400,
                  color: InavWebColors.textPrimary),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class InavWebSubHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const InavWebSubHeader({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: InavWebMetrics.titleBarHeight,
      decoration: const BoxDecoration(
        color: InavWebColors.panelHeaderBg,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(InavWebMetrics.radius),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: InavWebColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Standard INAV-like bottom save bar.
class InavWebSaveBar extends StatelessWidget {
  final bool enabled;
  final bool busy;
  final VoidCallback? onSave;
  final String? label;
  final String? busyLabel;
  final IconData icon;
  final List<Widget> leading;

  /// 按钮灰显时的原因提示（仅在页面显式传入时显示）。
  ///
  /// 官方配置器的保存按钮在数据加载后常亮（保存=写回当前值+EEPROM），
  /// 本组件已对齐：enabled 只由「加载中/只读/能力不支持」决定，与是否有
  /// 未保存修改无关，因此不再默认显示「没有未保存的修改」。
  final String? disabledHint;

  const InavWebSaveBar({
    super.key,
    required this.enabled,
    required this.busy,
    required this.onSave,
    this.label,
    this.busyLabel,
    this.icon = Icons.save,
    this.leading = const [],
    this.disabledHint,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final saveLabel = label ?? l10n.inavSave;
    final savingLabel = busyLabel ?? l10n.inavSaving;
    return Container(
      decoration: BoxDecoration(
        color: InavWebColors.panelHeaderBg,
        border: Border(
            top: BorderSide(
                color: InavWebColors.panelBorder.withValues(alpha: 0.9))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          ...leading,
          const Spacer(),
          if (!enabled && !busy && disabledHint != null) ...[
            Flexible(
              child: Text(
                disabledHint!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: InavWebColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          InavWebPrimaryButton(
            label: busy ? savingLabel : saveLabel,
            icon: icon,
            onPressed: (enabled && !busy) ? onSave : null,
          ),
          if (busy) ...[
            const SizedBox(width: 10),
            const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: InavWebColors.accent)),
          ],
        ],
      ),
    );
  }
}

/// 官方 `.content_toolbar`（`src/css/main.css:1322-1352`）：
/// `#efefef` 底、上边 1px `#f9f9f9`、`box-shadow: 0 -3px 8px rgba(0,0,0,.10)`、
/// 内边距 `6px 10px`、组内间距 8、组间距 10。左侧组用 `.toolbar-left`
/// （`margin-right:auto`）靠左，其余靠右。
///
/// 手机宽度下官方只缩 `margin`（`main.css:2197`），按钮依旧是一行 9 个，
/// 390px 会横向溢出；这里改为**整条工具栏横向滚动**，保持同一行不换行。
class InavWebToolbar extends StatelessWidget {
  final List<Widget> leading;
  final List<Widget> actions;

  const InavWebToolbar({
    super.key,
    this.leading = const [],
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Color(0xFFEFEFEF),
        border: Border(top: BorderSide(color: Color(0xFFF9F9F9))),
        boxShadow: [
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, -3),
            blurRadius: 8,
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: LayoutBuilder(
        builder: (context, c) {
          // 宽屏的「右组顶边」不能用 Spacer：一旦 9 个按钮的实际宽度超过
          // 可用宽度（平板扣掉 64px 导航轨后 ~770px，英文标签更宽），
          // Spacer 分支就是不可滚动 Row，直接溢出数百像素。这里改成
          // 「至少占满可用宽度 + 超出则横向滚动」：ConstrainedBox 只给最小值，
          // Row(mainAxisSize.min) 在内容更宽时保持自身宽度，交给滚动兜底。
          final content = Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: c.maxWidth >= 760
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < leading.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    leading[i],
                  ],
                  if (leading.isNotEmpty && actions.isNotEmpty)
                    const SizedBox(width: 10),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    actions[i],
                  ],
                ],
              ),
            ],
          );
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: c.maxWidth),
              child: content,
            ),
          );
        },
      ),
    );
  }
}

/// 官方 `.content_toolbar .btn a`（`src/css/main.css:1346-1380`）：
/// `#37a8db` 底 / 1px `#3394b5` 边 / radius 3 / 白字 12 粗体 /
/// `padding:5px 9px` / 行高 28；禁用为 `#afafaf` 底 + `opacity:.5`。
class InavWebToolbarButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final String? tooltip;

  const InavWebToolbarButton({
    super.key,
    required this.label,
    this.onPressed,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final button = TextButton(
      onPressed: onPressed,
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            enabled ? const Color(0xFF37A8DB) : const Color(0xFFAFAFAF)),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            enabled ? Colors.white : Colors.white.withValues(alpha: 0.5)),
        overlayColor:
            WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.12)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 9, vertical: 5)),
        minimumSize: const WidgetStatePropertyAll(Size(0, 28)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const WidgetStatePropertyAll(TextStyle(
          fontSize: AgcType.bodySmall,
          fontWeight: FontWeight.w700,
          height: 1.2,
        )),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(3),
            side: BorderSide(
                color: enabled
                    ? const Color(0xFF3394B5)
                    : const Color(0xFFAFAFAF)),
          ),
        ),
      ),
      child: Text(label),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// 手机窄屏下表格的最小可读宽度（低于此值时改为横向滚动）。
const double _minPhoneTableWidth = 520;
class InavWebTable extends StatelessWidget {
  final List<String> columns;
  final List<List<Widget>> rows;
  final List<double>? columnFlex;

  const InavWebTable({
    super.key,
    required this.columns,
    required this.rows,
    this.columnFlex,
  });

  @override
  Widget build(BuildContext context) {
    final flex = columnFlex ?? List<double>.filled(columns.length, 1);
    final table = Column(
      children: [
        Container(
          decoration: BoxDecoration(
            color: InavWebColors.panelHeaderBg,
            border: Border.all(color: InavWebColors.panelBorder),
          ),
          padding: const EdgeInsets.symmetric(
              horizontal: InavWebMetrics.tableCellPaddingH, vertical: 3),
          child: Row(
            children: [
              for (var i = 0; i < columns.length; i++)
                Expanded(
                  flex: (flex[i] * 1000).round(),
                  child: Text(
                    columns[i],
                    style: const TextStyle(
                        color: InavWebColors.textPrimary,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: InavWebColors.panelBg,
            border: Border.all(color: InavWebColors.panelBorder),
            borderRadius: BorderRadius.zero,
          ),
          child: Column(
            children: [
              for (var r = 0; r < rows.length; r++)
                Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: r == 0
                            ? Colors.transparent
                            : InavWebColors.panelBorder,
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(
                      horizontal: InavWebMetrics.tableCellPaddingH,
                      vertical: InavWebMetrics.tableCellPaddingV),
                  child: Row(
                    children: [
                      for (var c = 0; c < columns.length; c++)
                        Expanded(
                          flex: (flex[c] * 1000).round(),
                          child: DefaultTextStyle.merge(
                            style: const TextStyle(
                                color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall),
                            child: rows[r][c],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    // 手机窄屏下改为横向滚动：否则每列被挤到 40px，文字和输入框都无法使用。
    if (!InavLayout.of(context).isPhone) return table;
    return LayoutBuilder(
      builder: (ctx, c) {
        if (c.maxWidth >= _minPhoneTableWidth) return table;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: _minPhoneTableWidth, child: table),
        );
      },
    );
  }
}

/// INAV 风格按钮（不强制全局统一，仅供需要时复用）。
/// 桌面按官方密度取 28px 高；手机端仍保留足够的点击面积。
const double _kMinTouchTarget = 28.0;

class InavWebButtonStyles {
  static ButtonStyle primary({EdgeInsetsGeometry? padding}) {
    return ElevatedButton.styleFrom(
      backgroundColor: InavWebColors.accent,
      foregroundColor: Colors.white,
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      minimumSize: const Size(_kMinTouchTarget, _kMinTouchTarget),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: AgcType.bodySmall, fontWeight: FontWeight.w600),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      elevation: 0,
    );
  }

  static ButtonStyle outlined({EdgeInsetsGeometry? padding}) {
    return OutlinedButton.styleFrom(
      foregroundColor: InavWebColors.textPrimary,
      side: const BorderSide(color: Color(0xFFB4B4B4)),
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      minimumSize: const Size(_kMinTouchTarget, _kMinTouchTarget),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: AgcType.bodySmall),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
    );
  }
}

class InavWebPrimaryButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;
  final IconData? icon;
  final EdgeInsetsGeometry? padding;

  const InavWebPrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final style = InavWebButtonStyles.primary(padding: padding);
    if (icon != null) {
      return ElevatedButton.icon(
        onPressed: onPressed,
        style: style,
        icon: Icon(icon, size: 16),
        label: Text(label),
      );
    }
    return ElevatedButton(
        onPressed: onPressed, style: style, child: Text(label));
  }
}

/// 横向滚动容器：常驻滚动条 + 允许鼠标/触摸拖拽。
///
/// 桌面端默认只有滚轮（还要按 Shift 才是横向）能滚，滚动条也只是悬停才出现，
/// 所以窄窗下用户看到的是一张被右边裁掉的表格，根本不知道还能滚。
/// 所有「最小宽度 + 横向滚动」的 INAV 表格统一走这里。
class InavHScroll extends StatefulWidget {
  final Widget child;
  final Key? viewportKey;

  const InavHScroll({super.key, required this.child, this.viewportKey});

  @override
  State<InavHScroll> createState() => _InavHScrollState();
}

class _InavHScrollState extends State<InavHScroll> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.stylus,
          PointerDeviceKind.invertedStylus,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.unknown,
        },
        scrollbars: false,
      ),
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        thickness: 8,
        radius: const Radius.circular(4),
        child: SingleChildScrollView(
          key: widget.viewportKey,
          controller: _controller,
          scrollDirection: Axis.horizontal,
          child: widget.child,
        ),
      ),
    );
  }
}

class InavWebOutlinedButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;
  final IconData? icon;
  final EdgeInsetsGeometry? padding;

  const InavWebOutlinedButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final style = InavWebButtonStyles.outlined(padding: padding);
    if (icon != null) {
      return OutlinedButton.icon(
        onPressed: onPressed,
        style: style,
        icon: Icon(icon, size: 16),
        label: Text(label),
      );
    }
    return OutlinedButton(
        onPressed: onPressed, style: style, child: Text(label));
  }
}

/// 用于底部说明/信息块（INAV 常见的灰背景信息区域）。
class InavWebInfoBlock extends StatelessWidget {
  final String text;
  final IconData icon;

  const InavWebInfoBlock({
    super.key,
    required this.text,
    this.icon = Icons.info_outline,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: InavWebColors.infoBg,
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      padding: const EdgeInsets.all(8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: InavWebColors.textSecondary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                  color: InavWebColors.textSecondary,
                  fontSize: AgcType.bodySmall,
                  height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// 官方 `div.note`（`src/css/main.css:1293`：`#fff7cd` 底 / `1px #ffe55f` 边 /
/// radius 3 / 11px / padding 5px 7px）。
///
/// 与 [InavWebWarning] 不同，`.note` 是**说明**而不是警告，配色偏浅黄，
/// `auxiliary` 与 `magnetometer` 两个页面的顶部说明用的都是它。
class InavWebNoteBox extends StatelessWidget {
  final Widget child;

  const InavWebNoteBox({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 3, bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7CD),
        border: Border.all(color: const Color(0xFFFFE55F)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: child,
    );
  }
}

/// 官方 `.info-box`（`src/css/main.css:2371`）：`#37a8db` 蓝底、白字加粗、
/// `padding:1em`、`margin:0.4em 0`。
///
/// `magnetometer` 页两段「1. Select Flight Controller alignment」与
/// 「2. Select a preset…」用的就是它。
class InavWebInfoBox extends StatelessWidget {
  final Widget child;

  const InavWebInfoBox({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(10),
      color: const Color(0xFF37A8DB),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          color: Colors.white,
          fontSize: AgcType.bodySmall,
          fontWeight: FontWeight.w700,
          height: 1.35,
        ),
        child: child,
      ),
    );
  }
}

/// 官方 `.gui_box`（`src/css/main.css:1491`），`.grey` 变体底为 `#f9f9f9`
/// （`main.css:1528`）。
///
/// 与 [InavWebSection] 的区别：默认**没有标题条**。`magnetometer`、`pid_tuning`
/// 这类页面的盒子在官方源码里根本没有 `gui_box_titlebar`，套上会凭空多出一条。
/// 需要标题条的页面（如 `search`）传 [title]，此时按官方
/// `gui_box_titlebar`（`main.css:1533`：`#e4e4e4` 底、27px 高、
/// `.spacer_box_title` 12px 粗体）渲染。
class InavWebGuiBox extends StatelessWidget {
  final Widget child;
  final bool grey;
  final String? title;

  const InavWebGuiBox({
    super.key,
    required this.child,
    this.grey = true,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    final body = Padding(padding: const EdgeInsets.all(10), child: child);
    final box = Container(
      decoration: BoxDecoration(
        color: grey ? const Color(0xFFF9F9F9) : Colors.white,
        border: Border.all(color: const Color(0xFFCCCCCC)),
        borderRadius: BorderRadius.circular(AgcRadius.xs),
      ),
      clipBehavior: Clip.antiAlias,
      child: title == null
          ? body
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: InavWebMetrics.titleBarHeight,
                  color: const Color(0xFFE4E4E4),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: InavWebColors.textPrimary,
                      fontSize: AgcType.bodySmall,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                body,
              ],
            ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: box,
    );
  }
}

/// 官方三种**实心色块**提示（`src/css/main.css:2362-2388`）。
///
/// ```css
/// .warning-box { background-color: red;     color: white; font-weight: bold;
///                margin: .4em 0; padding: 1em; clear: both; }
/// .info-box    { background-color: #37a8db; color: white; ... }
/// .ok-box      { background-color: green;   color: white; ... }
/// ```
///
/// 注意这和本文件里 `InavWebInfoStrip` / `InavWebWarning` 的**浅底深字**
/// 不是同一套东西：那两个是 configurator 里其它页的 `.note` / `.message`
/// 风格。`configuration` 与 `receiver` 页用的是这套实心块，其中
/// `receiver.html:50` 的串口接收机提示同时挂了 `info-box ok-box` 两个 class，
/// CSS 后者覆盖前者 → 实际显示为**绿底**。
enum InavWebBoxKind {
  /// `info-box`：`#37a8db` 底白字（`main.css:2371-2378`）。
  info,

  /// `ok-box`：`green` 底白字（`main.css:2380-2387`）。
  ok,

  /// `warning-box`：`red` 底白字（`main.css:2362-2369`）。
  warning,
}

class InavWebColorBox extends StatelessWidget {
  final String text;
  final InavWebBoxKind kind;

  const InavWebColorBox({
    super.key,
    required this.text,
    this.kind = InavWebBoxKind.info,
  });

  Color get _background => switch (kind) {
        InavWebBoxKind.info => const Color(0xFF37A8DB), // main.css:2372
        InavWebBoxKind.ok => const Color(0xFF008000), // CSS `green`
        InavWebBoxKind.warning => const Color(0xFFFF0000), // CSS `red`
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      // 官方 `margin: .4em 0` / `padding: 1em`，根字号 12px → 4.8 / 12。
      margin: const EdgeInsets.symmetric(vertical: 4.8),
      padding: const EdgeInsets.all(12),
      color: _background,
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: AgcType.bodySmall,
          fontWeight: FontWeight.bold,
          height: 1.3,
        ),
      ),
    );
  }
}
