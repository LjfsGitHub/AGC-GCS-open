import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../config/app_theme.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 摇杆位置图形化显示组件（参考QGC实现）
/// 显示两个摇杆的位置：左摇杆（Roll/Pitch）和右摇杆（Throttle/Yaw）
class RcStickWidget extends StatelessWidget {
  final int rollValue; // Roll通道值 (1000-2000)
  final int pitchValue; // Pitch通道值 (1000-2000)
  final int throttleValue; // Throttle通道值 (1000-2000)
  final int yawValue; // Yaw通道值 (1000-2000)

  // 校准值（可选）
  final int? rollMin;
  final int? rollMax;
  final int? rollTrim;
  final int? pitchMin;
  final int? pitchMax;
  final int? pitchTrim;
  final int? throttleMin;
  final int? throttleMax;
  final int? throttleTrim;
  final int? yawMin;
  final int? yawMax;
  final int? yawTrim;

  final bool isCalibrating; // 是否正在校准
  final int? calibrationStep; // 校准步骤：1-10，null=不显示目标位置
  final bool showTargetPosition; // 是否显示目标位置指示
  final int rcMode; // 遥控器模式：1=日本手，2=美国手
  final String?
      currentCalibratingChannel; // 当前正在校准的通道名称：'throttle', 'yaw', 'pitch', 'roll', 'other'

