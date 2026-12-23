import 'package:flutter/material.dart';

import 'rc_primary_channels_around_sticks.dart';

/// 双摇杆主区通用行：左列 + 中列(可选) + 右列。
class SharedDualStickCenterRow extends StatelessWidget {
  const SharedDualStickCenterRow({
    super.key,
    required this.leftColumn,
    required this.rightColumn,
    this.centerColumn,
    this.sideGap = 6,
  });

  final Widget leftColumn;
  final Widget rightColumn;
  final Widget? centerColumn;
  final double sideGap;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.bottomLeft,
            child: leftColumn,
          ),
        ),
        SizedBox(width: sideGap),
        Expanded(
          child: centerColumn ?? const SizedBox.shrink(),
        ),
        SizedBox(width: sideGap),
        Expanded(
          child: Align(
            alignment: Alignment.bottomRight,
            child: rightColumn,
          ),
        ),
      ],
    );
  }
}

/// CH1-4 围绕双摇杆的通用主面板：统一外层 padding 与通道框参数。
class SharedStickChannelsPanel extends StatelessWidget {
  const SharedStickChannelsPanel({
    super.key,
    required this.chMicros,
    required this.stickHeight,
    required this.contentPadding,
    required this.leftColumn,
    required this.rightColumn,
    this.centerColumn,
    this.sideGap = 6,
    this.middleHeightExtra = 10,
    this.sideLabelWidth = 46,
    this.barThickness = 8,
    this.omitTopAndBottomHorizontalChannels = true,
    this.swapCh2Ch3Sides = true,
    this.sideSpacingToSticks = 20,
    this.darkTranslucentMapOverlay = true,
    this.sideVertBarTranslateXLeft = 0,
    this.sideVertBarTranslateXRight = 0,
    this.reverseFlags,
    this.onReverseTap,
    this.mavlinkPwmScale = false,
  });

  final List<int> chMicros;
  final double stickHeight;
  final EdgeInsetsGeometry contentPadding;
  final Widget leftColumn;
  final Widget rightColumn;
  final Widget? centerColumn;
  final double sideGap;
  final double middleHeightExtra;
  final double sideLabelWidth;
  final double barThickness;
  final bool omitTopAndBottomHorizontalChannels;
  final bool swapCh2Ch3Sides;
  final double sideSpacingToSticks;
  final bool darkTranslucentMapOverlay;
  final double sideVertBarTranslateXLeft;
  final double sideVertBarTranslateXRight;
  final List<bool>? reverseFlags;
  final ValueChanged<int>? onReverseTap;
  final bool mavlinkPwmScale;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: contentPadding,
        child: RcPrimaryChannelsAroundSticks(
          chMicros: chMicros,
          middleHeight: stickHeight + middleHeightExtra,
          sideLabelWidth: sideLabelWidth,
          barThickness: barThickness,
          omitTopAndBottomHorizontalChannels: omitTopAndBottomHorizontalChannels,
          swapCh2Ch3Sides: swapCh2Ch3Sides,
          sideSpacingToSticks: sideSpacingToSticks,
          darkTranslucentMapOverlay: darkTranslucentMapOverlay,
          sideVertBarTranslateXLeft: sideVertBarTranslateXLeft,
          sideVertBarTranslateXRight: sideVertBarTranslateXRight,
          reverseFlags: reverseFlags,
          onReverseTap: onReverseTap,
          mavlinkPwmScale: mavlinkPwmScale,
          center: SharedDualStickCenterRow(
            leftColumn: leftColumn,
            rightColumn: rightColumn,
            centerColumn: centerColumn,
            sideGap: sideGap,
          ),
        ),
      ),
    );
  }
}
