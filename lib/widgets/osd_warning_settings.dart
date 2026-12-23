import 'package:flutter/material.dart';
import 'synced_numeric_text_field.dart';
import '../config/app_theme.dart';
import '../models/osd_config.dart';
import '../providers/telemetry_provider.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// OSD警告级别设置Widget
/// 包含所有OSD_W_*警告阈值设置
class OsdWarningSettings extends StatefulWidget {
  final TelemetryProvider provider;
  final Future<bool> Function(String, double) setParameterSync;

  const OsdWarningSettings({
    super.key,
    required this.provider,
    required this.setParameterSync,
  });

  @override
  State<OsdWarningSettings> createState() => _OsdWarningSettingsState();
}

class _OsdWarningSettingsState extends State<OsdWarningSettings> {
  late OsdWarningConfig _config;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    _config = OsdWarningConfig.fromParameters(widget.provider.parameters);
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
          // 说明文字 - 更紧凑
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _t(
                        zh: AppText.ui('设置 OSD 警告阈值。超过阈值时，相关 OSD 项会高亮或闪烁。'),
                        en:
                            'Set OSD warning thresholds. OSD items will highlight or flash when exceeded.'),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // RC信号警告
          _buildSection(
            title: _t(zh: '遥控链路警告', en: 'RC Signal Warnings'),
            glass: glass,
            gridChildAspectRatio: 4.0,
            children: [
              _buildNumberInput(
                label: 'RSSI Warning Threshold',
                value: _config.osdWRssi,
                unit: '%',
                min: -128,
                max: 100,
                description: 'Warn when signal strength is below this value',
                onChanged: (value) => _updateConfig(osdWRssi: value),
              ),
              _buildNumberInput(
                label: 'RC Link Quality Warning',
                value: _config.osdWLq,
                unit: '%',
                min: 0,
                max: 100,
                description: 'Warn when link quality is below this value',
                onChanged: (value) => _updateConfig(osdWLq: value),
              ),
              _buildNumberInput(
                label: 'RC SNR Warning',
                value: _config.osdWSnr,
                unit: 'dB',
                min: -20,
                max: 10,
                description: 'Warn when SNR is below this value',
                onChanged: (value) => _updateConfig(osdWSnr: value),
              ),
            ],
            isGrid: !isMobile,
          ),

          const SizedBox(height: 8),

          // GPS警告
          _buildSection(
            title: _t(zh: 'GPS 警告', en: 'GPS Warnings'),
            glass: glass,
            gridChildAspectRatio: 4.0,
            children: [
              _buildNumberInput(
                label: 'Satellite Count Warning',
                value: _config.osdWNsat,
                unit: 'sat',
                min: 1,
                max: 30,
                description: 'Warn when satellite count is below this value',
                onChanged: (value) => _updateConfig(osdWNsat: value),
              ),
            ],
            isGrid: !isMobile,
          ),

          const SizedBox(height: 8),

          // 电池警告
          _buildSection(
            title: _t(zh: '电池警告', en: 'Battery Warnings'),
            glass: glass,
            maxGridColumns: 3,
            gridChildAspectRatio: 4.2,
            children: [
              _buildNumberInput(
                label: 'Battery Voltage Warning',
                value: _config.osdWBatvolt.toInt(),
                unit: 'V',
                min: 0,
                max: 100,
                description: 'Warn when battery voltage is below this value',
                onChanged: (value) =>
                    _updateConfig(osdWBatvolt: value.toDouble()),
              ),
              _buildNumberInput(
                label: 'Average Cell Voltage Warning',
                value: (_config.osdWAvgcellv * 100).toInt(),
                unit: '0.01V',
                min: 0,
                max: 500,
                description:
                    'Warn when average cell voltage is below this value',
                onChanged: (value) =>
                    _updateConfig(osdWAvgcellv: value / 100.0),
              ),
              _buildNumberInput(
                label: 'Resting Voltage Warning',
                value: _config.osdWRestvolt.toInt(),
                unit: 'V',
                min: 0,
                max: 100,
                description: 'Warn when resting voltage is below this value',
                onChanged: (value) =>
                    _updateConfig(osdWRestvolt: value.toDouble()),
              ),
              _buildNumberInput(
                label: 'Average Resting Cell Voltage Warning',
                value: (_config.osdWAcrvolt * 100).toInt(),
                unit: '0.01V',
                min: 0,
                max: 500,
                description:
                    'Warn when average resting cell voltage is below this value',
                onChanged: (value) => _updateConfig(osdWAcrvolt: value / 100.0),
              ),
            ],
            isGrid: !isMobile,
          ),

