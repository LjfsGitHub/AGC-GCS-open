import 'package:flutter/material.dart';

import '../agc/agc_page_scaffold.dart';

/// Hub「工具」Tab 推入的独立全屏页：避免侧栏 300px / 无高度约束等嵌入态布局。
class HubToolPageShell extends StatelessWidget {
  const HubToolPageShell({
    super.key,
    required this.title,
    required this.child,
    this.accentColor,
  });

  final String title;
  final Widget child;
  final Color? accentColor;

  static void push(
    BuildContext context, {
    required String title,
    required Widget child,
    Color? accentColor,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HubToolPageShell(
          title: title,
          accentColor: accentColor,
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AgcPageScaffold(
      title: title,
      accentColor: accentColor,
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SizedBox(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            child: child,
          );
        },
      ),
    );
  }
}
