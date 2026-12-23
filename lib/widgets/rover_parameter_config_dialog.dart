import 'dart:async';
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../firmware/firmware_plugin_registry.dart';
import '../models/rover_parameter_config.dart';
import '../providers/telemetry_provider.dart';
import '../utils/custom_alert.dart';
import 'rover_wiring_diagram.dart';
import 'package:provider/provider.dart';
import '../protocol/mavlink_command_builder.dart';
import '../utils/app_text.dart';
import '../utils/config_data_i18n.dart';
import '../theme/agc_tokens.dart';

/// ROVER/车船Parameter configuration对话框
///
/// 支持多种机型预设：阿克曼转向车、差速履带车、全向轮车、船艇
class RoverParameterConfigDialog extends StatefulWidget {
  final TelemetryProvider provider;
  final Future<bool> Function(String, double) setParameterSync;
  final Future<void> Function()? saveParametersToEeprom;

  const RoverParameterConfigDialog({
    super.key,
    required this.provider,
    required this.setParameterSync,
    this.saveParametersToEeprom,
  });

  @override
  State<RoverParameterConfigDialog> createState() =>
      _RoverParameterConfigDialogState();
}

class _RoverParameterConfigDialogState
    extends State<RoverParameterConfigDialog> {
  // 选择状态
  RoverMainType _selectedMainType = RoverMainType.ackermann;
  RoverSizeCategory _selectedSize = RoverSizeCategory.medium;
  RoverSteeringType _selectedSteering = RoverSteeringType.frontWheel;
  RoverDriveType _selectedDrive = RoverDriveType.rearDrive;
  OmniFrameType _selectedOmniType = OmniFrameType.omniX;

  int _selectedTabIndex = 0; // 0=参数预览, 1=接线说明

  bool _isApplying = false;
  int _applyProgress = 0;
  int _totalParams = 0;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  String _mainTypeDescription(RoverMainType type) {
    switch (type) {
      case RoverMainType.ackermann:
        return _t(
            zh: AppText.ui('前轮转向+后驱/四驱，常见 RC 车'),
            en: 'Front steering with RWD/4WD, common for RC cars');
      case RoverMainType.skidSteering:
        return _t(
            zh: AppText.ui('左右独立驱动，可原地转向'),
            en: 'Independent left/right drive with pivot turns');
      case RoverMainType.omni:
        return _t(
            zh: AppText.ui('麦克纳姆/全向轮，可横向移动'),
            en: 'Mecanum/omni wheel, supports lateral motion');
      case RoverMainType.boat:
        return _t(
            zh: AppText.ui('水上船只，舵机控制方向'), en: 'Watercraft with servo-based steering');
    }
  }

  String _driveDescription(RoverDriveType drive) {
    switch (drive) {
      case RoverDriveType.frontDrive:
        return _t(zh: '前轮驱动，转向精准', en: 'Front-wheel drive, precise steering');
      case RoverDriveType.rearDrive:
        return _t(zh: '后轮驱动，操控灵活', en: 'Rear-wheel drive, agile handling');
      case RoverDriveType.fourDrive:
        return _t(zh: '四轮驱动，抓地力强', en: 'Four-wheel drive, strong traction');
    }
  }

  String _omniDescription(OmniFrameType type) {
    switch (type) {
      case OmniFrameType.omni3:
        return _t(
            zh: AppText.ui('三轮全向布局，可原地掉头'),
            en: '3-wheel omni layout with zero-radius turns');
      case OmniFrameType.omniX:
        return _t(zh: '四轮麦克纳姆 X 型布置', en: '4-wheel mecanum X layout');
      case OmniFrameType.omniPlus:
        return _t(zh: '四轮麦克纳姆 Plus 型布置', en: '4-wheel mecanum plus layout');
      case OmniFrameType.omni3Mecanum:
        return _t(zh: '三轮麦克纳姆/全向组合', en: '3-wheel mecanum/omni combination');
    }
  }

  String _sizePowerType(RoverSizeCategory size) {
    switch (size) {
      case RoverSizeCategory.small:
      case RoverSizeCategory.boatSmall:
        return _t(zh: '电动', en: 'Electric');
      case RoverSizeCategory.medium:
        return _t(zh: '电动/油动', en: 'Electric/Gas');
      case RoverSizeCategory.large:
      case RoverSizeCategory.boatLarge:
        return _t(zh: '油动/电动', en: 'Gas/Electric');
    }
  }

  String _configDisplayName() {
    switch (_selectedMainType) {
      case RoverMainType.ackermann:
        return _t(
            zh: '${_selectedSize.labelZh}${AppText.ui('阿克曼')}',
            en: '${_selectedSize.labelEn} Ackermann');
      case RoverMainType.skidSteering:
        return _t(
            zh: '${_selectedSize.labelZh}${AppText.ui('差速/履带')}',
            en: '${_selectedSize.labelEn} Skid Steering');
      case RoverMainType.omni:
        return _t(
            zh: '${_selectedSize.labelZh}${_selectedOmniType.labelZh}',
            en: '${_selectedSize.labelEn} ${_selectedOmniType.labelEn}');
      case RoverMainType.boat:
        return _t(
            zh: '${_selectedSize.labelZh}${AppText.ui('船艇')}',
            en: '${_selectedSize.labelEn} Boat');
    }
  }

  RoverConfigKey get _currentKey {
    switch (_selectedMainType) {
      case RoverMainType.ackermann:
        return RoverConfigKey.ackermann(
            _selectedSize, _selectedSteering, _selectedDrive);
      case RoverMainType.skidSteering:
        return RoverConfigKey.skidSteering(_selectedSize);
      case RoverMainType.omni:
        return RoverConfigKey.omni(_selectedOmniType, _selectedSize);
      case RoverMainType.boat:
        return RoverConfigKey.boat(
            _selectedSize.isBoat ? _selectedSize : RoverSizeCategory.boatSmall);
    }
  }

  RoverParameterConfig? get _currentConfig =>
      RoverParameterConfig.getConfig(_currentKey);

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final config = _currentConfig;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;

    final telemetry =
        Provider.of<TelemetryProvider>(context, listen: false).telemetryData;
    if (telemetry.autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      return AlertDialog(
        backgroundColor: glass.controlBackground,
        title: Text(AppText.tr('PX4 不支持此入口', 'Not supported on PX4')),
        content: Text(AppText.tr('PX4 机架/车船配置请使用 SYS_AUTOSTART 或全部参数编辑。', 'On PX4, configure the frame / rover / boat with SYS_AUTOSTART or All Parameters.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(AppText.tr('确定', 'OK')))
        ],
      );
    }

    return Scaffold(
      backgroundColor: glass.panelBackground,
      appBar: AppBar(
        backgroundColor: glass.panelBackground,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: glass.iconColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _t(zh: '车船机型预设', en: 'Rover/Boat presets'),
              style: TextStyle(
                color: glass.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              _t(
                  zh: AppText.ui('选择车型和尺寸，一键应用优化参数'),
                  en: 'Select vehicle type and size, then apply optimized parameters'),
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ],
        ),
        actions: [
          if (_isApplying)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(glass.iconColor),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$_applyProgress/$_totalParams',
                      style: TextStyle(
                        color: glass.textSecondary,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed:
                    config != null ? () => _applyParameters(config) : null,
                icon: const Icon(Icons.check),
                label: Text(_t(zh: '应用参数', en: 'Apply Parameters')),
                style: TextButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
            ),
        ],
      ),
      body: isMobile
          ? _buildMobileLayout(glass, config)
          : _buildDesktopLayout(glass, config),
    );
  }

  /// 桌面/平板布局：左右分栏
  Widget _buildDesktopLayout(
      FrostedGlassTheme glass, RoverParameterConfig? config) {
    return Row(
      children: [
        // 左侧选择面板
        Container(
          width: 320,
          decoration: BoxDecoration(
            color: glass.controlBackground,
            border: Border(
              right:
                  BorderSide(color: glass.panelBorder.withValues(alpha: 0.2)),
            ),
          ),
          child: _buildSelectionPanel(glass),
        ),
        // 右侧内容面板（带Tab切换）
        Expanded(
          child: _buildContentPanel(glass, config),
        ),
      ],
    );
  }

  /// 手机布局：上下分栏
  Widget _buildMobileLayout(
      FrostedGlassTheme glass, RoverParameterConfig? config) {
    return Column(
      children: [
        // 选择面板
        Expanded(
          flex: 2,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: _buildSelectionPanel(glass),
          ),
        ),
        const Divider(height: 1),
        // 内容面板（带Tab切换）
        Expanded(
          flex: 3,
          child: _buildContentPanel(glass, config),
        ),
      ],
    );
  }

  Widget _buildSelectionPanel(FrostedGlassTheme glass) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 第一级：主类型选择
            Text(
              _t(zh: '1. 选择车型类型', en: '1. Select vehicle type'),
              style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ...RoverMainType.values
                .map((type) => _buildMainTypeCard(glass, type)),
            const SizedBox(height: 20),

            // 根据主类型显示不同选项
            if (_selectedMainType == RoverMainType.ackermann) ...[
              // 阿克曼：转向方式 + 驱动方式 + 尺寸
              Text(
                _t(zh: '2. 选择转向方式', en: '2. Select steering mode'),
                style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...[RoverSteeringType.frontWheel, RoverSteeringType.fourWheel]
                  .map((steering) => _buildSteeringCard(glass, steering)),
              const SizedBox(height: 16),
              Text(
                _t(zh: '3. 选择驱动方式', en: '3. Select drive mode'),
                style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...RoverDriveType.values
                  .map((drive) => _buildDriveCard(glass, drive)),
              const SizedBox(height: 16),
            ] else if (_selectedMainType == RoverMainType.omni) ...[
              // 全向轮：选择Omni类型
              Text(
                _t(zh: '2. 选择全向轮类型', en: '2. Select omni-wheel type'),
                style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...OmniFrameType.values
                  .map((type) => _buildOmniTypeCard(glass, type)),
              const SizedBox(height: 16),
            ],

            // 尺寸选择（船用特殊尺寸）
            Text(
              _selectedMainType == RoverMainType.boat
                  ? _t(zh: '2. 选择船型尺寸', en: '2. Select boat size')
                  : _t(
                      zh: '${_selectedMainType == RoverMainType.ackermann || _selectedMainType == RoverMainType.omni ? '4' : '2'}${AppText.ui('. 选择尺寸')}',
                      en: '${_selectedMainType == RoverMainType.ackermann || _selectedMainType == RoverMainType.omni ? '4' : '2'}. Select size'),
              style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ..._getAvailableSizes().map((size) => _buildSizeCard(glass, size)),
          ],
        ),
      ),
    );
  }

  List<RoverSizeCategory> _getAvailableSizes() {
    switch (_selectedMainType) {
      case RoverMainType.boat:
        return [RoverSizeCategory.boatSmall, RoverSizeCategory.boatLarge];
      case RoverMainType.omni:
        return [RoverSizeCategory.small, RoverSizeCategory.medium];
      default:
        return [
          RoverSizeCategory.small,
          RoverSizeCategory.medium,
          RoverSizeCategory.large
        ];
    }
  }

  Widget _buildMainTypeCard(FrostedGlassTheme glass, RoverMainType type) {
    final isSelected = _selectedMainType == type;
    final icon = switch (type) {
      RoverMainType.ackermann => Icons.directions_car,
      RoverMainType.skidSteering => Icons.local_shipping,
      RoverMainType.omni => Icons.open_with,
      RoverMainType.boat => Icons.directions_boat,
    };
    final color = switch (type) {
      RoverMainType.ackermann => Colors.blue,
      RoverMainType.skidSteering => Colors.orange,
      RoverMainType.omni => Colors.purple,
      RoverMainType.boat => Colors.teal,
    };

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedMainType = type;
          // 切换类型时重置尺寸选择
          if (type == RoverMainType.boat) {
            _selectedSize = RoverSizeCategory.boatSmall;
          } else if (type == RoverMainType.omni) {
            _selectedSize = RoverSizeCategory.small;
          } else {
            _selectedSize = RoverSizeCategory.medium;
          }
        });
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.15)
              : glass.panelBackground,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected ? color : glass.panelBorder,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: isSelected ? color : glass.iconColor, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t(zh: type.labelZh, en: type.labelEn),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    _mainTypeDescription(type),
                    style: TextStyle(color: glass.textSecondary, fontSize: AgcType.micro),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (isSelected) Icon(Icons.check_circle, color: color, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildSteeringCard(
      FrostedGlassTheme glass, RoverSteeringType steering) {
    final isSelected = _selectedSteering == steering;
    return GestureDetector(
      onTap: () => setState(() => _selectedSteering = steering),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.indigo.withValues(alpha: 0.15)
              : glass.panelBackground,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected ? Colors.indigo : glass.panelBorder,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              steering == RoverSteeringType.frontWheel
                  ? Icons.arrow_forward
                  : steering == RoverSteeringType.rearWheel
                      ? Icons.arrow_back
                      : Icons.open_in_full,
              color: isSelected ? Colors.indigo : glass.iconColor,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _t(zh: steering.labelZh, en: steering.labelEn),
                style: TextStyle(
                  color: glass.textPrimary,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: AgcType.bodySmall,
                ),
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: Colors.indigo, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildDriveCard(FrostedGlassTheme glass, RoverDriveType drive) {
    final isSelected = _selectedDrive == drive;
    return GestureDetector(
      onTap: () => setState(() => _selectedDrive = drive),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.amber.withValues(alpha: 0.15)
              : glass.panelBackground,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected ? Colors.amber : glass.panelBorder,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              drive == RoverDriveType.fourDrive
                  ? Icons.all_inclusive
                  : Icons.circle,
              color: isSelected ? Colors.amber : glass.iconColor,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t(zh: drive.labelZh, en: drive.labelEn),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                  Text(
                    _driveDescription(drive),
                    style: TextStyle(color: glass.textSecondary, fontSize: 9),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: Colors.amber, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildOmniTypeCard(FrostedGlassTheme glass, OmniFrameType type) {
    final isSelected = _selectedOmniType == type;
    return GestureDetector(
      onTap: () => setState(() => _selectedOmniType = type),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.purple.withValues(alpha: 0.15)
              : glass.panelBackground,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected ? Colors.purple : glass.panelBorder,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.purple.withValues(alpha: 0.2)
                    : glass.controlBackground,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Center(
                child: Text(
                  '${type.frameTypeValue}',
                  style: TextStyle(
                    color: isSelected ? Colors.purple : glass.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t(zh: type.labelZh, en: type.labelEn),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                  Text(
                    _omniDescription(type),
                    style: TextStyle(color: glass.textSecondary, fontSize: 9),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: Colors.purple, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildSizeCard(FrostedGlassTheme glass, RoverSizeCategory size) {
    final isSelected = _selectedSize == size;
    return GestureDetector(
      onTap: () => setState(() => _selectedSize = size),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.green.withValues(alpha: 0.15)
              : glass.panelBackground,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected ? Colors.green : glass.panelBorder,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.green.withValues(alpha: 0.2)
                    : glass.controlBackground,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Center(
                child: Text(
                  _t(
                      zh: size.labelZh.substring(0, 1),
                      en: size.labelEn.substring(0, 1)),
                  style: TextStyle(
                    color: isSelected ? Colors.green : glass.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_t(zh: size.labelZh, en: size.labelEn)} '
                    '(${cfgText(size.sizeRange)})',
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                  Text(
                    '${size.weightRange} | ${_sizePowerType(size)}',
                    style: TextStyle(color: glass.textSecondary, fontSize: AgcType.micro),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: Colors.green, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildContentPanel(
      FrostedGlassTheme glass, RoverParameterConfig? config) {
    return Column(
      children: [
        // Tab切换
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: glass.panelBackground,
            border: Border(
                bottom: BorderSide(
                    color: glass.panelBorder.withValues(alpha: 0.2))),
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildTabButton(
                    glass, _t(zh: '参数预览', en: 'Parameters'), 0, Icons.tune),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildTabButton(
                    glass,
                    _t(zh: '接线说明', en: 'Wiring guide'),
                    1,
                    Icons.electrical_services),
              ),
            ],
          ),
        ),
        // 内容区
        Expanded(
          child: _selectedTabIndex == 0
              ? _buildParameterPreviewPanel(glass, config)
              : _buildWiringPanel(glass, config),
        ),
      ],
    );
  }

  Widget _buildTabButton(
      FrostedGlassTheme glass, String label, int index, IconData icon) {
    final isSelected = _selectedTabIndex == index;
    return InkWell(
      onTap: () => setState(() => _selectedTabIndex = index),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.green.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? Colors.green
                : glass.panelBorder.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                color: isSelected ? Colors.green : glass.iconColor, size: 18),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.green : glass.textPrimary,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildParameterPreviewPanel(
      FrostedGlassTheme glass, RoverParameterConfig? config) {
    if (config == null) {
      return Center(
        child: Text(_t(zh: '请选择车辆预设', en: 'Please select a vehicle preset'),
            style: TextStyle(color: glass.textSecondary)),
      );
    }

    final allParams = config.allParams;

    return Container(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶部信息栏
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(color: Colors.green.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.green, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _configDisplayName(),
                        style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        _t(
                            zh: '${AppText.ui('共 ')}${allParams.length}${AppText.ui(' 项参数将被应用')}',
                            en: '${allParams.length} parameters will be applied'),
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green,
                    borderRadius: BorderRadius.circular(AgcRadius.md),
                  ),
                  child: Text(
                    _t(
                        zh: '${allParams.length}${AppText.ui('项')}',
                        en: '${allParams.length} items'),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: AgcType.micro,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // 参数分类列表
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildParamCategory(glass,
                      _t(zh: '基础设置', en: 'Basic Settings'), config.baseParams),
                  _buildParamCategory(glass,
                      _t(zh: '转向PID', en: 'Steering PID'), config.pidParams),
                  _buildParamCategory(
                      glass, _t(zh: '滤波器', en: 'Filters'), config.filterParams),
                  _buildParamCategory(glass, _t(zh: '导航', en: 'Navigation'),
                      config.navigationParams),
                  _buildParamCategory(
                      glass,
                      _t(zh: '油门设置', en: 'Throttle Settings'),
                      config.throttleParams),
                  _buildParamCategory(glass, _t(zh: '速度限制', en: 'Speed Limits'),
                      config.speedParams),
                  _buildParamCategory(
                      glass,
                      _t(zh: '转向参数', en: 'Steering Parameters'),
                      config.turnParams),
                  _buildParamCategory(
                      glass,
                      _t(zh: '舵机配置', en: 'Servo Configuration'),
                      config.servoParams),
                  _buildParamCategory(glass, _t(zh: '失效保护', en: 'Failsafe'),
                      config.failsafeParams),
                  _buildParamCategory(glass,
                      _t(zh: '刹车设置', en: 'Brake Settings'), config.brakeParams),
                  _buildParamCategory(
                      glass,
                      _t(zh: '其他参数', en: 'Other Parameters'),
                      config.otherParams),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWiringPanel(
      FrostedGlassTheme glass, RoverParameterConfig? config) {
    if (config == null) {
      return Center(
        child: Text(_t(zh: '请选择车辆预设', en: 'Please select a vehicle preset'),
            style: TextStyle(color: glass.textSecondary)),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 接线图表与说明并排布局
            LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 500;
                if (isNarrow) {
                  // 窄屏使用上下布局
                  return Column(
                    children: [
                      // 接线图表
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: glass.panelBackground,
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          border: Border.all(
                              color: glass.panelBorder.withValues(alpha: 0.2)),
                        ),
                        child: Column(
                          children: [
                            Text(
                              _t(zh: '舵机接线布局图', en: 'Servo wiring layout'),
                              style: TextStyle(
                                color: glass.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 16),
                            RoverWiringDiagram(
                              mainType: _selectedMainType,
                              omniType: _selectedMainType == RoverMainType.omni
                                  ? _selectedOmniType
                                  : null,
                              size: 180,
                              color: Colors.green,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      // 接线说明文本
                      _buildWiringInstructionsCard(glass, config),
                    ],
                  );
                }
                // 宽屏使用左右布局
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 左侧：接线图表
                    Expanded(
                      flex: 2,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: glass.panelBackground,
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          border: Border.all(
                              color: glass.panelBorder.withValues(alpha: 0.2)),
                        ),
                        child: Column(
                          children: [
                            Text(
                              _t(zh: '舵机接线布局图', en: 'Servo wiring layout'),
                              style: TextStyle(
                                color: glass.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 16),
                            RoverWiringDiagram(
                              mainType: _selectedMainType,
                              omniType: _selectedMainType == RoverMainType.omni
                                  ? _selectedOmniType
                                  : null,
                              size: 180,
                              color: Colors.green,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // 右侧：接线说明
                    Expanded(
                      flex: 3,
                      child: _buildWiringInstructionsCard(glass, config),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            // SERVO通道详细列表
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: glass.controlBackground,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border:
                    Border.all(color: glass.panelBorder.withValues(alpha: 0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t(zh: '舵机通道配置', en: 'Servo channel configuration'),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...config.servoChannels
                      .map((channel) => _buildServoChannelRow(glass, channel)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建接线说明卡片
  Widget _buildWiringInstructionsCard(
      FrostedGlassTheme glass, RoverParameterConfig config) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: Colors.blue, size: 16),
              const SizedBox(width: 8),
              Text(
                _t(zh: '接线说明', en: 'Wiring instructions'),
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            RoverParameterPreset.getWiringInstructions(config.key),
            style:
                TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildServoChannelRow(
      FrostedGlassTheme glass, ServoChannelConfig channel) {
    final functionName =
        RoverParameterPreset.getServoFunctionName(channel.function);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: glass.panelBackground,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: channel.function == 0
                  ? glass.controlBackground
                  : Colors.green.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Text(
                'S${channel.servoNumber}',
                style: TextStyle(
                  color: channel.function == 0
                      ? glass.textSecondary
                      : Colors.green,
                  fontWeight: FontWeight.bold,
                  fontSize: AgcType.bodySmall,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  functionName,
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontWeight: FontWeight.w500,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
                Text(
                  channel.physicalConnection,
                  style: TextStyle(color: glass.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: glass.controlBackground,
              borderRadius: BorderRadius.circular(AgcRadius.xs),
            ),
            child: Text(
              channel.function == 0
                  ? _t(zh: '未配置', en: 'Not configured')
                  : _t(
                      zh: '${AppText.ui('功能')}${channel.function}',
                      en: 'Function ${channel.function}'),
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.micro,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParamCategory(
      FrostedGlassTheme glass, String title, Map<String, double> params) {
    if (params.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: glass.panelBackground.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.panelBorder.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 分类标题
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: glass.panelBackground,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(8)),
            ),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 14,
                  decoration: BoxDecoration(
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(2)),
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: AgcType.bodySmall,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${params.length}',
                    style: TextStyle(
                        color: Colors.green,
                        fontSize: AgcType.micro,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          // 参数列表
          Padding(
            padding: const EdgeInsets.all(10),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: params.entries.map((entry) {
                    final desc =
                        RoverParameterPreset.getParameterDescription(entry.key);
                    final unit =
                        RoverParameterPreset.getParameterUnit(entry.key);
                    return Container(
                      width: constraints.maxWidth > 400
                          ? (constraints.maxWidth - 8) / 2
                          : double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: glass.controlBackground,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.key,
                                  style: TextStyle(
                                    color: glass.textPrimary,
                                    fontSize: AgcType.micro,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (desc != entry.key)
                                  Text(
                                    desc,
                                    style: TextStyle(
                                        color: glass.textSecondary,
                                        fontSize: 8),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: glass.panelBackground,
                              borderRadius: BorderRadius.circular(AgcRadius.xs),
                            ),
                            child: Text(
                              unit != null
                                  ? '${entry.value.toStringAsFixed(entry.value == entry.value.toInt() ? 0 : 2)} $unit'
                                  : entry.value.toStringAsFixed(
                                      entry.value == entry.value.toInt()
                                          ? 0
                                          : 2),
                              style: TextStyle(
                                color: glass.textPrimary,
                                fontSize: AgcType.micro,
                                fontWeight: FontWeight.w500,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _applyParameters(RoverParameterConfig config) async {
    setState(() {
      _isApplying = true;
      _totalParams = config.allParams.length;
      _applyProgress = 0;
    });

    int successCount = 0;
    int failCount = 0;

    for (final entry in config.allParams.entries) {
      try {
        final result = await widget.setParameterSync(entry.key, entry.value);
        if (result) {
          successCount++;
        } else {
          failCount++;
        }
      } catch (_) {
        failCount++;
      }
      if (!mounted) return;
      setState(() => _applyProgress++);
      await Future.delayed(const Duration(milliseconds: 20));
    }

    if (widget.saveParametersToEeprom != null) {
      try {
        await widget.saveParametersToEeprom!();
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() => _isApplying = false);

    if (mounted) {
      CustomAlert.showSuccess(
        context,
        _t(
            zh: '${AppText.ui('参数应用完成：成功 ')}${successCount}${AppText.ui(' 项，失败 ')}${failCount}${AppText.ui(' 项')}',
            en: 'Parameter apply completed: $successCount succeeded, $failCount failed'),
        duration: const Duration(seconds: 3),
      );

      // === 关键修复：通知主界面刷新「当前机架配置」卡片 ===
      if (failCount == 0) {
        // 强制刷新关键机架参数，让 quick_settings 和 vehicle detector 重新识别
        widget.provider
            .invalidateParametersByNames(['FRAME_CLASS', 'FRAME_TYPE']);
        widget.provider.requestParametersByNames(['FRAME_CLASS', 'FRAME_TYPE']);

        // 给 UI 一点时间更新
        Future.delayed(const Duration(milliseconds: 800), () {
          if (mounted) {
            widget.provider.notifyListeners(); // 触发所有 Consumer/Selector 重建
          }
        });
      }

      if (failCount == 0) {
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted) Navigator.of(context).pop(true);
        });
      }
    }
  }
}

/// 显示ROVERParameter configuration全屏页面
Future<bool?> showRoverParameterConfigDialog({
  required BuildContext context,
  required TelemetryProvider provider,
  required Future<bool> Function(String, double) setParameterSync,
  Future<void> Function()? saveParametersToEeprom,
}) {
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (context) => RoverParameterConfigDialog(
        provider: provider,
        setParameterSync: setParameterSync,
        saveParametersToEeprom: saveParametersToEeprom,
      ),
    ),
  );
}
