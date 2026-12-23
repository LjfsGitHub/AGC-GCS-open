import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';

/// CRSF 脉宽 → 条上填充比例（172…1811 → 0…1）。
double rcCrsfMicrosToNorm(int micros) {
  return ((micros - 172) / (1811 - 172)).clamp(0.0, 1.0);
}

/// ArduPilot MAVLink RC PWM → 条上填充比例（1000…2000 → 0…1）。
double rcMavlinkPwmToNorm(int pwm) {
  return ((pwm - 1000) / 1000.0).clamp(0.0, 1.0);
}

/// [mavlinkPwm] 为 true 时使用 1000–2000 刻度（MAVLink 虚拟摇杆）；否则 CRSF 172–1811（ELRS）。
double rcMicrosToBarNorm(int micros, {bool mavlinkPwm = false}) =>
    mavlinkPwm ? rcMavlinkPwmToNorm(micros) : rcCrsfMicrosToNorm(micros);

/// CH1–4 围绕双摇杆：上横滚、左俯仰、右油门、下偏航（与 [buildCrsf16ChannelsUs] 顺序一致）。
/// 中间行竖条与摇杆底对齐（[CrossAxisAlignment.end]），并略抬高竖条高度占比以贴近摇杆。
/// [swapCh2Ch3Sides] 为 true 时中间行为左 CH3、右 CH2，便于与美国手左油门右俯仰对齐。
///
/// 无 Tooltip / SegmentedButton / Slider，可放在 [MaterialApp.builder] 的 Stack 中。
///
/// 当同时传入 [joystickBarSpan] 与 [leftStick]、[rightStick] 时，启用「条轴长度 = 摇杆外径、紧贴圆盘」布局；
/// 否则使用 [center] 的传统整行横条布局。
class RcPrimaryChannelsAroundSticks extends StatelessWidget {
  /// 至少 4 个元素：ch0 横滚、ch1 俯仰、ch2 油门、ch3 偏航。
  final List<int> chMicros;

  /// 中间区域竖条参考高度（传统布局；紧凑布局时仍建议与摇杆区域高度一致）。
  final double middleHeight;

  /// 传统布局：左右两个 [VirtualJoystickStick] 等。
  final Widget? center;

  /// 紧凑布局：左右摇杆（通常各包在 [SizedBox.square] 内）。
  final Widget? leftStick;
  final Widget? rightStick;

  /// 摇杆外径 = CH 条主轴长度（横条宽度 / 竖条高度）。
  final double? joystickBarSpan;

  /// 长度为 4 时显示「反向」点按；与 [onReverseTap] 成对使用。
  final List<bool>? reverseFlags;

  /// 参数为通道索引 0…3。
  final ValueChanged<int>? onReverseTap;

  /// 竖条区域留给文字标签的宽度（传统布局）。
  final double sideLabelWidth;

  /// 横条高度 / 竖条厚度。
  final double barThickness;

  /// 为 true 时不绘制 CH1 / CH4 全宽横条（由外层在摇杆上方自行放置等宽横条）。
  final bool omitTopAndBottomHorizontalChannels;

  /// 为 true 时中间行左侧显示 CH3、右侧 CH2（贴近美国手：左杆油门/偏航、右杆俯仰/横滚）。
  final bool swapCh2Ch3Sides;

  /// CH2/CH3 竖条与中间摇杆列之间的水平间距（ELRS 与 CH4/摇杆间竖向 2px 等效对齐时可取 8～12）。
  final double sideSpacingToSticks;

  /// 为 true 时 CH 条轨道与标签使用「半透明黑底 + 亮字」，叠在地图上（如 [ElrsTransmitterControlOverlay]）。
  final bool darkTranslucentMapOverlay;

  /// 左侧 CH2/CH3 竖条水平平移（像素）；与中间摇杆列同向拖动时传入（如 ELRS 的 `_padOffsetLeft`）。
  final double sideVertBarTranslateXLeft;

  /// 右侧 CH2/CH3 竖条水平平移（像素）；与中间摇杆列同向拖动时传入（如 ELRS 的 `_padOffsetRight`）。
  final double sideVertBarTranslateXRight;

  /// true：通道值为 ArduPilot PWM 1000–2000（MAVLink 虚拟摇杆）；false：CRSF 172–1811（ELRS）。
  final bool mavlinkPwmScale;

