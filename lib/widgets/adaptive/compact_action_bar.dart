import 'package:flutter/material.dart';

class CompactActionBar extends StatelessWidget {
  const CompactActionBar({
    super.key,
    required this.actions,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  });

  final List<Widget> actions;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(children: actions),
    );
  }
}
