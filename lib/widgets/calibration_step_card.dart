import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'unit_input_field.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 校准步骤状态
enum CalibrationStepStatus {
  pending, // 等待中（灰色）
  current, // 当前步骤（高亮边框）
  completed, // 已完成（绿色勾选）
}

/// 分步校准卡片
/// 带①②③④步骤引导的校准卡片，参考竞品右侧校准区设计
class CalibrationStepCard extends StatelessWidget {
  final int stepNumber; // 步骤编号 1-4
  final String title;
  final String? subtitle; // 副标题（如"计算过"）
  final double? currentValue; // 当前值（只读显示）
  final String? inputUnit; // 输入单位（如 V, A）
  final double? inputValue; // 用户输入值
  final String? calculatedValue; // 计算结果显示（如 "11.05"）
  final String? calculatedUnit; // 计算结果单位
  /// 为 true 时用可编辑输入框替代只读「计算结果」（如电压倍率、安培每伏可直接填已知值）
  final bool editableCalculatedResult;
  final double? calculatedInputValue;
  final ValueChanged<double?>? onCalculatedInputChanged;
  final String? calculatedInputHint;
  final String calculatedInputUnit;
  final int calculatedDecimalPlaces;
  final CalibrationStepStatus status;
  final ValueChanged<double?>? onInputChanged; // 输入变化回调
  final VoidCallback? onApply; // Apply按钮回调
  final bool showApplyButton;
  final String? hintText;

  const CalibrationStepCard({
    super.key,
    required this.stepNumber,
    required this.title,
    this.subtitle,
    this.currentValue,
    this.inputUnit,
    this.inputValue,
    this.calculatedValue,
    this.calculatedUnit,
    this.editableCalculatedResult = false,
    this.calculatedInputValue,
    this.onCalculatedInputChanged,
    this.calculatedInputHint,
    this.calculatedInputUnit = '',
    this.calculatedDecimalPlaces = 2,
    this.status = CalibrationStepStatus.pending,
    this.onInputChanged,
    this.onApply,
    this.showApplyButton = false,
    this.hintText,
  });

  String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);

    // 根据状态确定颜色
    final borderColor = switch (status) {
      CalibrationStepStatus.current => Colors.blue.withOpacity(0.5),
      CalibrationStepStatus.completed => Colors.green.withOpacity(0.5),
      _ => glass.panelBorder.withOpacity(0.2),
    };

    final accentColor = switch (status) {
      CalibrationStepStatus.current => Colors.blue,
      CalibrationStepStatus.completed => Colors.green,
      _ => glass.textSecondary,
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.panelBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: borderColor,
            width: status == CalibrationStepStatus.current ? 1.5 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 标题行：圆圈数字 + 标题 + 副标题
          Row(
            children: [
              // 圆圈数字
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: status == CalibrationStepStatus.completed
                      ? Colors.green
                      : accentColor,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: status == CalibrationStepStatus.completed
                      ? const Icon(
                          Icons.check,
                          color: Colors.white,
                          size: 16,
                        )
                      : Text(
                          _numberToCircle(stepNumber),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: AgcType.bodySmall,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 8),
              // 标题
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              // 副标题（如"计算过"）
              if (subtitle != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: glass.controlBackground,
                    borderRadius: BorderRadius.circular(AgcRadius.xs),
                  ),
                  child: Text(
                    subtitle!,
                    style: TextStyle(
                      color: glass.textSecondary,
                      fontSize: AgcType.micro,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // 内容区
          if (currentValue != null) ...[
            // 显示当前值（只读）
            Row(
              children: [
                Text(
                  _t(context, zh: '当前值: ', en: 'Current: '),
                  style: TextStyle(
                    color: glass.textSecondary,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
                Text(
                  '${currentValue!.toStringAsFixed(2)} ${inputUnit ?? ''}',
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],

          // 输入区（如果有输入单位）
          if (inputUnit != null) ...[
            UnitInputField(
              value: inputValue,
              unit: inputUnit!,
              hint: hintText ?? _t(context, zh: '请输入测量值', en: 'Enter measured value'),
              onChanged: onInputChanged,
              decimalPlaces: 2,
            ),
            const SizedBox(height: 8),
          ],

          // 计算结果：可编辑（已知数值）或只读文本
          if (editableCalculatedResult) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  _t(context, zh: '计算值: ', en: 'Calculated: '),
                  style: TextStyle(
                    color: glass.textSecondary,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
                Expanded(
                  child: UnitInputField(
                    value: calculatedInputValue,
                    unit: calculatedInputUnit,
                    hint: calculatedInputHint ??
                        _t(context,
                            zh: AppText.ui('计算值或手动输入'),
                            en: 'Calculated value or manual input'),
                    onChanged: onCalculatedInputChanged,
                    // 始终可编辑：pending/已完成也可改已知倍率；避免仅「当前步骤」才可点导致误以为无法输入
                    enabled: true,
                    syncValueOnTextChange: true,
                    decimalPlaces: calculatedDecimalPlaces,
                    minValue: 0,
                    maxValue: 1e9,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ] else if (calculatedValue != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: glass.controlBackground,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Text(
                    _t(context, zh: '计算值: ', en: 'Calculated: '),
                    style: TextStyle(
                      color: glass.textSecondary,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      calculatedValue!,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (calculatedUnit != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        calculatedUnit!,
                        style: TextStyle(
                          color: glass.textSecondary,
                          fontSize: AgcType.bodySmall,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Apply按钮（如果需要）
          if (showApplyButton && onApply != null)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                // 由父级控制 showApplyButton；显示时即可点（含完成后改数再Apply）
                onPressed: onApply,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: glass.controlBackground,
                  disabledForegroundColor: glass.textSecondary,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                child: Text(
                  _t(context, zh: '应用', en: 'Apply'),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 数字转圆圈符号 ①②③④
  String _numberToCircle(int number) {
    const circles = ['①', '②', '③', '④', '⑤', '⑥', '⑦', '⑧', '⑨'];
    return number >= 1 && number <= 9 ? circles[number - 1] : '$number';
  }
}