          const SizedBox(height: 8),

          // 高度/地形警告
          _buildSection(
            title: _t(zh: '高度/地形警告', en: 'Altitude/Terrain Warnings'),
            glass: glass,
            gridChildAspectRatio: 4.0,
            children: [
              _buildNumberInput(
                label: 'Terrain Height Warning',
                value: _config.osdWTerr,
                unit: 'm',
                min: -1,
                max: 3000,
                description:
                    '-1=off, warn when distance to ground is below this value',
                onChanged: (value) => _updateConfig(osdWTerr: value),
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
    double gridChildAspectRatio = 4.0,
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
              mainAxisSpacing: 6,
              childAspectRatio: gridChildAspectRatio,
              children: children,
            )
          else if (isGrid)
            ...children.map((child) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: child,
                ))
          else
            ...children.map((child) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: child,
                )),
        ],
      ),
    );
  }

  Widget _buildNumberInput({
    required String label,
    required int value,
    String? unit,
    int? min,
    int? max,
    String? description,
    required Function(int) onChanged,
  }) {
    final glass = FrostedGlassTheme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: glass.panelBackground.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(
                width: 84,
                child: SyncedIntTextField(
                  value: value,
                  min: min,
                  max: max,
                  onChanged: onChanged,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
                  decoration: InputDecoration(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    filled: true,
                    fillColor: glass.controlBackground,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                      borderSide: BorderSide(color: glass.panelBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                      borderSide: BorderSide(color: glass.panelBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                      borderSide: BorderSide(color: glass.iconColor),
                    ),
                    suffixText: unit,
                    suffixStyle:
                        TextStyle(color: glass.textSecondary, fontSize: AgcType.micro),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          if (description != null) ...[
            const SizedBox(height: 1),
            Text(
              description,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.micro,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  void _updateConfig({
    int? osdWRssi,
    int? osdWNsat,
    double? osdWBatvolt,
    int? osdWTerr,
    double? osdWAvgcellv,
    double? osdWRestvolt,
    double? osdWAcrvolt,
    int? osdWLq,
    int? osdWSnr,
  }) {
    setState(() {
      _config = OsdWarningConfig(
        osdWRssi: osdWRssi ?? _config.osdWRssi,
        osdWNsat: osdWNsat ?? _config.osdWNsat,
        osdWBatvolt: osdWBatvolt ?? _config.osdWBatvolt,
        osdWTerr: osdWTerr ?? _config.osdWTerr,
        osdWAvgcellv: osdWAvgcellv ?? _config.osdWAvgcellv,
        osdWRestvolt: osdWRestvolt ?? _config.osdWRestvolt,
        osdWAcrvolt: osdWAcrvolt ?? _config.osdWAcrvolt,
        osdWLq: osdWLq ?? _config.osdWLq,
        osdWSnr: osdWSnr ?? _config.osdWSnr,
      );
    });

    // 同步到飞控
    if (osdWRssi != null)
      widget.setParameterSync('OSD_W_RSSI', osdWRssi.toDouble());
    if (osdWNsat != null)
      widget.setParameterSync('OSD_W_NSAT', osdWNsat.toDouble());
    if (osdWBatvolt != null)
      widget.setParameterSync('OSD_W_BATVOLT', osdWBatvolt);
    if (osdWTerr != null)
      widget.setParameterSync('OSD_W_TERR', osdWTerr.toDouble());
    if (osdWAvgcellv != null)
      widget.setParameterSync('OSD_W_AVGCELLV', osdWAvgcellv);
    if (osdWRestvolt != null)
      widget.setParameterSync('OSD_W_RESTVOLT', osdWRestvolt);
    if (osdWAcrvolt != null)
      widget.setParameterSync('OSD_W_ACRVOLT', osdWAcrvolt);
    if (osdWLq != null) widget.setParameterSync('OSD_W_LQ', osdWLq.toDouble());
    if (osdWSnr != null)
      widget.setParameterSync('OSD_W_SNR', osdWSnr.toDouble());
  }
}
