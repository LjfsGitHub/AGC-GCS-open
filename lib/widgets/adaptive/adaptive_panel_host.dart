import 'package:flutter/material.dart';

import '../../config/app_breakpoints.dart';

class AdaptivePanelHost extends StatelessWidget {
  const AdaptivePanelHost({
    super.key,
    required this.content,
    required this.panel,
    this.panelWidth = 300,
    this.phoneUseOverlay = true,
  });

  final Widget content;
  final Widget panel;
  final double panelWidth;
  final bool phoneUseOverlay;

  @override
  Widget build(BuildContext context) {
    if (AppBreakpoints.isPhone(context)) {
      if (!phoneUseOverlay) return panel;
      return Stack(
        children: [
          content,
          Positioned.fill(child: panel),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: content),
        SizedBox(width: panelWidth, child: panel),
      ],
    );
  }
}
