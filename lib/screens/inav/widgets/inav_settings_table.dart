/// 官方 `settings-table settings-table--filtering` 表格 + `sliderize()` range 输入。
///
/// 依据（官方镜像，只读）：
/// - 结构：`tabs/pid_tuning.html:644-780` 的 `#subtab-filters` 用
///   `<div class="cf_column"><table class="settings-table settings-table--filtering">`
///   包住 `<tr><th data-i18n=...></th><td><div class="pidTuning_number">…`。
/// - 样式：`src/css/tabs/pid_tuning.css:14-91`
///   `th` = `#828885` 底 + 白字 + `font-weight:bold` + `padding:4px` + `width:18em`，
///   `td` = `#f3f3f3` 底 + `border-bottom:1px solid #ccc`；
///   首行 `th` 左上圆角 5px / `td` 右上圆角 5px，末行 `th` 左下、`td` 右下圆角 5px 且无底边。
///   `.pidTuning_number { padding:4px }`（`:310-314`）、`.rate-tpa_input` 高 20px、
///   字号 12px、边框 `1px solid silver`、圆角 3px（`:1-12`）。
/// - 交互：`js/gui.js:371-460` 的 `sliderize()` 在数字框右侧插一根 `type=range`。
///   带 `data-normal-max` 的输入是**非线性**：
///   `scaledMin=min*2`、`scaledMax=max*2`、`threshold=round(scaledMax*0.8)`，
///   `0..threshold → min..normalMax`，`threshold+1..scaledMax → normalMax+1..max`；
///   不带 `data-normal-max` 时滑杆就是 `min..max` 本身（`threshold = scaledMax`）。
///   `data-step` 由浏览器 range 元素吸附（`js/gui.js:387-389`）。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 官方 `js/helpers.js:51-55` 的 `scaleRangeInt`：四舍五入到整数。
int _scaleRangeInt(int x, int srcMin, int srcMax, int destMin, int destMax) {
  if (srcMax == srcMin) return destMin;
  final double a = (destMax - destMin) * (x - srcMin).toDouble();
  final double b = (srcMax - srcMin).toDouble();
  return (a / b + destMin).round();
}

/// 一条 range 输入的量程描述，对应官方 HTML 上的一组属性。
class InavRangeSpec {
  final int min;
  final int max;

  /// 官方 `data-normal-max`：细调区上界；为空表示滑杆就是线性 `min..max`。
  final int? normalMax;

  /// 官方 `data-step`：滑杆吸附步长。
  final int step;

  const InavRangeSpec({
    required this.min,
    required this.max,
    this.normalMax,
    this.step = 1,
  });

  bool get isNonLinear => normalMax != null;

  /// `gui.js:377`：`scaledMax = max * 2`。
  int get scaledMax => isNonLinear ? max * 2 : max;

  /// `gui.js:380`：`scaledMin = min * 2`。
  int get scaledMin => isNonLinear ? min * 2 : min;

  /// `gui.js:378`：`scalingThreshold = Math.round(scaledMax * 0.8)`；
  /// 线性时阈值即满量程（`gui.js:383`）。
  int get threshold => isNonLinear ? (scaledMax * 0.8).round() : scaledMax;

  int clampPos(int pos) => pos.clamp(scaledMin, scaledMax);

  int clampValue(int value) => value.clamp(min, max);
}

/// 滑杆位置 -> 设置值。对应官方 `js/gui.js:416-431`。
int inavSettingRangeToValue(int pos, InavRangeSpec spec) {
  final int p = spec.clampPos(pos);
  final int? normalMax = spec.normalMax;
  if (normalMax == null) return spec.clampValue(p);
  if (p <= spec.threshold) {
    return _scaleRangeInt(p, spec.scaledMin, spec.threshold, spec.min, normalMax);
  }
  return _scaleRangeInt(
      p, spec.threshold + 1, spec.scaledMax, normalMax + 1, spec.max);
}

