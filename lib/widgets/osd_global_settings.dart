import 'package:flutter/material.dart';
import 'synced_numeric_text_field.dart';
import '../config/app_theme.dart';
import '../models/osd_config.dart';
import '../providers/telemetry_provider.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// OSD全局设置Widget
/// 包含OSD类型、字体、单位、选项等全局参数设置
class OsdGlobalSettings extends StatefulWidget {
  final TelemetryProvider provider;
  final Future<bool> Function(String, double) setParameterSync;

  const OsdGlobalSettings({
    super.key,
    required this.provider,
    required this.setParameterSync,
  });

  @override
  State<OsdGlobalSettings> createState() => _OsdGlobalSettingsState();
}

class _OsdGlobalSettingsState extends State<OsdGlobalSettings> {
  late OsdGlobalConfig _config;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    _config = OsdGlobalConfig.fromParameters(widget.provider.parameters);
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 8 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // OSD类型设置
          _buildSection(
            title: _t(zh: 'OSD 类型', en: 'OSD Type'),
            glass: glass,
            gridChildAspectRatio: 2.9,
            children: [
              _buildDropdownSetting(
                label: 'OSD Type',
                value: _config.osdType,
                options: OsdTypeOption.options
                    .map((o) => _DropdownOption(
                        value: o.value,
                        label: o.label,
                        description: o.description))
                    .toList(),
                onChanged: (value) => _updateConfig(osdType: value),
              ),
              if (!isMobile)
                _buildDropdownSetting(
                  label: 'OSD Type 2',
                  value: _config.osdType2,
                  options: OsdTypeOption.options
                      .map((o) => _DropdownOption(
                          value: o.value,
                          label: o.label,
                          description: o.description))
                      .toList(),
                  onChanged: (value) => _updateConfig(osdType2: value),
                ),
            ],
            isGrid: !isMobile,
          ),

          const SizedBox(height: 8),

          // 字体和单位设置
          _buildSection(
            title: _t(zh: '显示设置', en: 'Display Settings'),
            glass: glass,
            gridChildAspectRatio: 2.9,
            children: [
              _buildDropdownSetting(
                label: 'Units',
                value: _config.osdUnits,
                options: OsdUnitsOption.options
                    .map((o) => _DropdownOption(
                        value: o.value,
                        label: o.label,
                        description: o.description))
                    .toList(),
                onChanged: (value) => _updateConfig(osdUnits: value),
              ),
              _buildNumberInput(
                label: 'Font Index',
                value: _config.osdFont,
                onChanged: (value) => _updateConfig(osdFont: value),
              ),
            ],
            isGrid: !isMobile,
          ),

          const SizedBox(height: 8),

          // 偏移设置
          _buildSection(
            title: _t(zh: '屏幕偏移', en: 'Screen Offset'),
            glass: glass,
            children: [
              _buildNumberInput(
                label: 'Vertical Offset (0-31)',
                value: _config.osdVOffset,
                min: 0,
                max: 31,
                onChanged: (value) => _updateConfig(osdVOffset: value),
              ),
              _buildNumberInput(
                label: 'Horizontal Offset (0-63)',
                value: _config.osdHOffset,
                min: 0,
                max: 63,
                onChanged: (value) => _updateConfig(osdHOffset: value),
              ),
            ],
            isGrid: !isMobile,
          ),

          const SizedBox(height: 8),

