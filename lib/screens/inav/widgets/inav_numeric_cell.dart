import 'package:flutter/material.dart';

import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 表格里的数字输入单元格，等价于官方的
/// `<input type="number" min=… max=… step=…>`（`tabs/mixer.js:344-352`、
/// `tabs/outputs.js:277-290`）。
///
/// 为什么要自己实现而不是直接用 `TextFormField(initialValue:)`：
/// 1. **输入过程不能被打断**。父组件在每次 `onChanged` 后都会 `notifyListeners()`
///    重建表格；旧实现用 `ValueKey('num-$initial')` 让 key 随值变化，等于每敲一个
///    字符就把输入框整个换掉 —— 焦点与光标全丢，多位数根本敲不进去。
///    这里用 controller + 稳定 key，父级重建只做「受控同步」。
/// 2. **行内校验**。官方靠浏览器 min/max 只做提示、不做拦截；这里在**提交时**
///    （失焦 / 回车）才夹到 `[min, max]`，输入过程中仅在越界时把边框标红，
///    避免「边打字边改数字」这种反人类体验。
class InavNumericCell extends StatefulWidget {
  const InavNumericCell({
    super.key,
    required this.value,
    required this.onChanged,
    this.min,
    this.max,
    this.decimals = 0,
    this.width = 80,
    this.enabled = true,
    this.background,
    this.textStyle,
  });

  /// 外部（provider）当前值。
  final double value;

  /// 输入过程中每次都回调（未夹取）；失焦/回车时再回调一次夹取后的值。
  final ValueChanged<double> onChanged;

  final double? min;
  final double? max;

  /// 小数位数：官方 `step="1"` → 0，`step="0.001"` → 3。
  final int decimals;

  final double width;
  final bool enabled;

  /// 单元格底色（官方油门越界时把输入框背景涂成 orange，
  /// `tabs/mixer.js:540-546`）。
  final Color? background;

  final TextStyle? textStyle;

  @override
  State<InavNumericCell> createState() => _InavNumericCellState();
}

class _InavNumericCellState extends State<InavNumericCell> {
  late final TextEditingController _controller =
      TextEditingController(text: _format(widget.value));
  late final FocusNode _focus = FocusNode()..addListener(_onFocusChanged);
  bool _outOfRange = false;

  @override
  void didUpdateWidget(covariant InavNumericCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) return;
    // 有焦点时不覆盖用户正在敲的文本，避免光标跳动。
    if (_focus.hasFocus) return;
    final parsed = _parse(_controller.text);
    if (parsed == widget.value) return;
    _controller.text = _format(widget.value);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  String _format(double v) =>
      widget.decimals == 0 ? v.round().toString() : v.toStringAsFixed(widget.decimals);

  static double? _parse(String s) {
    final t = s.trim().replaceAll(',', '.');
    if (t.isEmpty) return null;
    return double.tryParse(t);
  }

  bool _isOutOfRange(double? v) {
    if (v == null) return false;
    if (widget.min != null && v < widget.min!) return true;
    if (widget.max != null && v > widget.max!) return true;
    return false;
  }

  double _clamp(double v) {
    var out = v;
    if (widget.min != null && out < widget.min!) out = widget.min!;
    if (widget.max != null && out > widget.max!) out = widget.max!;
    return out;
  }

  void _onFocusChanged() {
    if (_focus.hasFocus) return;
    _commit();
  }

  void _commit() {
    final parsed = _parse(_controller.text);
    if (parsed == null) {
      // 非数字（含只敲了 "-"）：回滚到外部值，不留脏文本。
      _controller.text = _format(widget.value);
      if (_outOfRange) setState(() => _outOfRange = false);
      return;
    }
    final clamped = _clamp(parsed);
    final text = _format(clamped);
    if (text != _controller.text) _controller.text = text;
    if (_outOfRange && !_isOutOfRange(clamped)) {
      setState(() => _outOfRange = false);
    }
    if (clamped != widget.value) widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(
          color: _outOfRange ? const Color(0xFFD40000) : InavWebColors.panelBorder),
    );
    return SizedBox(
      width: widget.width,
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        enabled: widget.enabled,
        textAlign: TextAlign.left,
        style: widget.textStyle ??
            const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
        keyboardType: TextInputType.numberWithOptions(
            decimal: widget.decimals > 0, signed: true),
        onChanged: (s) {
          final v = _parse(s);
          final bad = _isOutOfRange(v);
          if (bad != _outOfRange) setState(() => _outOfRange = bad);
          // 官方同样是「边改边写模型」（`tabs/mixer.js:386-397`）。
          if (v != null) widget.onChanged(v);
        },
        onSubmitted: (_) => _commit(),
        onTapOutside: (_) => _focus.unfocus(),
        decoration: InputDecoration(
          isDense: true,
          filled: widget.background != null,
          fillColor: widget.background,
          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          border: border,
          enabledBorder: border,
          disabledBorder: border,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
                color: _outOfRange
                    ? const Color(0xFFD40000)
                    : InavWebColors.accent),
          ),
        ),
      ),
    );
  }
}
