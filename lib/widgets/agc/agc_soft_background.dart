import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 首页/工具/论坛/设置共用的背景：底色 + 四团羽化光斑。
///
/// 玻璃卡片必须有「有颜色的东西」可采样，否则再透也只是半透明色块。
/// 竞品（CoreWing）的观感八成来自这层背景，所以统一抽出来。
class AgcSoftBackground extends StatelessWidget {
  const AgcSoftBackground({
    super.key,
    required this.background,
    required this.isLight,
  });

  final Color background;
  final bool isLight;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter:
          AgcSoftBackgroundPainter(background: background, isLight: isLight),
    );
  }
}

class AgcSoftBackgroundPainter extends CustomPainter {
  AgcSoftBackgroundPainter({required this.background, required this.isLight});

  final Color background;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()..color = background;
    canvas.drawRect(Offset.zero & size, base);


    // 四团羽化光斑，撑起整页的「底色层次」。
    //
    // 对标竞品（CoreWing）的结论：他家玻璃好看，八成来自背景——
    // 那是一整片绿→琥珀→奶油的模糊渐变幻彩，不是纯色。纯色背景上
    // 无论卡片调多透，看起来都只是"半透明色块"。
    //
    // 所以这里不只是装饰：青（左上）/ 蓝（左下）/ 紫（右中）/ 琥珀（右下）。
    // 琥珀是唯一的暖色，用来打破全蓝灰的单调，也是玻璃能"透出内容"的关键。
    final blue = isLight
        ? AgcDaylightColors.electricBlue
        : AgcSpaceColors.electricBlue;
    final cyan =
        isLight ? AgcDaylightColors.cyan : AgcSpaceColors.cyan;

    // 先铺一层整页的对角基色（青 → 紫 → 蓝，alpha 只有 0.05~0.10）。
    //
    // 只靠几团光斑的话，光斑之间和屏幕底部会退回纯 scaffold 色，于是
    // 「有色区 / 无色区」之间出现一条肉眼可见的分界——用户看到的就是
    // "底部还垫了一层板"。有了这层，任何位置都带环境色，光斑只是加强。
    final baseWash = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const <double>[0.0, 0.52, 1.0],
        colors: <Color>[
          // 浅色基色原来只有 10/6/9，页面中下部几乎是白的，
          // 半透明卡片压上去就成了"大白块"。抬到 15/9/13，
          // 整页都有色相，每张卡才有"玻璃压在颜色上"的感觉。
          cyan.withValues(alpha: isLight ? 0.15 : 0.12),
          AgcSpaceColors.orbitalPurple
              .withValues(alpha: isLight ? 0.09 : 0.08),
          blue.withValues(alpha: isLight ? 0.13 : 0.11),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, baseWash);

    // 位置非常重要：光斑必须落在「卡片底下」，否则卡片再透也是黑的。
    // 之前四团都堆在屏幕边缘，中间的卡片下面什么都没有，等于白做。
    _bloom(canvas, Offset(size.width * 0.14, size.height * 0.10),
        size.width * 0.52, cyan, isLight ? 0.26 : 0.20, 90);
    _bloom(canvas, Offset(size.width * 0.92, size.height * 0.30),
        size.width * 0.48, blue, isLight ? 0.23 : 0.19, 90);
    _bloom(canvas, Offset(size.width * 0.80, size.height * 0.66),
        size.width * 0.44, AgcSpaceColors.orbitalPurple,
        isLight ? 0.17 : 0.13, 100);
    // 底部补光：卡片下方原来是一大片近白（实测 245,245,246），
    // 长页面滚到底就只剩白。这里在底部压一团冷色，收住页脚。
    _bloom(canvas, Offset(size.width * 0.50, size.height * 1.02),
        size.width * 0.62, blue, isLight ? 0.16 : 0.14, 120);
    // 琥珀只在浅色主题保留（读起来是奶油暖调）。
    // 深色底上任何暖色都会被玻璃采成棕色，标签栏会像生了锈——直接不要。
    if (isLight) {
      _bloom(canvas, Offset(size.width * 0.94, size.height * 0.82),
          size.width * 0.42, AgcSpaceColors.warningAmber, 0.13, 100);
    } else {
      // 深色用第四团冷色补上右下角的层次
      _bloom(canvas, Offset(size.width * 0.92, size.height * 0.78),
          size.width * 0.44, cyan, 0.10, 100);
    }
  }

  /// 一团中心最亮、边缘完全羽化的光晕。
  ///
  /// 用 MaskFilter 做真高斯模糊，而不是径向渐变：径向渐变的 alpha 在中段
  /// 就衰减掉了，同一个 0.30 的透明度在屏幕上几乎看不见，玻璃也就没东西
  /// 可采样。这里画实心圆再糊开，才有设计稿那种"大片有色雾"的观感。
  void _bloom(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    double alpha,
    double sigma,
  ) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
  }

  @override
  bool shouldRepaint(covariant AgcSoftBackgroundPainter oldDelegate) =>
      oldDelegate.background != background || oldDelegate.isLight != isLight;
}

/// App 级背景：跟随主题取底色，铺满整个应用。
/// 放在 MaterialApp.builder 的最底层，页面 Scaffold 透明即可透出。
class AgcAppBackdrop extends StatelessWidget {
  const AgcAppBackdrop({super.key});

  @override
  Widget build(BuildContext context) => AgcSoftBackground(
        background: AgcSurface.scaffold(context),
        isLight: Theme.of(context).brightness == Brightness.light,
      );
}
