import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'agc_soft_background.dart';

/// 给每条路由垫上自己的一份背景，让路由之间互不穿透。
///
/// 为什么需要它：
/// 本工程的页面壳是**透明**的（`scaffoldBackgroundColor: transparent`），
/// 背景由 App 层统一提供。好处是所有页面共用一片光斑，坏处是——
/// 路由转场时新旧两页**同时可见**：
/// - 用 Zoom 转场：它会自己铺一张 `colorScheme.surface`（浅色即纯白）去盖上一页，
///   因此表现为"进子页面闪一下白"；
/// - 用 Cupertino 转场：它不铺底，于是两页叠在一起，表现为"错层"。
///
/// 真正缺的是"每页自带一层不透明底"。这里在转场层把 [AgcAppBackdrop] 垫在
/// 每条路由下面：页面依旧透明、光斑依旧只有一层（每路由一层），
/// 而上一页会被彻底盖住，两种毛病一起消失。
class AgcBackdropPageTransitionsBuilder extends PageTransitionsBuilder {
  const AgcBackdropPageTransitionsBuilder([
    this.inner = const CupertinoPageTransitionsBuilder(),
  ]);

  /// 只负责"怎么动"，不负责底色。
  final PageTransitionsBuilder inner;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return Stack(
      fit: StackFit.expand,
      textDirection: TextDirection.ltr,
      children: [
        // 必须隔离：背景是 4 团 MaskFilter.blur 光斑，是全屏最贵的一次绘制。
        // 不加 RepaintBoundary 的话，路由里任何重绘都会连带把它重算一遍
        // （转场时等于每帧重画 4 次大模糊）。
        const Positioned.fill(
          child: RepaintBoundary(child: AgcAppBackdrop()),
        ),
        inner.buildTransitions(
          route,
          context,
          animation,
          secondaryAnimation,
          child,
        ),
      ],
    );
  }
}