/// 设置值 -> 滑杆位置。对应官方 `js/gui.js:434-448`。
int inavSettingValueToRange(int value, InavRangeSpec spec) {
  final int v = spec.clampValue(value);
  final int? normalMax = spec.normalMax;
  if (normalMax == null) return v;
  if (v <= normalMax) {
    return _scaleRangeInt(v, spec.min, normalMax, spec.scaledMin, spec.threshold);
  }
  return _scaleRangeInt(
      v, normalMax + 1, spec.max, spec.threshold + 1, spec.scaledMax);
}

/// 一行：`th` 文案 + `td` 控件。
class InavSettingTableRow {
  final String label;
  final Widget control;

  const InavSettingTableRow({required this.label, required this.control});
}

/// `settings-table settings-table--filtering` 的两列表格。
///
/// 官方表格是原生 `<table>`；这里用 Container 复刻同样的底色/描边/圆角，
/// 宽度不足（手机 390）时把 `th` 从 18em=216px 压到 120px，避免滑块行程被挤没。
class InavSettingsTable extends StatelessWidget {
  final List<InavSettingTableRow> rows;

  const InavSettingsTable({super.key, required this.rows});

  /// 官方 `settings-table--filtering th { width:18em }`，根字号 12px → 216px。
  static const double labelWidth = 216;

  static const double labelWidthNarrow = 120;

  static const Color labelBg = Color(0xFF828885); // pid_tuning.css:28
  static const Color cellBg = Color(0xFFF3F3F3); // pid_tuning.css:17
  static const Color cellBorder = Color(0xFFCCCCCC); // pid_tuning.css:19

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final bool narrow = c.maxWidth < 520;
        final double labelW = narrow ? labelWidthNarrow : labelWidth;
        return Container(
          margin: const EdgeInsets.only(bottom: 10), // 官方 `:89-91` margin-bottom:10px
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < rows.length; i++)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: labelW,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: labelBg,
                          border: i == rows.length - 1
                              ? null
                              : const Border(
                                  bottom: BorderSide(color: cellBorder)),
                          borderRadius: BorderRadius.only(
                            topLeft: i == 0
                                ? const Radius.circular(5)
                                : Radius.zero,
                            bottomLeft: i == rows.length - 1
                                ? const Radius.circular(5)
                                : Radius.zero,
                          ),
                        ),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          rows[i].label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: AgcType.bodySmall,
                            fontWeight: FontWeight.bold,
                            height: 16 / 12,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: cellBg,
                            border: i == rows.length - 1
                                ? null
                                : const Border(
                                    bottom: BorderSide(color: cellBorder)),
                            borderRadius: BorderRadius.only(
                              topRight: i == 0
                                  ? const Radius.circular(5)
                                  : Radius.zero,
                              bottomRight: i == rows.length - 1
                                  ? const Radius.circular(5)
                                  : Radius.zero,
                            ),
                          ),
                          alignment: Alignment.centerLeft,
                          child: rows[i].control,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// 官方 `.helpicon`（`src/css/main.css:45-61`）：14×14 灰色信息图标，
/// `opacity:.2`，悬停变绿（`cf_icon_info_green.svg`）。
///
/// 出现在 `pid_tuning.html` 的 `div.pidTuning_number` / `td` 里，
/// `sliderize()` 之后被挪到滑杆右侧（`js/gui.js:409-412` 的 `left:-10px`）。
class InavSettingHelp extends StatefulWidget {
  final String message;

  const InavSettingHelp({super.key, required this.message});

  @override
  State<InavSettingHelp> createState() => _InavSettingHelpState();
}

class _InavSettingHelpState extends State<InavSettingHelp> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.message,
      waitDuration: const Duration(milliseconds: 300),
      child: MouseRegion(
        cursor: SystemMouseCursors.help,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Opacity(
          opacity: _hover ? 0.9 : 0.2,
          child: Icon(
            Icons.info_outline,
            size: 14, // main.css:49-51
            color: _hover ? const Color(0xFF00A000) : const Color(0xFF828885),
          ),
        ),
      ),
    );
  }
}

/// 官方 `div.pidTuning_number` 里的「数字框 + 滑杆」（`js/gui.js:371-460`）。
class InavSettingRangeField extends StatefulWidget {
  final String settingName;
  final int value;
  final InavRangeSpec spec;
  final bool enabled;
  final ValueChanged<int> onChanged;

