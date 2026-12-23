import 'package:flutter/widgets.dart';

/// 官方 INAV Configurator 的视觉密度基准（单一事实来源）。
///
/// 数字直接对着官方 CSS 取，页面里不要再写死这些值：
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
/// 单独成文件是为了让 `inav_web_widgets`（组件）与 `inav_web_theme`
/// （主题）都能引用，而不互相 import 形成环。
class InavWebMetrics {
  const InavWebMetrics._();

  /// 单行控件（输入框/下拉/按钮）的目标高度。
  static const double controlHeight = 26;

  /// 桌面端按钮最小尺寸。
  static const Size buttonMinSize = Size(56, controlHeight);

  /// 面板内容内边距（官方 `.spacer_box` 是 10，这里取 8 更紧凑）。
  static const double sectionPadding = 8;

  /// 区块标题条高度（官方 27）。
  static const double titleBarHeight = 27;

  /// 区块之间的间距（官方 `.gui_box` margin-bottom 10）。
  static const double sectionGap = 8;

  /// 表单行之间的间距（官方 `.cf_table td` 上下 2/5）。
  static const double fieldRowGap = 6;

  /// 表格行内边距。
  static const double tableCellPaddingH = 8;
  static const double tableCellPaddingV = 4;

  /// 控件圆角（官方 `select` 是 3px）。
  static const double radius = 3;
}
