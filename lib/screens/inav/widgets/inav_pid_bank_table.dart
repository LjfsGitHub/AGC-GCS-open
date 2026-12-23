import 'package:flutter/material.dart';
import '../../../theme/agc_tokens.dart';

// pid_tuning「Additional PID Gains」子页的表头 / 分组条 / 表格外框。
//
// 官方依据（只读镜像 `inav-configurator`）：
// - `tabs/pid_tuning.html:292-300`：`gui_box grey` 里先放 `table.pid_titlebar`
//   （Name / Proportional / Integral / Derivative / FeedForward 五列），
//   其下依次是 `#pid_main`、`#pid_baro`、`#pid_mag`、`#pid_gps` 四张
//   `table.pid_tuning`；每个分组用 `div.pid_mode` 跨列做分组条。
// - `tabs/pid_tuning.html:425-441`：`gui_box grey topspacer` 单独装
//   `#pid_accel` 的 Level 块，表头是 `th colspan=4` 内含「Level + helpicon」
//   与三个列名 Strength / LPF cutoff (Hz) / Transition (Horizon)。
// - `src/css/tabs/pid_tuning.css:245-252`：`.pid_titlebar` 底色 `#828885`、
//   白字、高 20px、上圆角 3px、`th` 内边距 5px、列宽 20%。
// - `src/css/tabs/pid_tuning.css:225-243`：`.pid_mode` 高 20px + 上内边距 8px、
//   字号 12px、字色 `#828282`、底色 `#D6D6D6` 叠 45° 白色 20% 斜纹、
//   底边 1px `#ccc`。
// - `src/css/tabs/pid_tuning.css:413-417`：`.topspacer` 上外边距 15px。
// - `src/css/tabs/pid_tuning.css:110-134`：`table/td` padding 1px，
//   首列 `text-align:left; padding-left:5px`。

/// `.pid_titlebar` 高度（`pid_tuning.css:249`）。
const double inavPidTitleBarHeight = 20;

/// `.pid_mode` 实际占位高度：`height:20px` + `padding-top:8px`（`css:226-231`）。
const double inavPidGroupBarHeight = 28;

/// `.topspacer` 上外边距（`css:416`）。
const double inavPidBoxSpacer = 15;

/// `#828885` —— 表头底色。
const Color inavPidTitleBarBg = Color(0xFF828885);

/// `#D6D6D6` —— 分组条底色。
const Color inavPidGroupBarBg = Color(0xFFD6D6D6);

/// `#828282` —— 分组条字色。
const Color inavPidGroupBarText = Color(0xFF828282);

/// `#ccc` —— 表头列分隔线与分组条下边线。
const Color inavPidRuleColor = Color(0xFFCCCCCC);

/// 官方 `table.pid_titlebar`：五列表头，白字，20px 高，上圆角 3px。
class InavPidTitleBar extends StatelessWidget {
  /// 列名。长度即列数，按 [columnFlex] 分配宽度。
  final List<String> labels;
  final List<int> columnFlex;
  final TextStyle? style;

  /// 首列标签右侧的附加控件。官方 Level 块把它做成
  /// `div.textleft` 里的「标题 + helpicon」（`pid_tuning.html:429-432`）。
  final Widget? firstCellTrailing;

  const InavPidTitleBar({
    super.key,
    required this.labels,
    this.columnFlex = const [5, 4, 4, 4, 4],
    this.style,
    this.firstCellTrailing,
  });

  @override
  Widget build(BuildContext context) {
    assert(labels.length == columnFlex.length);
    return Container(
      height: inavPidTitleBarHeight,
      decoration: const BoxDecoration(
        color: inavPidTitleBarBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              flex: columnFlex[i],
              child: Container(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: i == labels.length - 1
                    ? null
                    : const BoxDecoration(
                        border: Border(
                            right: BorderSide(color: inavPidRuleColor)),
                      ),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style ??
                            const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              height: 1,
                            ),
                      ),
                    ),
                    if (i == 0 && firstCellTrailing != null)
                      firstCellTrailing!,
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 官方 `div.pid_mode`：12px 灰字 + `#D6D6D6` 底 + 45° 白斜纹 + 1px 下边线。
class InavPidGroupBar extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const InavPidGroupBar({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: inavPidGroupBarHeight,
      decoration: const BoxDecoration(
        color: inavPidGroupBarBg,
        border: Border(bottom: BorderSide(color: inavPidRuleColor)),
      ),
      child: CustomPaint(
        painter: const _PidModeStripePainter(),
        child: Padding(
          padding: const EdgeInsets.only(left: 5, top: 8, right: 5),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: inavPidGroupBarText,
                    fontSize: AgcType.bodySmall,
                    height: 1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

/// `gui_box grey`：白底 + 1px 边框 + 3px 圆角，顶部裁切保证表头圆角可见。
class InavPidTableBox extends StatelessWidget {
  final Widget header;
  final List<Widget> children;

  const InavPidTableBox({
    super.key,
    required this.header,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFD7D7D7)),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [header, ...children],
        ),
      ),
    );
  }
}

/// `background: #D6D6D6 linear-gradient(-45deg, rgba(255,255,255,.2) 10%, ...)`。
///
/// CSS 的 10% 步长是相对渐变线长度（远大于条高），因此视觉上是**宽条**淡斜纹；
/// 这里按条高的 2.2 倍为间距、18px 线宽近似，避免在窄条上画成密集栅格。
class _PidModeStripePainter extends CustomPainter {
  const _PidModeStripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x33FFFFFF)
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.butt;
    final step = size.height * 2.2;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PidModeStripePainter oldDelegate) => false;
}