  /// 官方 `min-width:75px`（`gui.js:400-403`）；窄屏收到 64 保住滑杆行程。
  final double inputWidth;

  /// 官方 `data-unit`：`js/settings.js:597` 把输入框包进
  /// `div.unit_wrapper.unit[data-unit]`，`main.css:2461-2491` 用 `::after`
  /// 把单位**叠画在输入框内部右侧**（`right:.5em; bottom:-2px`），
  /// 单位表见 `js/settings.js:259-306`（`percent→%`、`msec→ms`、`deg→°`）。
  final String? unitLabel;

  /// 官方同目录下的 `div.helpicon.cf_tip`。
  final String? helpText;

  const InavSettingRangeField({
    super.key,
    required this.settingName,
    required this.value,
    required this.spec,
    required this.enabled,
    required this.onChanged,
    this.inputWidth = 75,
    this.unitLabel,
    this.helpText,
  });

  @override
  State<InavSettingRangeField> createState() => _InavSettingRangeFieldState();
}

class _InavSettingRangeFieldState extends State<InavSettingRangeField> {
  late final TextEditingController _ctrl =
      TextEditingController(text: '${widget.value}');

  @override
  void didUpdateWidget(covariant InavSettingRangeField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && _ctrl.text != '${widget.value}') {
      _ctrl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _commit(String raw) {
    final n = int.tryParse(raw.trim());
    if (n == null) {
      _ctrl.text = '${widget.value}';
      return;
    }
    final v = widget.spec.clampValue(n);
    if (_ctrl.text != '$v') _ctrl.text = '$v';
    if (v != widget.value) widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final int pos = inavSettingValueToRange(widget.value, spec);
    final int span = spec.scaledMax - spec.scaledMin;
    // 官方把 `data-step` 交给浏览器 range 吸附；这里用 divisions 等效实现。
    final int? divisions =
        (spec.step > 1 && span > 0) ? (span / spec.step).floor() : null;

    return Row(
      children: [
        SizedBox(
          width: widget.inputWidth,
          height: 20, // 官方 `.rate-tpa_input { height:20px }`
          child: TextField(
            key: ValueKey('${widget.settingName}-input'),
            controller: _ctrl,
            enabled: widget.enabled,
            textAlign: TextAlign.left,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            style: const TextStyle(
                fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              // 单位叠在框内右侧（main.css:2475-2484 的 `.unit_wrapper::after`）
              suffixText: widget.unitLabel,
              suffixStyle: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF555555),
                  height: 1.0),
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(3)),
                borderSide: BorderSide(color: Color(0xFFC0C0C0)),
              ),
              enabledBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(3)),
                borderSide: BorderSide(color: Color(0xFFC0C0C0)),
              ),
            ),
            onSubmitted: _commit,
            onEditingComplete: () => _commit(_ctrl.text),
          ),
        ),
        // 官方 `$range.css({ margin-left:'1em', margin-right:'1em' })`
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 20,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                key: ValueKey('${widget.settingName}-slider'),
                value: pos.toDouble(),
                min: spec.scaledMin.toDouble(),
                max: spec.scaledMax.toDouble(),
                divisions: divisions,
                onChanged: widget.enabled
                    ? (d) {
                        final int raw = d.round();
                        final int snapped = spec.step > 1
                            ? ((raw / spec.step).round() * spec.step)
                                .clamp(spec.scaledMin, spec.scaledMax)
                            : raw;
                        final int v =
                            inavSettingRangeToValue(snapped, spec);
                        if (v != widget.value) widget.onChanged(v);
                      }
                    : null,
              ),
            ),
          ),
        ),
        // 官方 `sliderize()` 后 helpicon 排在滑杆右端（`js/gui.js:409-412`）
        if (widget.helpText != null) ...[
          const SizedBox(width: 6),
          InavSettingHelp(message: widget.helpText!),
        ],
      ],
    );
  }
}

