import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum MissionPlanningLayoutClass {
  compactLandscape,
  mediumLandscape,
  expandedLandscape,
}

/// 与主界面「手机横屏紧凑」、任务规划右侧栏叠层策略共用同一阈值。
const double kMissionPlanningCompactShortSideDp = 500.0;

class MissionPlanningLayoutSpec {
  final MissionPlanningLayoutClass layoutClass;
  final Size screenSize;

  const MissionPlanningLayoutSpec({
    required this.layoutClass,
    required this.screenSize,
  });

  static MissionPlanningLayoutSpec of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final shortSide = math.min(size.width, size.height);
    final layoutClass = shortSide < kMissionPlanningCompactShortSideDp
        ? MissionPlanningLayoutClass.compactLandscape
        : shortSide < 900
            ? MissionPlanningLayoutClass.mediumLandscape
            : MissionPlanningLayoutClass.expandedLandscape;
    return MissionPlanningLayoutSpec(
        layoutClass: layoutClass, screenSize: size);
  }

  bool get isCompactLandscape =>
      layoutClass == MissionPlanningLayoutClass.compactLandscape;

  bool get isMediumLandscape =>
      layoutClass == MissionPlanningLayoutClass.mediumLandscape;

  bool get isExpandedLandscape =>
      layoutClass == MissionPlanningLayoutClass.expandedLandscape;

  double rightPanelWidth() {
    if (isCompactLandscape) {
      return (screenSize.width * 0.78).clamp(230.0, 300.0);
    }
    if (isMediumLandscape) {
      return (screenSize.width * 0.29).clamp(260.0, 350.0);
    }
    return (screenSize.width * 0.25).clamp(280.0, 420.0);
  }

  double mapSettingsDialogWidth() {
    if (isCompactLandscape) {
      return (screenSize.width * 0.9).clamp(320.0, 520.0);
    }
    if (isMediumLandscape) {
      return (screenSize.width * 0.62).clamp(360.0, 620.0);
    }
    return (screenSize.width * 0.46).clamp(400.0, 700.0);
  }

  bool get useOverlayRightDrawer => isCompactLandscape;
}
