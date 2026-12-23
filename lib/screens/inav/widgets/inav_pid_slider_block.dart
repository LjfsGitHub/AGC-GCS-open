/// 官方 `#pid-sliders` 区块（`tabs/pid_tuning.html:198-282`）。
///
/// 结构（官方）：
/// - `div.cf_column.not-for-ez-tune#pid-sliders` 内 3 张 `div.pid-sliders-axis`，
///   依次 roll / pitch / yaw（底色 `#8ecae6` / `#00b4d8` / `#e9c46a`，
///   `src/css/tabs/pid_tuning.css:444-459`），卡片 `padding:.5em; margin-bottom:1em`
///   （同文件 `:435-438`）。
/// - 每张卡 `h3` 标题 + 4 行 `div.pid-slider-row`（P/I/D/FF，行 `padding:4px`），
///   行内 = 标签（`width:150px; margin-right:2em`，`:410-415`）+ 白底数字框
///   （`max=255`，`:417-426`）+ `flex-grow:100` 的 range（`min=0 max=1000`，`:428-433`）。
///
/// 滑杆不是线性 0..255：官方把 0..800 留给 0..`data-normal-max`（细调区），
/// 801..1000 才线性铺到 `normal-max+1`..255（`tabs/pid_tuning.js:326-353`）。
/// `data-normal-max` 逐行不同：P=110 / I=110 / D=60 / FF=150（html `:204-222`、
/// `:232-250`、`:260-278`）。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_pid_tuning_models.dart';
import 'inav_web_widgets.dart';

/// 每行「细调区」上界，对应官方 `input[type=range]` 的 `data-normal-max`。
const Map<String, int> inavPidSliderFineMax = <String, int>{
  'p': 110, // html:204 / 232 / 260
  'i': 110, // html:210 / 238 / 266
  'd': 60, // html:216 / 244 / 272
  'ff': 150, // html:222 / 250 / 278
};

/// range 满量程（官方 HTML `min=0 max=1000`）。
const int inavPidSliderTrackMax = 1000;

/// 数字框上限（官方 HTML `max=255`）。
const int inavPidValueMax = 255;

/// 细调区占的行程比例（官方硬编码 800/1000，`pid_tuning.js:330`）。
const int inavPidSliderFineTrack = 800;

/// 标签列宽（官方 `.pid-slider-row span { width:150px }`）。
const double inavPidSliderLabelWidth = 150;

/// 窄屏（手机 390）下的标签列宽：150 + 2em 间隙 + 数字框在 350px 内必然溢出，
/// 官方桌面版没有这个约束，我方按可用宽度压缩。
const double inavPidSliderLabelWidthNarrow = 84;

/// 数字框宽度（官方 `min-width:75px`，`pid_tuning.js:400-403`）。
const double inavPidSliderInputWidth = 75;

int _scaleRangeInt(int x, int srcMin, int srcMax, int destMin, int destMax) {
  // 官方 `js/helpers.js:51-55` 的 scaleRangeInt：四舍五入。
  final double a = (destMax - destMin) * (x - srcMin).toDouble();
  final double b = (srcMax - srcMin).toDouble();
  return (a / b + destMin).round();
}

/// 滑杆位置 -> PID 值。对应 `pid_tuning.js:330-334`。
int inavPidSliderToValue(int slider, int fineMax) {
  final int track = slider.clamp(0, inavPidSliderTrackMax);
  if (track <= inavPidSliderFineTrack) {
    return _scaleRangeInt(track, 0, inavPidSliderFineTrack, 0, fineMax);
  }
  return _scaleRangeInt(track, inavPidSliderFineTrack + 1,
      inavPidSliderTrackMax, fineMax + 1, inavPidValueMax);
}

/// PID 值 -> 滑杆位置。对应 `pid_tuning.js:345-349`。
///
/// 官方这里把上界写死成 `110`（`if (val <= 110)`），D 行的 `normal-max` 只有 60，
/// 60 < val ≤ 110 时会算出 >1000 的滑杆位置（越界）。我方用该行自己的 `fineMax`
/// 作分界，语义与官方一致但不会越界 —— 这是有意保留的唯一偏差。
int inavPidValueToSlider(int value, int fineMax) {
  final int v = value.clamp(0, inavPidValueMax);
  if (v <= fineMax) {
    return _scaleRangeInt(v, 0, fineMax, 0, inavPidSliderFineTrack);
  }
  return _scaleRangeInt(v, fineMax + 1, inavPidValueMax,
      inavPidSliderFineTrack + 1, inavPidSliderTrackMax);
}

/// 三张轴卡（roll / pitch / yaw）的 `#pid-sliders`。
class InavPidSliders extends StatelessWidget {
  final InavPidData pid;
  final bool enabled;
  final void Function(int bankIndex, InavPidRow row) onChanged;

  const InavPidSliders({
    super.key,
    required this.pid,
    required this.enabled,
    required this.onChanged,
  });