  const RcPrimaryChannelsAroundSticks({
    super.key,
    required this.chMicros,
    required this.middleHeight,
    this.center,
    this.leftStick,
    this.rightStick,
    this.joystickBarSpan,
    this.reverseFlags,
    this.onReverseTap,
    this.sideLabelWidth = 56,
    this.barThickness = 10,
    this.omitTopAndBottomHorizontalChannels = false,
    this.swapCh2Ch3Sides = false,
    this.sideSpacingToSticks = 0,
    this.darkTranslucentMapOverlay = false,
    this.sideVertBarTranslateXLeft = 0,
    this.sideVertBarTranslateXRight = 0,
    this.mavlinkPwmScale = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final ch = chMicros.length >= 4
        ? chMicros
        : List<int>.filled(4, mavlinkPwmScale ? 1500 : 992);
    final D = joystickBarSpan;
    final rev = reverseFlags;
    final tight = D != null && D > 0 && leftStick != null && rightStick != null;

    if (tight) {
      return _TightSticksChannelsLayout(
        scheme: t,
        l10n: l10n,
        ch: ch,
        reverseFlags: rev,
        onReverseTap: onReverseTap,
        barThickness: barThickness,
        joystickDiameter: D,
        leftStick: leftStick!,
        rightStick: rightStick!,
      );
    }

    assert(center != null,
        'RcPrimaryChannelsAroundSticks: pass center, or joystickBarSpan with leftStick/rightStick.');
    // 竖条高度尽量贴近摇杆可视区（略小于 middleHeight，避免顶到外层 CH1/CH4）
    final barH = (middleHeight * 0.90).clamp(50.0, middleHeight);
    final omit = omitTopAndBottomHorizontalChannels;
    final swap23 = swapCh2Ch3Sides;
    final dark = darkTranslucentMapOverlay;
    final overlayTrack = dark ? Colors.black.withValues(alpha: 0.48) : null;
    final overlayLabel = dark ? Colors.white.withValues(alpha: 0.9) : null;

    final leftVert = SizedBox(
      width: sideLabelWidth + barThickness + 2,
      child: _verticalChannel(
        scheme: t,
        l10n: l10n,
        chLabel: swap23 ? 'CH3' : 'CH2',
        axisLabel: swap23 ? l10n.throttle : l10n.pitch,
        value: swap23 ? ch[2] : ch[1],
        barHeight: barH,
        barWidth: barThickness,
        reverse: rev != null && rev.length > (swap23 ? 2 : 1)
            ? rev[swap23 ? 2 : 1]
            : null,
        onReverse:
            onReverseTap != null ? () => onReverseTap!(swap23 ? 2 : 1) : null,
        barTrackColor: overlayTrack,
        labelColor: overlayLabel,
        darkMapOverlay: dark,
      ),
    );
    final rightVert = SizedBox(
      width: sideLabelWidth + barThickness + 2,
      child: _verticalChannel(
        scheme: t,
        l10n: l10n,
        chLabel: swap23 ? 'CH2' : 'CH3',
        axisLabel: swap23 ? l10n.pitch : l10n.throttle,
        value: swap23 ? ch[1] : ch[2],
        barHeight: barH,
        barWidth: barThickness,
        reverse: rev != null && rev.length > (swap23 ? 1 : 2)
            ? rev[swap23 ? 1 : 2]
            : null,
        onReverse:
            onReverseTap != null ? () => onReverseTap!(swap23 ? 1 : 2) : null,
        barTrackColor: overlayTrack,
        labelColor: overlayLabel,
        darkMapOverlay: dark,
        barOnLeadingSide: true,
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!omit)
          _horizontalChannel(
            scheme: t,
            l10n: l10n,
            chLabel: 'CH1',
            axisLabel: l10n.roll,
            value: ch[0],
            reverse: rev != null && rev.isNotEmpty ? rev[0] : null,
            onReverse: onReverseTap != null ? () => onReverseTap!(0) : null,
            thickness: barThickness,
            barTrackColor: overlayTrack,
            labelColor: overlayLabel,
            darkMapOverlay: dark,
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Transform.translate(
              offset: Offset(sideVertBarTranslateXLeft, 0),
              child: leftVert,
            ),
            if (sideSpacingToSticks > 0) SizedBox(width: sideSpacingToSticks),
            Expanded(child: center!),
            if (sideSpacingToSticks > 0) SizedBox(width: sideSpacingToSticks),
            Transform.translate(
              offset: Offset(sideVertBarTranslateXRight, 0),
              child: rightVert,
            ),
          ],
        ),
        if (!omit)
          _horizontalChannel(
            scheme: t,
            l10n: l10n,
            chLabel: 'CH4',
            axisLabel: l10n.yaw,
            value: ch[3],
            reverse: rev != null && rev.length > 3 ? rev[3] : null,
            onReverse: onReverseTap != null ? () => onReverseTap!(3) : null,
            thickness: barThickness,
            barTrackColor: overlayTrack,
            labelColor: overlayLabel,
            darkMapOverlay: dark,
          ),
      ],
    );
  }

  Widget _horizontalChannel({
    required ColorScheme scheme,
    required AppLocalizations l10n,
    required String chLabel,
    required String axisLabel,
    required int value,
    required bool? reverse,
    required VoidCallback? onReverse,
    required double thickness,
    Color? barTrackColor,
    Color? labelColor,
    bool darkMapOverlay = false,
  }) {
    final n = rcMicrosToBarNorm(value, mavlinkPwm: mavlinkPwmScale);
    final track =
        barTrackColor ?? scheme.surfaceContainerHighest.withValues(alpha: 0.75);
    final lbl = labelColor ?? scheme.onSurface.withValues(alpha: 0.92);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              '$chLabel ($axisLabel) $value',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: lbl,
                fontSize: AgcType.micro,
                height: 1.15,
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: n,
                minHeight: thickness,
                backgroundColor: track,
                color: scheme.primary.withValues(alpha: 0.82),
              ),
            ),
          ),
          if (reverse != null && onReverse != null) ...[
            const SizedBox(width: 4),
            _reverseInk(scheme, l10n, reverse, onReverse,
                darkMapOverlay: darkMapOverlay),
          ],
        ],
      ),
    );
  }

  Widget _verticalChannel({
    required ColorScheme scheme,
    required AppLocalizations l10n,
    required String chLabel,
    required String axisLabel,
    required int value,
    required double barHeight,
    required double barWidth,
    required bool? reverse,
    required VoidCallback? onReverse,
    Color? barTrackColor,
    Color? labelColor,
    bool darkMapOverlay = false,
    bool barOnLeadingSide = false,
  }) {
    final n = rcMicrosToBarNorm(value, mavlinkPwm: mavlinkPwmScale);
    final track =
        barTrackColor ?? scheme.surfaceContainerHighest.withValues(alpha: 0.75);
    final lbl = labelColor ?? scheme.onSurface.withValues(alpha: 0.92);
    final label = Expanded(
      child: Text(
        '$chLabel ($axisLabel)\n$value',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        textAlign: barOnLeadingSide ? TextAlign.left : TextAlign.right,
        style: TextStyle(
          color: lbl,
          fontSize: 9,
          height: 1.12,
        ),
      ),
    );
    final bar = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: barWidth,
          height: barHeight,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Stack(
              alignment: Alignment.bottomCenter,
              fit: StackFit.expand,
              children: [
                ColoredBox(color: track),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: n,
                    widthFactor: 1,
                    alignment: Alignment.bottomCenter,
                    child: ColoredBox(color: scheme.primary.withValues(alpha: 0.82)),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (reverse != null && onReverse != null) ...[
          const SizedBox(height: 4),
          _reverseInk(scheme, l10n, reverse, onReverse,
              darkMapOverlay: darkMapOverlay),
        ],
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: barOnLeadingSide
          ? [bar, const SizedBox(width: 2), label]
          : [label, const SizedBox(width: 2), bar],
    );
  }

  Widget _reverseInk(
      ColorScheme scheme, AppLocalizations l10n, bool value, VoidCallback onTap,
      {bool darkMapOverlay = false}) {
    final idleBg = darkMapOverlay
        ? Colors.black.withValues(alpha: 0.45)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.5);
    final idleFg = darkMapOverlay
        ? Colors.white.withValues(alpha: 0.88)
        : scheme.onSurface.withValues(alpha: 0.85);
    return Material(
      color: value ? scheme.primaryContainer : idleBg,
      borderRadius: BorderRadius.circular(AgcRadius.xs),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          child: Text(
            l10n.elrsReverse,
            style: TextStyle(
              fontSize: 9,
              color: value ? scheme.onPrimaryContainer : idleFg,
            ),
          ),
        ),
      ),
    );
  }
}

