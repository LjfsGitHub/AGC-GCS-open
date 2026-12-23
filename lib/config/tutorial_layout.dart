/// 教程区 / 资料库页的响应式断点。
///
/// 抽成纯函数是为了能在不同形态（手机竖屏、手机横屏、平板、桌面窗口缩放、
/// 系统大字体）下做回归测试，而不是把魔数散在 widget 树里。
class TutorialLayout {
  TutorialLayout._();

  /// 首页快速开始卡：达到这个宽度才并排两列，否则单列。
  static const double twoColumnMinWidth = 560;

  /// 资料库页：同时满足宽与高才用左侧分类竖排筛选。
  /// 只看宽度会让手机横屏（如 812x375）挤出一条侧栏，竖向空间反而不够。
  static const double sideRailMinWidth = 720;
  static const double sideRailMinHeight = 480;

  /// 极窄屏时隐藏行尾「打开」文字，只保留箭头，给标题让位。
  static const double trailingLabelMinWidth = 380;

  /// 一级标题右侧「共 N 本 · M 个机型」的最小宽度；极窄屏隐藏，避免挤压标题。
  /// 统计只在这里出现一次，「查看全部文档」按钮上不再重复。
  static const double summaryMinWidth = 420;

  static bool useTwoColumns(double width) => width >= twoColumnMinWidth;

  static bool useSideRail(double width, double height) =>
      width >= sideRailMinWidth && height >= sideRailMinHeight;

  /// 中等宽度给窄一点的侧栏，避免 720~1000px 时列表被挤得太窄。
  static double railWidth(double width) => width >= 1000 ? 190.0 : 168.0;

  static bool showTrailingLabel(double width) =>
      width >= trailingLabelMinWidth;

  static bool showHeaderSummary(double width) => width >= summaryMinWidth;
}
