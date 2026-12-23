import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../theme/agc_tokens.dart';

/// 带单位后缀的输入框
/// 右侧显示单位标签，用于电压、电流等参数输入
/// 参考竞品：输入框 + 单位V/A的布局
class UnitInputField extends StatefulWidget {
  final double? value;
  final String unit;
  final String? hint;
  final ValueChanged<double?>? onChanged;
  final bool enabled;
  final bool isDouble;
  final int decimalPlaces;
  final double minValue;
  final double maxValue;

  /// 为 true 时，输入过程中只要文本能解析成数字就回调 [onChanged]，便于未失焦就点「Apply」
  final bool syncValueOnTextChange;

  const UnitInputField({
    super.key,
    this.value,
    required this.unit,
    this.hint,
    this.onChanged,
    this.enabled = true,
    this.isDouble = true,
    this.decimalPlaces = 2,
    this.minValue = double.negativeInfinity,
    this.maxValue = double.infinity,
    this.syncValueOnTextChange = false,
  });

  @override
  State<UnitInputField> createState() => _UnitInputFieldState();
}

class _UnitInputFieldState extends State<UnitInputField> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _isEditing = false;

  bool _sameValue(double? a, double? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return a == b;
    if (widget.isDouble) {
      final tol = 1e-9 * (1.0 + a.abs()).clamp(1.0, 1e12);
      return (a - b).abs() <= tol;
    }
    return a == b;
  }

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChange);
    _controller = TextEditingController(
      text: widget.value != null
          ? widget.isDouble
              ? widget.value!.toStringAsFixed(widget.decimalPlaces)
              : widget.value!.toInt().toString()
          : '',
    );
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      if (!_isEditing) setState(() => _isEditing = true);
    }
  }

  /// 输入过程中同步到父级（仅 [syncValueOnTextChange] 时）
  void _emitStreamingIfNeeded(String text) {
    if (!widget.syncValueOnTextChange || widget.onChanged == null) return;
    final t = text.trim();
    if (t.isEmpty) {
      widget.onChanged?.call(null);
      return;
    }
    // 明显未写完的小数/符号不回调，避免疯狂 setState
    if (t == '-' || t == '+' || t == '.' || t == '-.' || t == '+.') return;
    final parsed =
        widget.isDouble ? double.tryParse(t) : int.tryParse(t)?.toDouble();
    if (parsed != null) {
      widget.onChanged?.call(parsed.clamp(widget.minValue, widget.maxValue));
    }
  }

  @override
  void didUpdateWidget(UnitInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 持有焦点时绝不从外部覆盖 controller，避免遥测重建把正在输入的内容冲掉
    if (_focusNode.hasFocus) return;
    // 外部值变化时更新（如果不在编辑中）；double 用近似相等，避免遥测抖动每帧清空输入
    if (!_isEditing && !_sameValue(widget.value, oldWidget.value)) {
      _controller.text = widget.value != null
          ? widget.isDouble
              ? widget.value!.toStringAsFixed(widget.decimalPlaces)
              : widget.value!.toInt().toString()
          : '';
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleSubmit(String value) {
    if (value.isEmpty) {
      widget.onChanged?.call(null);
      setState(() => _isEditing = false);
      return;
    }

    final parsed = widget.isDouble
        ? double.tryParse(value)
        : int.tryParse(value)?.toDouble();
    if (parsed != null) {
      final clamped = parsed.clamp(widget.minValue, widget.maxValue);
      if ((clamped - parsed).abs() > 0.0001) {
        // 如果被截断了，更新显示
        _controller.text = widget.isDouble
            ? clamped.toStringAsFixed(widget.decimalPlaces)
            : clamped.toInt().toString();
      }
      widget.onChanged?.call(clamped);
    } else {
      // 解析失败，恢复原值
      _controller.text = widget.value != null
          ? widget.isDouble
              ? widget.value!.toStringAsFixed(widget.decimalPlaces)
              : widget.value!.toInt().toString()
          : '';
    }
    setState(() => _isEditing = false);
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: _isEditing && widget.enabled
            ? Border.all(color: Colors.blue.withOpacity(0.5), width: 1.5)
            : Border.all(color: glass.panelBorder.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          // 输入框
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              enabled: widget.enabled,
              keyboardType: widget.isDouble
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.number,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: widget.enabled ? glass.textPrimary : glass.textSecondary,
                fontSize: 14,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                hintText: widget.hint,
                hintStyle: TextStyle(
                  color: glass.textSecondary.withOpacity(0.5),
                  fontSize: 14,
                ),
                border: InputBorder.none,
              ),
              onChanged: (String text) {
                if (!_isEditing) setState(() => _isEditing = true);
                _emitStreamingIfNeeded(text);
              },
              onTap: () {
                setState(() => _isEditing = true);
                // 选中全部
                _controller.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: _controller.text.length,
                );
              },
              onSubmitted: _handleSubmit,
              onTapOutside: (_) => _handleSubmit(_controller.text),
              onEditingComplete: () => _handleSubmit(_controller.text),
            ),
          ),
          // 单位标签
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: glass.panelBackground.withOpacity(0.5),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
            ),
            child: Text(
              widget.unit,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
