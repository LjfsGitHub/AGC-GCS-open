import 'package:flutter/material.dart';

/// 飞控设置子页滚动模板：优先 [CustomScrollView] + [SliverList]，避免整页 [Consumer]。
///
/// 约定：
/// - 外层使用 [Selector] 或 [Provider.of(..., listen: false)]，不在 ScrollView 外包 Consumer。
/// - 长表单用 [sections] 分段懒构建；每段尽量独立 [RepaintBoundary]。
/// - 行级参数控件使用 [Selector] 订阅单个参数名。
class FcSettingsScrollPage extends StatelessWidget {
  const FcSettingsScrollPage({
    super.key,
    required this.sections,
    this.padding = const EdgeInsets.all(16),
    this.controller,
    this.physics,
  });

  final List<Widget> sections;
  final EdgeInsetsGeometry padding;
  final ScrollController? controller;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    if (sections.isEmpty) {
      return const SizedBox.shrink();
    }
    return CustomScrollView(
      controller: controller,
      physics: physics,
      slivers: [
        SliverPadding(
          padding: padding,
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => sections[index],
              childCount: sections.length,
            ),
          ),
        ),
      ],
    );
  }
}

/// 将现有 [Column] 子项列表包装为懒加载 Sliver 滚动页。
Widget fcSettingsLazyScroll({
  required List<Widget> sections,
  EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  ScrollController? controller,
  ScrollPhysics? physics,
}) {
  return FcSettingsScrollPage(
    sections: sections,
    padding: padding,
    controller: controller,
    physics: physics,
  );
}
