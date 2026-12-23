import 'package:flutter/material.dart';
import '../models/flight_log_parameter_config.dart';
import '../config/app_theme.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 飞行日志参数选择对话框
/// 支持选择要在数据面板和图表中显示的参数
class FlightLogParameterSelector extends StatefulWidget {
  final Set<String> visibleParameters; // 当前在数据面板中可见的参数
  final Set<String> chartParameters; // 当前在图表中显示的参数
  final Function(Set<String> visibleParams, Set<String> chartParams)
      onSelectionChanged;

  const FlightLogParameterSelector({
    super.key,
    required this.visibleParameters,
    required this.chartParameters,
    required this.onSelectionChanged,
  });

  @override
  State<FlightLogParameterSelector> createState() =>
      _FlightLogParameterSelectorState();
}

class _FlightLogParameterSelectorState
    extends State<FlightLogParameterSelector> {
  late Set<String> _visibleParameters;
  late Set<String> _chartParameters;
  final Map<FlightLogParameterCategory, bool> _expandedCategories = {};

  @override
  void initState() {
    super.initState();
    _visibleParameters = Set.from(widget.visibleParameters);
    _chartParameters = Set.from(widget.chartParameters);
    // 默认展开所有分类
    for (final category in FlightLogParameterCategory.values) {
      _expandedCategories[category] = true;
    }
  }

  void _toggleVisible(String paramId) {
    setState(() {
      if (_visibleParameters.contains(paramId)) {
        _visibleParameters.remove(paramId);
      } else {
        _visibleParameters.add(paramId);
      }
    });
  }

  void _toggleChart(String paramId) {
    setState(() {
      if (_chartParameters.contains(paramId)) {
        _chartParameters.remove(paramId);
      } else {
        _chartParameters.add(paramId);
      }
    });
  }

  void _applySelection() {
    widget.onSelectionChanged(_visibleParameters, _chartParameters);
    Navigator.of(context).pop();
  }

  void _resetToDefaults() {
    setState(() {
      _visibleParameters =
          FlightLogParameterConfig.getDefaultVisibleParameterIds();
      _chartParameters.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final parametersByCategory =
        FlightLogParameterConfig.getParametersByCategory();
    final glass = FrostedGlassTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      backgroundColor: isDark ? glass.controlBackground : Colors.white,
      child: Container(
        width: MediaQuery.of(context).size.width * 0.9,
        height: MediaQuery.of(context).size.height * 0.8,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // 标题栏
            Row(
              children: [
                Text(
                  AppText.ui('参数选择'),
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _resetToDefaults,
                  child: const Text('Restore default',
                      style: TextStyle(color: Colors.blue)),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel',
                      style: TextStyle(color: Colors.grey)),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _applySelection,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                  ),
                  child: Text('Confirm',
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onPrimary)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // 说明文字
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: glass.controlBackground,
                borderRadius: BorderRadius.circular(AgcRadius.xs),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Colors.blue, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppText.ui('勾选"显示"将在数据面板中显示该参数，勾选"图表"将在折线图中绘制该参数'),
                      style: TextStyle(
                        color: glass.textSecondary,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // 参数列表
            Expanded(
              child: ListView(
                children: [
                  for (final category in FlightLogParameterCategory.values)
                    _buildCategorySection(
                      category,
                      parametersByCategory[category] ?? [],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategorySection(
    FlightLogParameterCategory category,
    List<FlightLogParameter> parameters,
  ) {
    if (parameters.isEmpty) return const SizedBox.shrink();

    final isExpanded = _expandedCategories[category] ?? true;
    final glass = FrostedGlassTheme.of(context);

    return Card(
      color: glass.controlBackground,
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          // 分类标题（可展开/收起）
          InkWell(
            onTap: () {
              setState(() {
                _expandedCategories[category] = !isExpanded;
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    isExpanded ? Icons.expand_less : Icons.expand_more,
                    color: glass.iconColor,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    FlightLogParameterConfig.getCategoryName(category),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${parameters.length}${AppText.ui(' 项')}',
                    style: TextStyle(
                      color: glass.textSecondary,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // 参数列表（按对话框宽度自动多列，宽屏可并排多格）
          if (isExpanded)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 340,
                mainAxisExtent: 64,
                crossAxisSpacing: 4,
                mainAxisSpacing: 0,
              ),
              itemCount: parameters.length,
              itemBuilder: (context, index) =>
                  _buildParameterItem(parameters[index]),
            ),
        ],
      ),
    );
  }

  Widget _buildParameterItem(FlightLogParameter param) {
    final glass = FrostedGlassTheme.of(context);
    final isVisible = _visibleParameters.contains(param.id);
    final isInChart = _chartParameters.contains(param.id);
    // 飞行模式是字符串，不能用于图表
    final canUseInChart = param.id != 'flightMode';

    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: glass.dividerColor,
            width: 1,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            // 参数名称
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    param.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: glass.textPrimary, fontSize: 13),
                  ),
                  if (param.unit != null)
                    Text(
                      param.unit!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: glass.textSecondary,
                        fontSize: AgcType.micro,
                      ),
                    ),
                ],
              ),
            ),
            // 显示复选框
            Checkbox(
              value: isVisible,
              onChanged: (value) => _toggleVisible(param.id),
              activeColor: Colors.blue,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            Text(
              AppText.ui('显示'),
              style: TextStyle(color: glass.textPrimary, fontSize: 11),
            ),
            const SizedBox(width: 4),
            // 图表复选框（飞行模式除外）
            if (canUseInChart) ...[
              Checkbox(
                value: isInChart,
                onChanged: (value) => _toggleChart(param.id),
                activeColor: Colors.green,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              Text(
                AppText.ui('图表'),
                style: TextStyle(color: glass.textPrimary, fontSize: 11),
              ),
            ] else
              const SizedBox(width: 36),
          ],
        ),
      ),
    );
  }
}