  static const List<Color> _axisColors = <Color>[
    InavWebColors.pidAxisRoll,
    InavWebColors.pidAxisPitch,
    InavWebColors.pidAxisYaw,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (pid.banks.length < 3) {
      return Text(l10n.inavPidNoData,
          style: const TextStyle(color: InavWebColors.warningText));
    }
    final titles = <String>[
      l10n.inavPidAxisRoll,
      l10n.inavPidAxisPitch,
      l10n.inavPidAxisYaw,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(height: 16), // 官方 margin-bottom:1em
          _AxisSliderCard(
            bankIndex: i,
            title: titles[i],
            color: _axisColors[i],
            row: pid.banks[i],
            enabled: enabled,
            onChanged: (row) => onChanged(i, row),
          ),
        ],
      ],
    );
  }
}

class _AxisSliderCard extends StatelessWidget {
  final int bankIndex;
  final String title;
  final Color color;
  final InavPidRow row;
  final bool enabled;
  final ValueChanged<InavPidRow> onChanged;

  const _AxisSliderCard({
    required this.bankIndex,
    required this.title,
    required this.color,
    required this.row,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final entries = <MapEntry<String, int>>[
      MapEntry(l10n.inavPidP, row.p),
      MapEntry(l10n.inavPidI, row.i),
      MapEntry(l10n.inavPidD, row.d),
      MapEntry(l10n.inavPidFF, row.ff),
    ];
    final keys = <String>['p', 'i', 'd', 'ff'];

    return Container(
      // 官方 `.pid-sliders-axis { padding:.5em }`
      color: color,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(4), // 官方 `.pid-sliders-axis h3 { padding:4px }`
            child: Text(title,
                style: const TextStyle(
                    color: InavWebColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
          ),
          for (int i = 0; i < 4; i++)
            _PidSliderRow(
              fieldKey: 'pid-$bankIndex-${keys[i]}',
              label: entries[i].key,
              value: entries[i].value,
              fineMax: inavPidSliderFineMax[keys[i]]!,
              enabled: enabled,
              onChanged: (v) {
                final row2 = switch (keys[i]) {
                  'p' => row.copyWith(p: v),
                  'i' => row.copyWith(i: v),
                  'd' => row.copyWith(d: v),
                  _ => row.copyWith(ff: v),
                };
                onChanged(row2);
              },
            ),
        ],
      ),
    );
  }
}

class _PidSliderRow extends StatefulWidget {
  final String fieldKey;
  final String label;
  final int value;
  final int fineMax;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const _PidSliderRow({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.fineMax,
    required this.enabled,
    required this.onChanged,
  });

  @override
  State<_PidSliderRow> createState() => _PidSliderRowState();
}

class _PidSliderRowState extends State<_PidSliderRow> {
  late final TextEditingController _ctrl =
      TextEditingController(text: '${widget.value}');

  @override
  void didUpdateWidget(covariant _PidSliderRow old) {
    super.didUpdateWidget(old);
    // 滑杆拖动 / 重载数据时回写数字框；用户正在输入同一数值时不要打断光标。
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
    final v = n.clamp(0, inavPidValueMax);
    if (_ctrl.text != '$v') _ctrl.text = '$v';
    if (v != widget.value) widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 520;
        final labelWidth =
            narrow ? inavPidSliderLabelWidthNarrow : inavPidSliderLabelWidth;
        final gap = narrow ? 8.0 : 16.0; // 官方 margin-right:2em = 32px（含两侧）
        final inputWidth =
            narrow ? 60.0 : inavPidSliderInputWidth;

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
          child: Row(
            children: [
              SizedBox(
                width: labelWidth,
                child: Text(widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: InavWebColors.textPrimary,
                        fontSize: 13,
                        height: 22 / 13)),
              ),
              SizedBox(width: gap),
              SizedBox(
                width: inputWidth,
                child: TextField(
                  key: ValueKey(widget.fieldKey),
                  controller: _ctrl,
                  enabled: widget.enabled,
                  textAlign: TextAlign.left,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  style: const TextStyle(
                      fontSize: 13, color: InavWebColors.textPrimary),
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(3)),
                      borderSide: BorderSide(color: Color(0xFFCCCCCC)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(3)),
                      borderSide: BorderSide(color: Color(0xFFCCCCCC)),
                    ),
                  ),
                  onSubmitted: _commit,
                  onEditingComplete: () => _commit(_ctrl.text),
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 12),
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 7),
                  ),
                  child: Slider(
                    key: ValueKey('${widget.fieldKey}-slider'),
                    value: inavPidValueToSlider(widget.value, widget.fineMax)
                        .toDouble(),
                    min: 0,
                    max: inavPidSliderTrackMax.toDouble(),
                    onChanged: widget.enabled
                        ? (d) => widget
                            .onChanged(inavPidSliderToValue(d.round(),
                                widget.fineMax))
                        : null,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
