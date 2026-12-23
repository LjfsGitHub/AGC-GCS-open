import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/msp/msp_settings_models.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 通用「一个 setting 字段」控件。
///
/// 官方配置器里所有 `data-setting="..."` 的输入框都由同一套绑定处理：
/// 枚举型画下拉、布尔型画勾选、数值/字符串画输入框，范围取固件上报的
/// `min`/`max`。这里复刻同样的规则，这样新增一个设置项只要加一行名字，
/// 不需要再手写控件。
class InavSettingField extends StatelessWidget {
  final String label;
  final MspSettingInfo info;
  final dynamic value;
  final ValueChanged<dynamic>? onChanged;
  final String? help;

  /// 官方 HTML 里这一项是 `<select>`，但固件**不提供 lookup 表**（纯数值范围）。
  ///
  /// 官方 `js/settings.js:137` 的判据是「HTML 标签是 SELECT 或带 table」——
  /// 只要标签是 SELECT，就按 `min..max` 逐个铺 `<option>`（`:153-159`），
  /// 选项文案在无 lookup 时就是数字本身（`:79-82` 的 fallback）。
  /// 这种项如果我方画成数字输入框，用户就能输入固件不接受的值，
  /// 所以必须同样画下拉。
  final bool forceSelect;

  /// 官方 `data-setting-invert-select="true"`：选项按 `max → min` **降序**生成
  /// （`js/settings.js:145-151`）。全仓只有 `osd_horizon_offset` 一处
  /// （`tabs/osd.html:410`）。
  final bool invertOptions;

  const InavSettingField({
    super.key,
    required this.label,
    required this.info,
    required this.value,
    required this.onChanged,
    this.help,
    this.forceSelect = false,
    this.invertOptions = false,
  });

  bool get _isBool =>
      !info.isLookup && info.min == 0 && info.max == 1 && info.type != MspSettingType.float32;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: AgcType.bodySmall,
                      height: 1.2,
                      color: InavWebColors.textPrimary),
                ),
                if (help != null && help!.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    help!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11,
                        height: 1.2,
                        color: InavWebColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 118, child: _buildField(context)),
        ],
      ),
    );
  }

  Widget _buildField(BuildContext context) {
    if (info.isLookup) {
      final values = info.lookupValues!;
      final current = (value is num) ? value.toInt() : 0;
      final safe = current.clamp(0, values.length - 1);
      return DropdownButtonFormField<int>(
        value: safe,
        isDense: true,
        // 不放宽宽度的话，DropdownButton 会按「最长选项」的固有宽度布局，
        // 在 118px 的固定列里必然溢出（RenderFlex overflowed on the right）。
        isExpanded: true,
        dropdownColor: InavWebColors.panelBg,
        style: const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
        decoration: _decoration(),
        items: [
          for (var i = 0; i < values.length; i++)
            DropdownMenuItem(
                value: i,
                child: Text(values[i],
                    maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: onChanged == null ? null : (v) => onChanged!(v ?? 0),
      );
    }

    // 官方「标签是 SELECT 但固件没给 lookup 表」的情形（见 [forceSelect]）。
    // 上限 1000 项是保护：官方会真的把几千个 <option> 塞进下拉，我们退化成
    // 数字框以免卡死（osd 页这几项的量程都在 ±100 以内，不会触发）。
    if (forceSelect && info.type != MspSettingType.string) {
      const maxOptions = 1000;
      final span = info.max - info.min;
      if (span >= 0 && span < maxOptions) {
        final values = <int>[
          if (invertOptions)
            for (var i = info.max; i >= info.min; i--) i
          else
            for (var i = info.min; i <= info.max; i++) i,
        ];
        final raw = value is num ? value.toInt() : info.min;
        final safe = values.contains(raw)
            ? raw
            : (raw < info.min ? info.min : (raw > info.max ? info.max : raw));
        return DropdownButtonFormField<int>(
          value: safe,
          isDense: true,
          isExpanded: true,
          dropdownColor: InavWebColors.panelBg,
          style: const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
          decoration: _decoration(),
          items: [
            for (final v in values)
              DropdownMenuItem(
                  value: v,
                  child: Text('$v',
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: onChanged == null ? null : (v) => onChanged!(v ?? info.min),
        );
      }
    }

    if (_isBool) {
      final on = (value is num ? value.toInt() : 0) != 0;
      return Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          height: 24,
          child: Checkbox(
            value: on,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged:
                onChanged == null ? null : (v) => onChanged!(v == true ? 1 : 0),
          ),
        ),
      );
    }

    if (info.type == MspSettingType.string) {
      return _TextValueField(
        key: ValueKey('${info.name}-$value'),
        initial: value?.toString() ?? '',
        enabled: onChanged != null,
        onChanged: (s) => onChanged!(s),
      );
    }

    return _NumberValueField(
      key: ValueKey('${info.name}-$value'),
      initial: value?.toString() ?? '',
      enabled: onChanged != null,
      isFloat: info.type == MspSettingType.float32,
      min: info.min,
      max: info.max,
      onChanged: onChanged,
    );
  }

  InputDecoration _decoration() => InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: InavWebColors.panelBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: InavWebColors.panelBorder),
        ),
      );
}

class _NumberValueField extends StatelessWidget {
  final String initial;
  final bool enabled;
  final bool isFloat;
  final int min;
  final int max;
  final ValueChanged<dynamic>? onChanged;

  const _NumberValueField({
    super.key,
    required this.initial,
    required this.enabled,
    required this.isFloat,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: initial,
      enabled: enabled,
      textAlign: TextAlign.right,
      keyboardType:
          TextInputType.numberWithOptions(decimal: isFloat, signed: min < 0),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
            isFloat ? RegExp(r'^-?\d*\.?\d*') : RegExp(r'^-?\d*')),
      ],
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: InavWebColors.panelBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: InavWebColors.panelBorder),
        ),
      ),
      style: const TextStyle(fontSize: AgcType.bodySmall),
      onChanged: (s) {
        if (onChanged == null) return;
        if (isFloat) {
          final d = double.tryParse(s.trim());
          if (d != null) onChanged!(d.clamp(min.toDouble(), max.toDouble()));
        } else {
          final i = int.tryParse(s.trim());
          if (i != null) onChanged!(i.clamp(min, max));
        }
      },
    );
  }
}

class _TextValueField extends StatelessWidget {
  final String initial;
  final bool enabled;
  final ValueChanged<String> onChanged;

  const _TextValueField({
    super.key,
    required this.initial,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: initial,
      enabled: enabled,
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: InavWebColors.panelBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: InavWebColors.panelBorder),
        ),
      ),
      style: const TextStyle(fontSize: AgcType.bodySmall),
      onChanged: onChanged,
    );
  }
}
