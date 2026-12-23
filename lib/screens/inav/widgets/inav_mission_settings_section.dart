import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/inav/inav_mission_defaults.dart';
import '../../../providers/inav/mission_provider.dart';
import 'inav_web_metrics.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

String _t(BuildContext context, String zh, String en) {
  final isZh = Localizations.localeOf(context)
      .languageCode
      .toLowerCase()
      .startsWith('zh');
  return isZh ? zh : en;
}

/// 「默认设置」区块（官方 `tabs/mission_control.html:112-142`
/// 的 `#missionPlannerSettings`，JS 侧 `mission_control.js:627-661` + `:4195-4218`）。
///
/// 官方是 5 个 `text` 输入框，值直接来自 `settings` 对象，改完点标题栏的
/// 「保存」才写 localStorage；「取消」只是把面板收起来，不改数据。
/// 我方：
/// - 输入框内的编辑先落本地草稿，点「保存」才 `saveDefaults()`；
/// - 面板始终展开（官方靠地图上的齿轮按钮唤出，我方没有地图控件层），
///   因此不提供「取消」——它只会隐藏面板，不改任何数据，见
///   `docs/inav_deferred.md` D-24。
///
/// 单位：`Alt` 是厘米、`Speed` 是厘米/秒、`Radius` 是米，
/// 官方输入框也直接显示这些原始值（`refreshSettings()`）。
class InavMissionSettingsSection extends StatefulWidget {
  final InavMissionProvider provider;
  final bool readOnly;

  const InavMissionSettingsSection({
    super.key,
    required this.provider,
    this.readOnly = false,
  });

  @override
  State<InavMissionSettingsSection> createState() =>
      _InavMissionSettingsSectionState();
}

class _InavMissionSettingsSectionState extends State<InavMissionSettingsSection> {
  late final TextEditingController _alt =
      TextEditingController(text: _fmt(widget.provider.defaults.altCm));
  late final TextEditingController _speed =
      TextEditingController(text: _fmt(widget.provider.defaults.speedCmS));
  late final TextEditingController _radius = TextEditingController(
      text: _fmt(widget.provider.defaults.safeRadiusSH));
  late final TextEditingController _fwApproach =
      TextEditingController(text: _fmt(widget.provider.defaults.fwApproachAlt));
  late final TextEditingController _fwLand =
      TextEditingController(text: _fmt(widget.provider.defaults.fwLandAlt));

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void didUpdateWidget(covariant InavMissionSettingsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 别处（读文件/切页）改动过默认值时，把草稿同步过来。
    final d = widget.provider.defaults;
    if (oldWidget.provider.defaults != d && !_dirty) _syncFrom(d);
  }

  bool _dirty = false;

  void _syncFrom(InavMissionDefaults d) {
    _alt.text = _fmt(d.altCm);
    _speed.text = _fmt(d.speedCmS);
    _radius.text = _fmt(d.safeRadiusSH);
    _fwApproach.text = _fmt(d.fwApproachAlt);
    _fwLand.text = _fmt(d.fwLandAlt);
  }

  @override
  void dispose() {
    _alt.dispose();
    _speed.dispose();
    _radius.dispose();
    _fwApproach.dispose();
    _fwLand.dispose();
    super.dispose();
  }

  double _value(TextEditingController c, double fallback) {
    final v = double.tryParse(c.text.trim());
    if (v == null || v.isNaN || v.isInfinite) return fallback;
    return v;
  }

  Future<void> _save() async {
    final d = widget.provider.defaults;
    await widget.provider.saveDefaults(d.copyWith(
      altCm: _value(_alt, d.altCm),
      speedCmS: _value(_speed, d.speedCmS),
      safeRadiusSH: _value(_radius, d.safeRadiusSH),
      fwApproachAlt: _value(_fwApproach, d.fwApproachAlt),
      fwLandAlt: _value(_fwLand, d.fwLandAlt),
    ));
    if (!mounted) return;
    setState(() => _dirty = false);
  }

  Widget _field(String label, TextEditingController c, {double width = 110}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: InavWebMetrics.fieldRowGap),
      child: Row(
        children: [
          // 两列布局时每列只有 c/2，写死 150+96 会在 420~491 溢出
          // （截图里 Flutter 画出 OVERFLOWED BY 0.667 PIXELS）。
          // 标签允许收缩，输入框保持 96 的固定宽度。
          Expanded(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall),
              ),
            ),
          ),
          SizedBox(
            width: 96,
            child: TextField(
              controller: c,
              enabled: !widget.readOnly,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*')),
              ],
              style: const TextStyle(fontSize: AgcType.bodySmall),
              decoration: InavWebInputDecorations.compact(),
              onChanged: (_) => setState(() => _dirty = true),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fields = <Widget>[
      _field(_t(context, '高度 (cm)：', 'Alt (cm): '), _alt),
      _field(_t(context, '速度 (cm/s)：', 'Speed (cm/s): '), _speed),
      _field(_t(context, '半径 (m)：', 'Radius (m): '), _radius),
      // 官方这两行 label 写死在 HTML 里（`mission_control.html:134-139`），
      // 没有 data-i18n，中英一致。
      _field('FW Approach Alt (m): ', _fwApproach, width: 150),
      _field('FW Land Alt (m): ', _fwLand, width: 150),
    ];

    return InavWebSection(
      title: _t(context, '默认设置', 'Default settings'),
      // 官方标题栏右侧就是两个 27px 图标链接：`ic_cancel` / `ic_save`
      // （`mission_control.html:115-118`），这里用同尺寸的图标按钮复刻。
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TitleIconButton(
            icon: Icons.close,
            tooltip: _t(context, '取消', 'Cancel'),
            onPressed: widget.readOnly
                ? null
                : () {
                    setState(() {
                      _syncFrom(widget.provider.defaults);
                      _dirty = false;
                    });
                  },
          ),
          _TitleIconButton(
            icon: Icons.check,
            tooltip: _t(context, '保存', 'Save'),
            // 官方 `#saveSettings` 始终可点；这里没改动时也无害（写回同一份值），
            // 但灰掉更能提示「改了才需要保存」。
            onPressed: widget.readOnly ? null : _save,
            enabled: !widget.readOnly && _dirty,
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          // 官方是一列 5 行（`.point` 行）。两列每列需 150+96=246，故 <500 走单列；
          // 免得左栏被 5 行 26px 的输入框拉得太高。
          if (c.maxWidth < 500) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: fields,
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < fields.length; i += 2)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: fields[i]),
                    if (i + 1 < fields.length)
                      Expanded(child: fields[i + 1])
                    else
                      const Spacer(),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 标题栏内的 22×22 图标按钮（官方 `.gui_box_titlebar a` 的 27px 图标链接）。
class _TitleIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool enabled;

  const _TitleIconButton({
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final active = enabled && onPressed != null;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: active ? onPressed : null,
        child: SizedBox(
          width: 22,
          height: 22,
          child: Icon(
            icon,
            size: 14,
            color: active
                ? InavWebColors.textPrimary
                : InavWebColors.textSecondary.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}
