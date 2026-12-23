import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/mission_item.dart';
import '../utils/survey_planner.dart';
import '../utils/custom_alert.dart';
import '../config/app_theme.dart';
import 'frosted_glass.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 区域规划对话框
class SurveyPlanningDialog extends StatefulWidget {
  final List<LatLng>? polygon;
  final LatLng? center;

  const SurveyPlanningDialog({
    super.key,
    this.polygon,
    this.center,
  });

  @override
  State<SurveyPlanningDialog> createState() => _SurveyPlanningDialogState();
}

class _SurveyPlanningDialogState extends State<SurveyPlanningDialog> {
  final TextEditingController _spacingController =
      TextEditingController(text: '20.0');
  final TextEditingController _angleController =
      TextEditingController(text: '0.0');
  final TextEditingController _altitudeController =
      TextEditingController(text: '50.0');
  final TextEditingController _radiusController =
      TextEditingController(text: '100.0');

  SurveyMode _mode = SurveyMode.grid;
  List<LatLng> _polygon = [];

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    if (widget.polygon != null) {
      _polygon = List.from(widget.polygon!);
    }
  }

  @override
  void dispose() {
    _spacingController.dispose();
    _angleController.dispose();
    _altitudeController.dispose();
    _radiusController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      child: SizedBox(
        width: 500,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 600),
          child: FrostedGlassPanel(
            radius: AgcRadius.md,
            showBorder: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 标题栏
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: glass.buttonBackground,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(12),
                      topRight: Radius.circular(12),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        _t(zh: '区域规划', en: 'Area Planning'),
                        style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(Icons.close, color: glass.iconColor),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                // 内容
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 规划模式
                        _buildSectionTitle(_t(zh: '规划模式', en: 'Planning Mode')),
                        _buildModeSelector(),
                        const SizedBox(height: 16),
                        // 参数设置
                        _buildSectionTitle(_t(zh: '参数设置', en: 'Parameter Settings')),
                        if (_mode == SurveyMode.grid) ...[
                          _buildTextField(_t(zh: '扫描间距 (m)', en: 'Scan spacing (m)'),
                              _spacingController, Icons.straighten),
                          const SizedBox(height: 12),
                          _buildTextField(
                              _t(
                                  zh: AppText.ui('扫描角度（正北为 0°，顺时针）'),
                                  en: 'Scan angle (true north 0°, clockwise)'),
                              _angleController,
                              Icons.rotate_right),
                        ] else ...[
                          _buildTextField(
                              _t(zh: '扫描半径 (m)', en: 'Scan radius (m)'),
                              _radiusController,
                              Icons.radio_button_unchecked),
                          const SizedBox(height: 12),
                          _buildTextField(_t(zh: '扫描间距 (m)', en: 'Scan spacing (m)'),
                              _spacingController, Icons.straighten),
                        ],
                        const SizedBox(height: 12),
                        _buildTextField(_t(zh: '飞行高度 (m)', en: 'Flight altitude (m)'),
                            _altitudeController, Icons.height),
                        const SizedBox(height: 16),
                        // 提示
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info,
                                  color: Colors.blue, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _mode == SurveyMode.grid
                                      ? _t(
                                          zh: AppText.ui('网格测绘：在地图上绘制多边形。扫描角度遵循相对航点约定：正北为 0°，顺时针递增（90° 表示向东扫描）。'),
                                          en: 'Grid survey: draw a polygon on the map. Scan angle follows relative waypoint convention: true north is 0°, increasing clockwise (90° means eastbound passes).')
                                      : _t(
                                          zh: AppText.ui('螺旋测绘：从中心点向外螺旋扫描。'),
                                          en: 'Spiral survey: scan outward from the center point in a spiral.'),
                                  style: TextStyle(
                                      color: glass.textSecondary, fontSize: AgcType.bodySmall),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // 按钮栏
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: glass.buttonBackground,
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(_t(zh: '取消', en: 'Cancel')),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: _generateMission,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                        ),
                        child: Text(_t(zh: '生成任务', en: 'Generate Mission')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    final glass = FrostedGlassTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          color: glass.textSecondary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildModeSelector() {
    final glass = FrostedGlassTheme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.panelBorder.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child:
                _buildModeButton(
                    _t(zh: '网格测绘', en: 'Grid Survey'),
                    SurveyMode.grid,
                    Icons.grid_on),
          ),
          Expanded(
            child: _buildModeButton(
                _t(zh: '螺旋测绘', en: 'Spiral Survey'),
                SurveyMode.spiral,
                Icons.radio_button_unchecked),
          ),
        ],
      ),
    );
  }

  Widget _buildModeButton(String label, SurveyMode mode, IconData icon) {
    final glass = FrostedGlassTheme.of(context);
    final isSelected = _mode == mode;
    return InkWell(
      onTap: () {
        setState(() {
          _mode = mode;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.blue.withValues(alpha: 0.3)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? Colors.blue : glass.textSecondary),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? glass.textPrimary : glass.textSecondary,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(
      String label, TextEditingController controller, IconData icon) {
    final glass = FrostedGlassTheme.of(context);
    return TextField(
      controller: controller,
      style: TextStyle(color: glass.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: glass.textSecondary),
        prefixIcon: Icon(icon, color: glass.iconColor),
        filled: true,
        fillColor: glass.controlBackground,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          borderSide:
              BorderSide(color: glass.panelBorder.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          borderSide:
              BorderSide(color: glass.panelBorder.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          borderSide: const BorderSide(color: Colors.blue),
        ),
      ),
      keyboardType: TextInputType.numberWithOptions(decimal: true),
    );
  }

  void _generateMission() {
    try {
      final spacing = double.parse(_spacingController.text);
      final altitude = double.parse(_altitudeController.text);

      List<MissionItem> waypoints;

      if (_mode == SurveyMode.grid) {
        if (_polygon.isEmpty) {
          CustomAlert.showWarning(
              context, _t(zh: '请先在地图上绘制测绘区域', en: 'Please draw the survey area on the map first'));
          return;
        }

        final angle = double.parse(_angleController.text);
        waypoints = SurveyPlanner.generateGridSurvey(
          polygon: _polygon,
          spacing: spacing,
          angle: angle,
          altitude: altitude,
        );
      } else {
        if (widget.center == null) {
          CustomAlert.showWarning(
              context, _t(zh: '请先选择中心点', en: 'Please select the center point first'));
          return;
        }

        final radius = double.parse(_radiusController.text);
        waypoints = SurveyPlanner.generateSpiralSurvey(
          center: widget.center!,
          radius: radius,
          spacing: spacing,
          altitude: altitude,
        );
      }

      if (waypoints.isEmpty) {
        CustomAlert.showError(
            context, _t(zh: '无法生成任务，请检查参数', en: 'Unable to generate mission, please check parameters'));
        return;
      }

      Navigator.of(context).pop(waypoints);
    } catch (e) {
      CustomAlert.showError(
          context, _t(zh: '参数错误：$e', en: 'Parameter error: $e'));
    }
  }
}

enum SurveyMode {
  grid,
  spiral,
}