          // OSD选项（位掩码）
          _buildSection(
            title: _t(zh: 'OSD 选项', en: 'OSD Options'),
            glass: glass,
            maxGridColumns: 2,
            gridChildAspectRatio: 5.2,
            children: [
              _buildCheckboxOption(
                label: 'Use Decimal Pack',
                value: OsdOptionsHelper.hasOption(
                    _config.osdOptions, OsdOptionsHelper.useDecimalPack),
                onChanged: (value) =>
                    _updateOption(OsdOptionsHelper.useDecimalPack, value),
              ),
              _buildCheckboxOption(
                label: 'Invert Wind Arrow',
                value: OsdOptionsHelper.hasOption(
                    _config.osdOptions, OsdOptionsHelper.invertedWindArrow),
                onChanged: (value) =>
                    _updateOption(OsdOptionsHelper.invertedWindArrow, value),
              ),
              _buildCheckboxOption(
                label: 'Invert Artificial Horizon Roll',
                value: OsdOptionsHelper.hasOption(
                    _config.osdOptions, OsdOptionsHelper.invertedAhRoll),
                onChanged: (value) =>
                    _updateOption(OsdOptionsHelper.invertedAhRoll, value),
              ),
              _buildCheckboxOption(
                label: 'Feet to Miles (@5280ft)',
                value: OsdOptionsHelper.hasOption(
                    _config.osdOptions, OsdOptionsHelper.feetToMiles),
                onChanged: (value) =>
                    _updateOption(OsdOptionsHelper.feetToMiles, value),
              ),
              _buildCheckboxOption(
                label: 'Disable Crosshair',
                value: OsdOptionsHelper.hasOption(
                    _config.osdOptions, OsdOptionsHelper.disableCrosshair),
                onChanged: (value) =>
                    _updateOption(OsdOptionsHelper.disableCrosshair, value),
              ),
              _buildCompactCheckboxOption(
                label: 'Translate Arrows',
                value: OsdOptionsHelper.hasOption(
                    _config.osdOptions, OsdOptionsHelper.translateArrows),
                onChanged: (value) =>
                    _updateOption(OsdOptionsHelper.translateArrows, value),
              ),
              _buildCompactCheckboxOption(
                label: 'Aviation-style Artificial Horizon',
                value: OsdOptionsHelper.hasOption(
                    _config.osdOptions, OsdOptionsHelper.aviationStyleAh),
                onChanged: (value) =>
                    _updateOption(OsdOptionsHelper.aviationStyleAh, value),
              ),
              _buildCompactCheckboxOption(
                label: 'Prefix LQ with RF Mode',
                value: OsdOptionsHelper.hasOption(
                    _config.osdOptions, OsdOptionsHelper.prefixLqWithRfMode),
                onChanged: (value) =>
                    _updateOption(OsdOptionsHelper.prefixLqWithRfMode, value),
              ),
            ],
            isGrid: true,
          ),

          const SizedBox(height: 8),