/// 官方 `div.pid-slider-row` 里带 `data-presentation="range"` 的行：
/// 标签固定 150px + `sliderize()` 生成的「数字框 + 滑杆」。
///
/// 依据（官方镜像，只读）：
/// - `tabs/pid_tuning.html:551/564/571`：`heading_hold_rate_limit`、
///   `max_angle_inclination_rll`、`max_angle_inclination_pit` 三个输入都带
///   `data-presentation="range"`，且都嵌在
///   `div.pid-slider-row > div.number.no-border` 里 —— 官方这三行**是有滑杆的**。
/// - `src/css/tabs/pid_tuning.css:404-428`：`.pid-slider-row` 是 flex、标签
///   `margin-right:2em; width:150px`、`input[type="range"]` `flex-grow:100`。
/// - `js/gui.js:371-460` 的 `sliderize()`：这三个输入都没有 `data-normal-max`，
///   于是 `scaledMin/scaledMax` 直接取固件的 `min/max`（`threshold = scaledMax`），
///   滑杆是**线性**的；`$input` 被写成 `min-width:75px`。
/// - 数字框与滑杆之间的间距：官方同时有 `.pid-slider-row input[type=number]`
///   的 `margin-right:2em` 与 `$range.css({margin-left:'1em'})`，合计 36px。
///   这里用 8px（即 [InavSettingRangeField] 内已有的间距）—— 390 宽手机上
///   150px 标签 + 75px 数字框之后只剩 ~120px，36px 会把滑杆行程压到 84px。
class InavSettingRangeRow extends StatelessWidget {
  final String label;
  final String settingName;
  final int value;
  final InavRangeSpec spec;
  final bool enabled;
  final ValueChanged<int> onChanged;

  /// 官方 `.pid-slider-row span { width:150px }`。
  static const double defaultLabelWidth = 150;
  final double labelWidth;
  final TextStyle? labelStyle;