  const RcStickWidget({
    super.key,
    required this.rollValue,
    required this.pitchValue,
    required this.throttleValue,
    required this.yawValue,
    this.rollMin,
    this.rollMax,
    this.rollTrim,
    this.pitchMin,
    this.pitchMax,
    this.pitchTrim,
    this.throttleMin,
    this.throttleMax,
    this.throttleTrim,
    this.yawMin,
    this.yawMax,
    this.yawTrim,
    this.isCalibrating = false,
    this.calibrationStep,
    this.showTargetPosition = false,
    this.rcMode = 2, // 默认美国手
    this.currentCalibratingChannel,
  });

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.panelBorder.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppText.ui('摇杆位置'),
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // 根据模式显示不同的摇杆布局
              if (rcMode == 2) ...[
                // 美国手（Mode 2）：左摇杆=油门+偏航，右摇杆=俯仰+横滚
                _buildStick(
                  context: context,
                  label: AppText.tr('左摇杆', 'Left stick'),
                  horizontalLabel: AppText.ui('偏航'),
                  verticalLabel: AppText.ui('油门'),
                  horizontalValue: yawValue,
                  verticalValue: throttleValue,
                  horizontalMin: yawMin,
                  horizontalMax: yawMax,
                  horizontalTrim: yawTrim,
                  verticalMin: throttleMin,
                  verticalMax: throttleMax,
                  verticalTrim: throttleTrim,
                  calibrationStep: calibrationStep,
                  showTargetPosition: showTargetPosition,
                  currentCalibratingChannel: currentCalibratingChannel,
                ),
                const SizedBox(width: 24),
                _buildStick(
                  context: context,
                  label: AppText.tr('右摇杆', 'Right stick'),
                  horizontalLabel: AppText.ui('横滚'),
                  verticalLabel: AppText.ui('俯仰'),
                  horizontalValue: rollValue,
                  verticalValue: pitchValue,
                  horizontalMin: rollMin,
                  horizontalMax: rollMax,
                  horizontalTrim: rollTrim,
                  verticalMin: pitchMin,
                  verticalMax: pitchMax,
                  verticalTrim: pitchTrim,
                  calibrationStep: calibrationStep,
                  showTargetPosition: showTargetPosition,
                  currentCalibratingChannel: currentCalibratingChannel,
                ),
              ] else ...[
                // 日本手（Mode 1）：左摇杆=俯仰+横滚，右摇杆=油门+偏航
                _buildStick(
                  context: context,
                  label: AppText.tr('左摇杆', 'Left stick'),
                  horizontalLabel: AppText.ui('横滚'),
                  verticalLabel: AppText.ui('俯仰'),
                  horizontalValue: rollValue,
                  verticalValue: pitchValue,
                  horizontalMin: rollMin,
                  horizontalMax: rollMax,
                  horizontalTrim: rollTrim,
                  verticalMin: pitchMin,
                  verticalMax: pitchMax,
                  verticalTrim: pitchTrim,
                  calibrationStep: calibrationStep,
                  showTargetPosition: showTargetPosition,
                  currentCalibratingChannel: currentCalibratingChannel,
                ),
                const SizedBox(width: 24),
                _buildStick(
                  context: context,
                  label: AppText.tr('右摇杆', 'Right stick'),
                  horizontalLabel: AppText.ui('偏航'),
                  verticalLabel: AppText.ui('油门'),
                  horizontalValue: yawValue,
                  verticalValue: throttleValue,
                  horizontalMin: yawMin,
                  horizontalMax: yawMax,
                  horizontalTrim: yawTrim,
                  verticalMin: throttleMin,
                  verticalMax: throttleMax,
                  verticalTrim: throttleTrim,
                  calibrationStep: calibrationStep,
                  showTargetPosition: showTargetPosition,
                  currentCalibratingChannel: currentCalibratingChannel,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStick({
    required BuildContext context,
    required String label,
    required String horizontalLabel,
    required String verticalLabel,
    required int horizontalValue,
    required int verticalValue,
    int? horizontalMin,
    int? horizontalMax,
    int? horizontalTrim,
    int? verticalMin,
    int? verticalMax,
    int? verticalTrim,
    int? calibrationStep,
    bool showTargetPosition = false,
    String? currentCalibratingChannel,
  }) {
    final glass = FrostedGlassTheme.of(context);
    // 将值转换为-1到1的范围（1500为中心）
    double normalizeValue(int value, int? min, int? max, int? trim) {
      // 不再限制值在1000-2000范围内，使用实际值
      final safeValue = value;

      // 在校准过程中，如果校准值无效或未完成，使用默认范围
      // 判断校准值是否有效：
      // 1. min < max（校准值必须有效，不能是初始化的极值）
      // 2. trim 值必须合理（在 min 和 max 之间，或trim为默认值1500且min/max还未更新）
      // 3. 如果正在校准但min/max还是初始值（min=2000, max=1000），说明校准还没开始，不使用校准值
      // 关键：即使正在校准，如果min/max还是初始状态，也要使用默认范围，否则显示会错误
      if (min != null && max != null && min < max) {
        // min和max已经初始化且有效
        final isInitialState = isCalibrating &&
            ((min == 2000 && max == 1000) || (min == 1000 && max == 2000));

        if (!isInitialState) {
          // 不是初始状态，使用校准后的范围
          // 注意：trim可能还没有更新（还是1500），但如果min和max已经更新了，就使用它们
          final effectiveTrim = trim ?? 1500;

          // 确保trim在min和max之间（或接近）
          final clampedTrim = effectiveTrim.clamp(min, max).toDouble();

          if (safeValue <= clampedTrim) {
            final range = clampedTrim - min;
            if (range > 0) {
              return -1.0 + 2.0 * (safeValue - min) / range;
            }
          } else {
            final range = max - clampedTrim;
            if (range > 0) {
              return 1.0 - 2.0 * (max - safeValue) / range;
            }
          }
        }
      }

      // 使用默认范围（1000-2000，1500为中心）
      // 如果值超出范围，使用动态扩展的范围来归一化，确保能显示所有值
      const defaultMin = 1000;
      const defaultMax = 2000;
      const defaultCenter = 1500;

      // 动态计算实际范围（包含当前值）
      final actualMin = safeValue < defaultMin ? safeValue : defaultMin;
      final actualMax = safeValue > defaultMax ? safeValue : defaultMax;
      final actualRange = actualMax - actualMin;

      if (actualRange > 0) {
        // 归一化到-1到1范围，但允许超出以显示极值
        final normalized = ((safeValue - defaultCenter) / (actualRange / 2.0));
        // 允许超出-1到1的范围，但限制在合理范围内
        return normalized.clamp(-2.0, 2.0);
      }

      // 如果范围无效，返回0（中心位置）
      return 0.0;
    }

    final hNormalized = normalizeValue(
            horizontalValue, horizontalMin, horizontalMax, horizontalTrim)
        .clamp(-1.0, 1.0);
    final vNormalized =
        normalizeValue(verticalValue, verticalMin, verticalMax, verticalTrim)
            .clamp(-1.0, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 120,
          height: 120,
          child: CustomPaint(
            painter: StickPainter(
              horizontalValue: hNormalized,
              verticalValue: vNormalized,
              horizontalLabel: horizontalLabel,
              verticalLabel: verticalLabel,
              labelColor: glass.textPrimary,
              isCalibrating: isCalibrating,
              showTrim: isCalibrating &&
                  horizontalTrim != null &&
                  verticalTrim != null,
              calibrationStep: calibrationStep,
              showTargetPosition: showTargetPosition,
              currentCalibratingChannel: currentCalibratingChannel,
            ),
          ),
        ),
        const SizedBox(height: 8),
        // 显示数值
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$horizontalLabel: $horizontalValue',
              style: TextStyle(color: glass.textSecondary, fontSize: AgcType.micro),
            ),
            const SizedBox(height: 2),
            Text(
              '$verticalLabel: $verticalValue',
              style: TextStyle(color: glass.textSecondary, fontSize: AgcType.micro),
            ),
          ],
        ),
      ],
    );
  }
}