          // 其他设置
          _buildSection(
            title: _t(zh: '其他设置', en: 'Other Settings'),
            glass: glass,
            children: [
              _buildNumberInput(
                label: 'Message Display Time (s)',
                value: _config.osdMsgTime,
                min: 1,
                max: 20,
                onChanged: (value) => _updateConfig(osdMsgTime: value),
              ),
              _buildNumberInput(
                label: 'Battery Cell Count (-1=off, 0=auto)',
                value: _config.osdCellCount,
                min: -1,
                max: 20,
                onChanged: (value) => _updateConfig(osdCellCount: value),
              ),
              _buildNumberInput(
                label: 'Button Delay (ms)',
                value: _config.osdBtnDelay,
                min: 0,
                max: 3000,
                onChanged: (value) => _updateConfig(osdBtnDelay: value),
              ),
            ],
            isGrid: !isMobile,
          ),
        ],
      ),
    );
  }

  int _gridColumnCount(double width, bool isGrid, int maxColumns) {
    if (!isGrid) return 1;
    if (width < 600) return 1;
    if (width >= 1040) return maxColumns.clamp(2, 3);
    return 2.clamp(1, maxColumns);
  }

  Widget _buildSection({
    required String title,
    required FrostedGlassTheme glass,
    required List<Widget> children,
    required bool isGrid,
    int maxGridColumns = 3,
    double gridChildAspectRatio = 3.6,
  }) {
    final w = MediaQuery.sizeOf(context).width;
    final cols = _gridColumnCount(w, isGrid, maxGridColumns);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.panelBorder.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (isGrid && cols > 1)
            GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: gridChildAspectRatio,
              children: children,
            )
          else if (isGrid)
            ...children.map((c) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: c,
                ))
          else
            ...children,
        ],
      ),
    );
  }

  Widget _buildDropdownSetting({
    required String label,
    required int value,
    required List<_DropdownOption> options,
    required Function(int) onChanged,
  }) {
    final glass = FrostedGlassTheme.of(context);

    Widget menu({required bool expanded}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: glass.panelBackground,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: glass.panelBorder),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: value,
            isDense: false,
            isExpanded: expanded,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            style: TextStyle(color: glass.textPrimary, fontSize: 13),
            menuMaxHeight: 320,
            items: options.map((option) {
              return DropdownMenuItem<int>(
                value: option.value,
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minWidth: 100, maxWidth: 220),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        option.label,
                        style: const TextStyle(fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (option.description.isNotEmpty)
                        Text(
                          option.description,
                          style: TextStyle(
                            color: glass.textSecondary,
                            fontSize: AgcType.micro,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
            onChanged: (newValue) {
              if (newValue != null) {
                onChanged(newValue);
              }
            },
          ),
        ),
      );
    }

    String descForSelection() {
      for (final o in options) {
        if (o.value == value) return o.description;
      }
      return '';
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final desc = descForSelection();
        final sideBySide = constraints.maxWidth >= 420;
        final maxDd = (constraints.maxWidth * 0.42).clamp(160.0, 260.0);
        late final Widget core;
        if (!sideBySide) {
          core = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: glass.textSecondary,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(width: double.infinity, child: menu(expanded: true)),
            ],
          );
        } else {
          core = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: glass.textSecondary,
                    fontSize: 11,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: maxDd, child: menu(expanded: false)),
            ],
          );
        }
        if (desc.isEmpty) return core;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            core,
            const SizedBox(height: 1),
            Text(
              desc,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: 9,
                height: 1.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        );
      },
    );
  }

  Widget _buildNumberInput({
    required String label,
    required int value,
    int? min,
    int? max,
    required Function(int) onChanged,
  }) {
    final glass = FrostedGlassTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: glass.textSecondary,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 3),
        SyncedIntTextField(
          value: value,
          min: min,
          max: max,
          onChanged: onChanged,
          style: TextStyle(color: glass.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            filled: true,
            fillColor: glass.panelBackground,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: glass.panelBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: glass.panelBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: glass.iconColor),
            ),
            isDense: true,
          ),
        ),
      ],
    );
  }

  Widget _buildCheckboxOption({
    required String label,
    required bool value,
    required Function(bool) onChanged,
  }) {
    final glass = FrostedGlassTheme.of(context);

    return Row(
      children: [
        Checkbox(
          value: value,
          onChanged: (newValue) {
            if (newValue != null) {
              onChanged(newValue);
            }
          },
          activeColor: glass.iconColor,
        ),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }

  /// 紧凑型复选框选项，减少高度占用
  Widget _buildCompactCheckboxOption({
    required String label,
    required bool value,
    required Function(bool) onChanged,
  }) {
    final glass = FrostedGlassTheme.of(context);

    return InkWell(
      onTap: () => onChanged(!value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child: Checkbox(
              value: value,
              onChanged: (newValue) {
                if (newValue != null) {
                  onChanged(newValue);
                }
              },
              activeColor: glass.iconColor,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: AgcType.bodySmall,
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
    );
  }

  void _updateConfig({
    int? osdType,
    int? osdType2,
    int? osdFont,
    int? osdUnits,
    int? osdOptions,
    int? osdVOffset,
    int? osdHOffset,
    int? osdMsgTime,
    int? osdCellCount,
    int? osdChan,
    int? osdSwMethod,
    int? osdArmScr,
    int? osdDsarmScr,
    int? osdFsScr,
    int? osdBtnDelay,
    int? osdSbHOfs,
    int? osdSbVExt,
    int? osdEscIdx,
  }) {
    setState(() {
      _config = OsdGlobalConfig(
        osdType: osdType ?? _config.osdType,
        osdType2: osdType2 ?? _config.osdType2,
        osdFont: osdFont ?? _config.osdFont,
        osdUnits: osdUnits ?? _config.osdUnits,
        osdOptions: osdOptions ?? _config.osdOptions,
        osdVOffset: osdVOffset ?? _config.osdVOffset,
        osdHOffset: osdHOffset ?? _config.osdHOffset,
        osdMsgTime: osdMsgTime ?? _config.osdMsgTime,
        osdCellCount: osdCellCount ?? _config.osdCellCount,
        osdChan: osdChan ?? _config.osdChan,
        osdSwMethod: osdSwMethod ?? _config.osdSwMethod,
        osdArmScr: osdArmScr ?? _config.osdArmScr,
        osdDsarmScr: osdDsarmScr ?? _config.osdDsarmScr,
        osdFsScr: osdFsScr ?? _config.osdFsScr,
        osdBtnDelay: osdBtnDelay ?? _config.osdBtnDelay,
        osdSbHOfs: osdSbHOfs ?? _config.osdSbHOfs,
        osdSbVExt: osdSbVExt ?? _config.osdSbVExt,
        osdEscIdx: osdEscIdx ?? _config.osdEscIdx,
      );
    });

    // 同步到飞控
    final params = _config.toParameters();
    if (osdType != null)
      widget.setParameterSync('OSD_TYPE', osdType.toDouble());
    if (osdType2 != null)
      widget.setParameterSync('OSD_TYPE2', osdType2.toDouble());
    if (osdFont != null)
      widget.setParameterSync('OSD_FONT', osdFont.toDouble());
    if (osdUnits != null)
      widget.setParameterSync('OSD_UNITS', osdUnits.toDouble());
    if (osdOptions != null)
      widget.setParameterSync('OSD_OPTIONS', osdOptions.toDouble());
    if (osdVOffset != null)
      widget.setParameterSync('OSD_V_OFFSET', osdVOffset.toDouble());
    if (osdHOffset != null)
      widget.setParameterSync('OSD_H_OFFSET', osdHOffset.toDouble());
    if (osdMsgTime != null)
      widget.setParameterSync('OSD_MSG_TIME', osdMsgTime.toDouble());
    if (osdCellCount != null)
      widget.setParameterSync('OSD_CELL_COUNT', osdCellCount.toDouble());
    if (osdChan != null)
      widget.setParameterSync('OSD_CHAN', osdChan.toDouble());
    if (osdSwMethod != null)
      widget.setParameterSync('OSD_SW_METHOD', osdSwMethod.toDouble());
    if (osdArmScr != null)
      widget.setParameterSync('OSD_ARM_SCR', osdArmScr.toDouble());
    if (osdDsarmScr != null)
      widget.setParameterSync('OSD_DSARM_SCR', osdDsarmScr.toDouble());
    if (osdFsScr != null)
      widget.setParameterSync('OSD_FS_SCR', osdFsScr.toDouble());
    if (osdBtnDelay != null)
      widget.setParameterSync('OSD_BTN_DELAY', osdBtnDelay.toDouble());
    if (osdSbHOfs != null)
      widget.setParameterSync('OSD_SB_H_OFS', osdSbHOfs.toDouble());
    if (osdSbVExt != null)
      widget.setParameterSync('OSD_SB_V_EXT', osdSbVExt.toDouble());
    if (osdEscIdx != null)
      widget.setParameterSync('OSD_ESC_IDX', osdEscIdx.toDouble());
  }

  void _updateOption(int option, bool enabled) {
    final newOptions =
        OsdOptionsHelper.setOption(_config.osdOptions, option, enabled);
    _updateConfig(osdOptions: newOptions);
  }
}

/// 下拉选项辅助类
class _DropdownOption {
  final int value;
  final String label;
  final String description;

  _DropdownOption({
    required this.value,
    required this.label,
    this.description = '',
  });
}
