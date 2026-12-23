import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../theme/agc_tokens.dart';

/// 步进器输入控件
/// 带 - 和 + 按钮的数值调节器，用于电池容量等参数
/// 参考竞品：- [数值] + 的布局
class StepperInput extends StatefulWidget {
  final int value;
  final int minValue;
  final int maxValue;
  final int step;
  final String unit;
  final ValueChanged<int>? onChanged;
  final bool enabled;

  const StepperInput({
    super.key,
    required this.value,
    this.minValue = 0,
    this.maxValue = 99999,
    this.step = 100,
    this.unit = '',
    this.onChanged,
    this.enabled = true,
  });

  @override
  State<StepperInput> createState() => _StepperInputState();
}

class _StepperInputState extends State<StepperInput> {
  late TextEditingController _controller;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.toString());
  }

  @override
  void didUpdateWidget(StepperInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && !_isEditing) {
      _controller.text = widget.value.toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _decrement() {
    final newValue =
        (widget.value - widget.step).clamp(widget.minValue, widget.maxValue);
    if (newValue != widget.value) {
      widget.onChanged?.call(newValue);
    }
  }

  void _increment() {
    final newValue =
        (widget.value + widget.step).clamp(widget.minValue, widget.maxValue);
    if (newValue != widget.value) {
      widget.onChanged?.call(newValue);
    }
  }

  void _handleSubmit(String value) {
    final parsed = int.tryParse(value);
    if (parsed != null) {
      final clamped = parsed.clamp(widget.minValue, widget.maxValue);
      if (clamped != widget.value) {
        widget.onChanged?.call(clamped);
      }
      _controller.text = clamped.toString();
    } else {
      _controller.text = widget.value.toString();
    }
    setState(() => _isEditing = false);
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 减号按钮
        _buildButton(
          icon: Icons.remove,
          onPressed: widget.enabled && widget.value > widget.minValue
              ? _decrement
              : null,
          glass: glass,
        ),
        const SizedBox(width: 8),
        // 数值显示/编辑区
        GestureDetector(
          onTap: widget.enabled
              ? () {
                  setState(() => _isEditing = true);
                  // 选中全部文本
                  _controller.selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: _controller.text.length,
                  );
                }
              : null,
          child: Container(
            constraints: const BoxConstraints(minWidth: 60),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: glass.controlBackground,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: _isEditing
                  ? Border.all(color: Colors.blue.withOpacity(0.5), width: 1.5)
                  : null,
            ),
            child: _isEditing && widget.enabled
                ? IntrinsicWidth(
                    child: TextField(
                      controller: _controller,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                      ),
                      autofocus: true,
                      onSubmitted: _handleSubmit,
                      onTapOutside: (_) => _handleSubmit(_controller.text),
                    ),
                  )
                : Text(
                    widget.value.toString(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: widget.enabled
                          ? glass.textPrimary
                          : glass.textSecondary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
          ),
        ),
        const SizedBox(width: 8),
        // 加号按钮
        _buildButton(
          icon: Icons.add,
          onPressed: widget.enabled && widget.value < widget.maxValue
              ? _increment
              : null,
          glass: glass,
        ),
        // 单位标签
        if (widget.unit.isNotEmpty) ...[
          const SizedBox(width: 8),
          Text(
            widget.unit,
            style: TextStyle(
              color: glass.textSecondary,
              fontSize: 14,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildButton({
    required IconData icon,
    required VoidCallback? onPressed,
    required FrostedGlassTheme glass,
  }) {
    final isEnabled = onPressed != null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: isEnabled
                ? glass.controlBackground
                : glass.controlBackground.withOpacity(0.5),
            shape: BoxShape.circle,
            border: Border.all(
              color: isEnabled
                  ? glass.panelBorder.withOpacity(0.3)
                  : glass.dividerColor,
              width: 1,
            ),
          ),
          child: Icon(
            icon,
            color: isEnabled ? glass.textPrimary : glass.textSecondary,
            size: 18,
          ),
        ),
      ),
    );
  }
}