class StickPainter extends CustomPainter {
  final double horizontalValue; // -1.0 到 1.0
  final double verticalValue; // -1.0 到 1.0
  final String horizontalLabel;
  final String verticalLabel;
  final bool isCalibrating;
  final bool showTrim;
  final int? calibrationStep; // 1-10
  final bool showTargetPosition; // 是否显示目标位置
  final String?
      currentCalibratingChannel; // 当前正在校准的通道：'throttle', 'yaw', 'pitch', 'roll', 'other'
  final Color labelColor;

  StickPainter({
    required this.horizontalValue,
    required this.verticalValue,
    required this.horizontalLabel,
    required this.verticalLabel,
    required this.labelColor,
    this.isCalibrating = false,
    this.showTrim = false,
    this.calibrationStep,
    this.showTargetPosition = false,
    this.currentCalibratingChannel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 10;

    // 绘制背景圆
    final backgroundPaint = Paint()
      ..color = Colors.white.withOpacity(0.1)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, backgroundPaint);

    // 绘制边框
    final borderPaint = Paint()
      ..color = Colors.white.withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, radius, borderPaint);

    // 绘制十字线（中心线）
    final linePaint = Paint()
      ..color = Colors.white.withOpacity(0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      linePaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      linePaint,
    );

    // 绘制刻度（四个方向）
    final tickPaint = Paint()
      ..color = Colors.white.withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    // 水平刻度
    for (int i = -1; i <= 1; i++) {
      if (i == 0) continue; // 跳过中心线
      final x = center.dx + i * radius * 0.5;
      canvas.drawLine(
        Offset(x, center.dy - 5),
        Offset(x, center.dy + 5),
        tickPaint,
      );
    }

    // 垂直刻度
    for (int i = -1; i <= 1; i++) {
      if (i == 0) continue; // 跳过中心线
      final y = center.dy + i * radius * 0.5;
      canvas.drawLine(
        Offset(center.dx - 5, y),
        Offset(center.dx + 5, y),
        tickPaint,
      );
    }

    // 绘制摇杆位置点（校准模式下不显示实际位置，只显示红色指引）
    if (!isCalibrating) {
      final stickX = center.dx + horizontalValue * radius * 0.8;
      final stickY = center.dy - verticalValue * radius * 0.8; // 注意：Y轴向上为正

      // 摇杆位置圆
      final stickPaint = Paint()
        ..color = Colors.blue
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(stickX, stickY), 6, stickPaint);

      // 摇杆位置边框
      final stickBorderPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawCircle(Offset(stickX, stickY), 6, stickBorderPaint);

      // 从中心到摇杆位置的线
      final lineToStickPaint = Paint()
        ..color = Colors.blue.withOpacity(0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      canvas.drawLine(center, Offset(stickX, stickY), lineToStickPaint);
    }

