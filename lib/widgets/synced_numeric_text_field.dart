import 'package:flutter/material.dart';

/// 与外部 [int] 同步的整数输入框：在 [State] 内持有 [TextEditingController]，
/// 避免父组件每次 rebuild 新建控制器导致无法编辑、数值被刷回或泄漏。
class SyncedIntTextField extends StatefulWidget {
  const SyncedIntTextField({
    super.key,
    required this.value,
    required this.onChanged,
    this.min,
    this.max,
    required this.decoration,
    required this.style,
    this.keyboardType = TextInputType.number,
    this.textAlign = TextAlign.start,
    this.textAlignVertical,
  });

  final int value;
  final int? min;
  final int? max;
  final ValueChanged<int> onChanged;
  final InputDecoration decoration;
  final TextStyle style;
  final TextInputType keyboardType;
  final TextAlign textAlign;
  final TextAlignVertical? textAlignVertical;

  @override
  State<SyncedIntTextField> createState() => _SyncedIntTextFieldState();
}

class _SyncedIntTextFieldState extends State<SyncedIntTextField> {
  late TextEditingController _controller;
  late FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.toString());
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) {
      _commit();
    }
  }

  /// 与原先内联 [TextEditingController] 逻辑一致：`tryParse ?? value`，再校验 min/max。
  void _commit() {
    final newValue = int.tryParse(_controller.text.trim()) ?? widget.value;
    if (widget.min != null && newValue < widget.min!) return;
    if (widget.max != null && newValue > widget.max!) return;
    widget.onChanged(newValue);
  }

  @override
  void didUpdateWidget(SyncedIntTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && oldWidget.value != widget.value) {
      final t = widget.value.toString();
      if (_controller.text != t) {
        _controller.text = t;
      }
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      keyboardType: widget.keyboardType,
      style: widget.style,
      textAlign: widget.textAlign,
      textAlignVertical: widget.textAlignVertical,
      decoration: widget.decoration,
      onSubmitted: (_) => _commit(),
    );
  }
}

/// 与外部 [double] 同步的小数输入框（如磁偏角），行为同上。
class SyncedDoubleTextField extends StatefulWidget {
  const SyncedDoubleTextField({
    super.key,
    required this.value,
    required this.fractionDigits,
    required this.onChanged,
    required this.decoration,
    required this.style,
    this.keyboardType = const TextInputType.numberWithOptions(decimal: true),
  });

  final double value;
  final int fractionDigits;
  final ValueChanged<double> onChanged;
  final InputDecoration decoration;
  final TextStyle style;
  final TextInputType keyboardType;

  @override
  State<SyncedDoubleTextField> createState() => _SyncedDoubleTextFieldState();
}

class _SyncedDoubleTextFieldState extends State<SyncedDoubleTextField> {
  late TextEditingController _controller;
  late FocusNode _focusNode;

  String _format(double v) {
    return v.toStringAsFixed(widget.fractionDigits);
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _format(widget.value));
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) {
      _commit();
    }
  }

  void _commit() {
    final parsed = double.tryParse(_controller.text.trim());
    if (parsed != null) {
      widget.onChanged(parsed);
    }
  }

  @override
  void didUpdateWidget(SyncedDoubleTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && (widget.value - oldWidget.value).abs() > 1e-9) {
      final t = _format(widget.value);
      if (_controller.text != t) {
        _controller.text = t;
      }
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      keyboardType: widget.keyboardType,
      style: widget.style,
      decoration: widget.decoration,
      onSubmitted: (_) => _commit(),
    );
  }
}