/// 与摇杆直径等宽的 CH1 / CH4 横条，置于对应摇杆列上方（摇杆本身布局不变）。
class RcPrimaryCompactHorizontalBar extends StatelessWidget {
  const RcPrimaryCompactHorizontalBar({
    super.key,
    required this.barWidth,
    required this.chLabel,
    required this.axisLabel,
    required this.value,
    this.barThickness = 8,
    this.reverse,
    this.onReverseTap,
    this.darkTranslucentMapOverlay = false,
    this.mavlinkPwmScale = false,
  });

  /// 与摇杆直径一致（通常取摇杆区域高度）。
  final double barWidth;

  final String chLabel;
  final String axisLabel;
  final int value;
  final double barThickness;
  final bool? reverse;
  final VoidCallback? onReverseTap;

  /// 与 [RcPrimaryChannelsAroundSticks.darkTranslucentMapOverlay] 一致：地图叠层半透明黑底。
  final bool darkTranslucentMapOverlay;

  /// true：value 为 PWM 1000–2000；false：CRSF 172–1811。
  final bool mavlinkPwmScale;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final n = rcMicrosToBarNorm(value, mavlinkPwm: mavlinkPwmScale);
    final revFlag = reverse;
    final dark = darkTranslucentMapOverlay;
    final trackBg = dark
        ? Colors.black.withValues(alpha: 0.48)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.75);
    final label = dark
        ? Colors.white.withValues(alpha: 0.9)
        : scheme.onSurface.withValues(alpha: 0.9);
    final revIdleBg = dark
        ? Colors.black.withValues(alpha: 0.45)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.5);
    final revIdleFg = dark
        ? Colors.white.withValues(alpha: 0.88)
        : scheme.onSurface.withValues(alpha: 0.85);
    return SizedBox(
      width: barWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            '$chLabel $axisLabel\n$value',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: label,
              fontSize: 9,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: barWidth,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: n,
                minHeight: barThickness,
                backgroundColor: trackBg,
                color: scheme.primary.withValues(alpha: 0.82),
              ),
            ),
          ),
          if (revFlag != null && onReverseTap != null) ...[
            const SizedBox(height: 4),
            Material(
              color: revFlag ? scheme.primaryContainer : revIdleBg,
              borderRadius: BorderRadius.circular(AgcRadius.xs),
              child: InkWell(
                onTap: onReverseTap,
                borderRadius: BorderRadius.circular(AgcRadius.xs),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    l10n.elrsReverse,
                    style: TextStyle(
                      fontSize: 8,
                      color: revFlag ? scheme.onPrimaryContainer : revIdleFg,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// CH1 左上、CH2 左缘、CH3 右缘、CH4 右下；横条宽 = 竖条高 = [joystickDiameter]。
class _TightSticksChannelsLayout extends StatelessWidget {
  const _TightSticksChannelsLayout({
    required this.scheme,
    required this.l10n,
    required this.ch,
    required this.reverseFlags,
    required this.onReverseTap,
    required this.barThickness,
    required this.joystickDiameter,
    required this.leftStick,
    required this.rightStick,
  });

  final ColorScheme scheme;
  final AppLocalizations l10n;
  final List<int> ch;
  final List<bool>? reverseFlags;
  final ValueChanged<int>? onReverseTap;
  final double barThickness;
  final double joystickDiameter;
  final Widget leftStick;
  final Widget rightStick;

  static const double _labelCol = 34;

  @override
  Widget build(BuildContext context) {
    final rev = reverseFlags;
    final D = joystickDiameter;

    Widget hBar(int chIdx, String chLabel, String axis) {
      final n = rcCrsfMicrosToNorm(ch[chIdx]);
      final r = rev;
      final reverse = r != null && r.length > chIdx ? r[chIdx] : null;
      final onRev = onReverseTap != null ? () => onReverseTap!(chIdx) : null;
      return SizedBox(
        width: D,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              '$chLabel $axis',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface.withValues(alpha: 0.88),
                fontSize: 9,
                height: 1.05,
              ),
            ),
            Text(
              '${ch[chIdx]}',
              maxLines: 1,
              style: TextStyle(
                color: scheme.onSurface.withValues(alpha: 0.75),
                fontSize: 8,
              ),
            ),
            const SizedBox(height: 2),
            ClipRRect(
              borderRadius: BorderRadius.circular(AgcRadius.xs),
              child: LinearProgressIndicator(
                value: n,
                minHeight: barThickness,
                backgroundColor:
                    scheme.surfaceContainerHighest.withValues(alpha: 0.72),
                color: scheme.primary.withValues(alpha: 0.88),
              ),
            ),
            if (reverse != null && onRev != null) ...[
              const SizedBox(height: 3),
              _TightReverseChip(
                  scheme: scheme, l10n: l10n, value: reverse, onTap: onRev),
            ],
          ],
        ),
      );
    }

    Widget vBar(int chIdx, String chLabel, String axis,
        {required bool labelOnLeft}) {
      final n = rcCrsfMicrosToNorm(ch[chIdx]);
      final r = reverseFlags;
      final reverse = r != null && r.length > chIdx ? r[chIdx] : null;
      final onRev = onReverseTap != null ? () => onReverseTap!(chIdx) : null;

      final bar = SizedBox(
        width: barThickness,
        height: D,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          child: Stack(
            alignment: Alignment.bottomCenter,
            fit: StackFit.expand,
            children: [
              ColoredBox(
                  color:
                      scheme.surfaceContainerHighest.withValues(alpha: 0.72)),
              Align(
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  heightFactor: n,
                  widthFactor: 1,
                  alignment: Alignment.bottomCenter,
                  child:
                      ColoredBox(color: scheme.primary.withValues(alpha: 0.88)),
                ),
              ),
            ],
          ),
        ),
      );

      final lab = SizedBox(
        width: _labelCol,
        child: Text(
          '$chLabel\n$axis\n${ch[chIdx]}',
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          textAlign: labelOnLeft ? TextAlign.right : TextAlign.left,
          style: TextStyle(
            color: scheme.onSurface.withValues(alpha: 0.86),
            fontSize: 8,
            height: 1.05,
          ),
        ),
      );

      final revRow = (reverse != null && onRev != null)
          ? _TightReverseChip(
              scheme: scheme, l10n: l10n, value: reverse, onTap: onRev)
          : const SizedBox.shrink();

      if (labelOnLeft) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [lab, const SizedBox(height: 3), revRow],
            ),
            const SizedBox(width: 2),
            bar,
          ],
        );
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          bar,
          const SizedBox(width: 2),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [lab, const SizedBox(height: 3), revRow],
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, c) {
        final minNeed = _labelCol +
            4 +
            barThickness +
            D +
            D +
            barThickness +
            4 +
            _labelCol +
            12;
        final core = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: Center(child: hBar(0, 'CH1', l10n.roll))),
                Expanded(child: Center(child: const SizedBox.shrink())),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      vBar(1, 'CH2', l10n.pitch, labelOnLeft: true),
                      const SizedBox(width: 3),
                      SizedBox(width: D, height: D, child: leftStick),
                    ],
                  ),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(width: D, height: D, child: rightStick),
                      const SizedBox(width: 3),
                      vBar(2, 'CH3', l10n.throttle, labelOnLeft: false),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: const SizedBox.shrink()),
                Expanded(child: Center(child: hBar(3, 'CH4', l10n.yaw))),
              ],
            ),
          ],
        );
        if (c.maxWidth < minNeed) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: minNeed),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: core,
              ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: core,
        );
      },
    );
  }
}

class _TightReverseChip extends StatelessWidget {
  const _TightReverseChip({
    required this.scheme,
    required this.l10n,
    required this.value,
    required this.onTap,
  });

  final ColorScheme scheme;
  final AppLocalizations l10n;
  final bool value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: value
          ? scheme.primaryContainer
          : scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(AgcRadius.xs),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Text(
            l10n.elrsReverse,
            style: TextStyle(
              fontSize: 8,
              color: value
                  ? scheme.onPrimaryContainer
                  : scheme.onSurface.withValues(alpha: 0.82),
            ),
          ),
        ),
      ),
    );
  }
}