    // 绘制目标位置指示（校准步骤）
    if (showTargetPosition &&
        calibrationStep != null &&
        currentCalibratingChannel != null) {
      // 判断当前摇杆是否正在校准
      bool isCurrentStick = false;
      bool isMinStep = (calibrationStep! % 2 == 1); // 奇数步骤是最小，偶数步骤是最大

      // 根据模式和当前校准通道判断是否显示目标位置
      if (currentCalibratingChannel == 'throttle' && verticalLabel == '油门') {
        isCurrentStick = true;
      } else if (currentCalibratingChannel == 'yaw' &&
          horizontalLabel == '偏航') {
        isCurrentStick = true;
      } else if (currentCalibratingChannel == 'pitch' &&
          verticalLabel == '俯仰') {
        isCurrentStick = true;
      } else if (currentCalibratingChannel == 'roll' &&
          horizontalLabel == '横滚') {
        isCurrentStick = true;
      } else if (currentCalibratingChannel == 'other') {
        // 其他通道校准时不显示目标位置
        isCurrentStick = false;
      }

      if (isCurrentStick) {
        double targetH = 0.0;
        double targetV = 0.0;
        Color targetColor = Colors.green;
        String targetText = '';

        if (isMinStep) {
          // 最小位置：根据通道方向确定位置
          if (currentCalibratingChannel == 'throttle' &&
              verticalLabel == '油门') {
            targetV = -1.0; // 油门最小在下方
            targetH = 0.0;
          } else if (currentCalibratingChannel == 'yaw' &&
              horizontalLabel == '偏航') {
            targetH = -1.0; // 偏航最小在左侧
            targetV = 0.0;
          } else if (currentCalibratingChannel == 'pitch' &&
              verticalLabel == '俯仰') {
            targetV = -1.0; // 俯仰最小在下方
            targetH = 0.0;
          } else if (currentCalibratingChannel == 'roll' &&
              horizontalLabel == '横滚') {
            targetH = -1.0; // 横滚最小在左侧
            targetV = 0.0;
          }
          targetColor = Colors.red;
          targetText = AppText.ui('最小');
        } else {
          // 最大位置
          if (currentCalibratingChannel == 'throttle' &&
              verticalLabel == '油门') {
            targetV = 1.0; // 油门最大在上方
            targetH = 0.0;
          } else if (currentCalibratingChannel == 'yaw' &&
              horizontalLabel == '偏航') {
            targetH = 1.0; // 偏航最大在右侧
            targetV = 0.0;
          } else if (currentCalibratingChannel == 'pitch' &&
              verticalLabel == '俯仰') {
            targetV = 1.0; // 俯仰最大在上方
            targetH = 0.0;
          } else if (currentCalibratingChannel == 'roll' &&
              horizontalLabel == '横滚') {
            targetH = 1.0; // 横滚最大在右侧
            targetV = 0.0;
          }
          targetColor = Colors.green;
          targetText = AppText.ui('最大');
        }

        final targetX = center.dx + targetH * radius * 0.8;
        final targetY = center.dy - targetV * radius * 0.8;

        // 绘制目标位置指示器（更明显的标识）
        // 1. 绘制外圈（大圆，半透明）
        final targetOuterPaint = Paint()
          ..color = targetColor.withOpacity(0.3)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(Offset(targetX, targetY), 15, targetOuterPaint);

        // 2. 绘制中圈（中等圆，半透明）
        final targetMiddlePaint = Paint()
          ..color = targetColor.withOpacity(0.5)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(Offset(targetX, targetY), 10, targetMiddlePaint);

        // 3. 绘制内圈（小圆，实心）
        final targetInnerPaint = Paint()
          ..color = targetColor
          ..style = PaintingStyle.fill;
        canvas.drawCircle(Offset(targetX, targetY), 6, targetInnerPaint);

        // 4. 绘制目标位置边框（白色边框，更明显）
        final targetBorderPaint = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2;
        canvas.drawCircle(Offset(targetX, targetY), 15, targetBorderPaint);

        // 5. 绘制目标位置文本（在指示器旁边）
        final targetTextStyle = TextStyle(
          color: targetColor,
          fontSize: AgcType.micro,
          fontWeight: FontWeight.bold,
        );
        final targetTextPainter = TextPainter(
          text: TextSpan(text: targetText, style: targetTextStyle),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        );
        targetTextPainter.layout();
        // 文本位置：在指示器上方
        final textOffsetY = targetY - 25;
        targetTextPainter.paint(
          canvas,
          Offset(targetX - targetTextPainter.width / 2,
              textOffsetY - targetTextPainter.height / 2),
        );
      }
    }

    // 绘制标签
    final textStyle = TextStyle(
      color: labelColor,
      fontSize: AgcType.micro,
      fontWeight: FontWeight.bold,
    );
    final textPainter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    );

    // 左标签（Roll）
    textPainter.text = TextSpan(text: horizontalLabel, style: textStyle);
    textPainter.layout();
    textPainter.paint(canvas,
        Offset(center.dx - radius + 5, center.dy - textPainter.height / 2));

    // 右标签
    textPainter.text = TextSpan(text: horizontalLabel, style: textStyle);
    textPainter.layout();
    textPainter.paint(
        canvas,
        Offset(center.dx + radius - textPainter.width - 5,
            center.dy - textPainter.height / 2));

    // 上标签（Pitch）
    textPainter.text = TextSpan(text: verticalLabel, style: textStyle);
    textPainter.layout();
    textPainter.paint(canvas,
        Offset(center.dx - textPainter.width / 2, center.dy - radius + 5));

    // 下标签
    textPainter.text = TextSpan(text: verticalLabel, style: textStyle);
    textPainter.layout();
    textPainter.paint(
        canvas,
        Offset(center.dx - textPainter.width / 2,
            center.dy + radius - textPainter.height - 5));
  }

  @override
  bool shouldRepaint(StickPainter oldDelegate) {
    return oldDelegate.horizontalValue != horizontalValue ||
        oldDelegate.verticalValue != verticalValue ||
        oldDelegate.isCalibrating != isCalibrating ||
        oldDelegate.calibrationStep != calibrationStep ||
        oldDelegate.showTargetPosition != showTargetPosition ||
        oldDelegate.labelColor != labelColor;
  }
}