  const InavSettingRangeRow({
    super.key,
    required this.label,
    required this.settingName,
    required this.value,
    required this.spec,
    required this.enabled,
    required this.onChanged,
    this.labelWidth = defaultLabelWidth,
    this.labelStyle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle ??
                  const TextStyle(
                      fontSize: 13, color: InavWebColors.textPrimary),
            ),
          ),
          Expanded(
            child: InavSettingRangeField(
              settingName: settingName,
              value: value,
              spec: spec,
              enabled: enabled,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// 官方 `div.pidTuning_number > input[type=number].rate-tpa_input`，但**没有**
/// `data-presentation="range"` 的字段 —— 即「只有数字框，不插滑杆」。
///
/// 依据（官方镜像，只读）：
/// - `js/gui.js:371` 的 `sliderize()` 只处理带 `data-presentation="range"` 的输入，
///   `pid_tuning.html:790-800/815-835/852-880/891-896` 里那 5 个 0.001 精度的
///   机械特性字段都没有该属性，所以官方页面上确实只有数字框。
/// - 尺寸 `src/css/tabs/pid_tuning.css:1-12`：`width:150px; height:20px;
///   border:1px solid silver; border-radius:3px; padding-left:3px; font-size:12px;
///   text-align:left`。
/// - 小数位 `js/settings.js:556-566`：`decimalPlaces = countDecimals(data-step)`，
///   即 `data-step="0.001"` → 3 位小数。
/// - 单位：同 [InavSettingRangeField.unitLabel]（`js/settings.js:597` +
///   `main.css:2475-2484`）。
class InavSettingNumberField extends StatefulWidget {
  final String settingName;
  final num value;
  final num min;
  final num max;

  /// 官方 `countDecimals(data-step)`：0 = 整数框，3 = `0.001` 精度。
  final int decimalPlaces;
  final String? unitLabel;
  final String? helpText;
  final bool enabled;
  final ValueChanged<num> onChanged;

  /// 官方 `.rate-tpa_input { width:150px }`（`pid_tuning.css:1-12`）。
  final double width;

  const InavSettingNumberField({
    super.key,
    required this.settingName,
    required this.value,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onChanged,
    this.decimalPlaces = 0,
    this.unitLabel,
    this.helpText,
    this.width = 150,
  });

  @override
  State<InavSettingNumberField> createState() => _InavSettingNumberFieldState();
}

class _InavSettingNumberFieldState extends State<InavSettingNumberField> {
  late final TextEditingController _ctrl =
      TextEditingController(text: _format(widget.value));

  /// 官方 `smartRound(Number(...), decimalPlaces)`：按位四舍五入后去掉尾随 0。
  String _format(num v) {
    if (widget.decimalPlaces <= 0) return '${v.round()}';
    var s = v.toDouble().toStringAsFixed(widget.decimalPlaces);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      if (s.endsWith('.')) s = s.substring(0, s.length - 1);
    }
    return s;
  }

  @override
  void didUpdateWidget(covariant InavSettingNumberField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && _ctrl.text != _format(widget.value)) {
      _ctrl.text = _format(widget.value);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _commit(String raw) {
    final n = double.tryParse(raw.trim());
    final num v = n == null
        ? widget.value
        : n.clamp(widget.min.toDouble(), widget.max.toDouble());
    final num rounded = widget.decimalPlaces <= 0
        ? v.round()
        : double.parse(v.toStringAsFixed(widget.decimalPlaces));
    final text = _format(rounded);
    if (_ctrl.text != text) _ctrl.text = text;
    if (rounded != widget.value) widget.onChanged(rounded);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: widget.width,
          height: 20,
          child: TextField(
            key: ValueKey('${widget.settingName}-number'),
            controller: _ctrl,
            enabled: widget.enabled,
            textAlign: TextAlign.left,
            keyboardType: TextInputType.numberWithOptions(
                decimal: widget.decimalPlaces > 0, signed: widget.min < 0),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]')),
              LengthLimitingTextInputFormatter(12),
            ],
            style: const TextStyle(
                fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              // 官方 `padding-left:3px`
              contentPadding:
                  const EdgeInsets.only(left: 3, right: 4, top: 4, bottom: 4),
              suffixText: widget.unitLabel,
              suffixStyle: const TextStyle(
                  fontSize: 11, color: Color(0xFF555555), height: 1.0),
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(3)),
                borderSide: BorderSide(color: Color(0xFFC0C0C0)),
              ),
              enabledBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(3)),
                borderSide: BorderSide(color: Color(0xFFC0C0C0)),
              ),
            ),
            onSubmitted: _commit,
            onEditingComplete: () => _commit(_ctrl.text),
          ),
        ),
        if (widget.helpText != null) ...[
          const SizedBox(width: 6),
          InavSettingHelp(message: widget.helpText!),
        ],
      ],
    );
  }
}

/// 官方 `div.pidTuning_number > input[type=checkbox].toggle`（如
/// `pid_tuning.html:766` 的 `rpm_gyro_filter_enabled`）。
class InavSettingCheckbox extends StatelessWidget {
  final String settingName;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const InavSettingCheckbox({
    super.key,
    required this.settingName,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 22,
      child: Row(
        children: [
          Checkbox(
            key: ValueKey('$settingName-checkbox'),
            value: value,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: enabled ? (v) => onChanged(v ?? false) : null,
          ),
        ],
      ),
    );
  }
}

/// 官方 `div.pidTuning_select > select`（`pid_tuning.css:316-319`，
/// `padding:2px 6px 2px 1px`）。
class InavSettingSelect extends StatelessWidget {
  final String settingName;
  final List<String> values;
  final String? value;
  final bool enabled;
  final ValueChanged<String> onChanged;

  const InavSettingSelect({
    super.key,
    required this.settingName,
    required this.values,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected =
        (value != null && values.contains(value)) ? value : null;
    return SizedBox(
      height: 24,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: ValueKey('$settingName-select'),
          value: selected,
          isDense: true,
          isExpanded: false,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          style: const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
          items: values
              .map((v) => DropdownMenuItem(
                    value: v,
                    child: Text(v, overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged:
              enabled ? (v) => onChanged(v ?? (selected ?? '')) : null,
        ),
      ),
    );
  }
}
