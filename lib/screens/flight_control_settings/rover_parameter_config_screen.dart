import 'dart:async';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../models/rover_parameter_config.dart';
import '../../utils/custom_alert.dart';
import '../../services/connection_service.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../widgets/rover_wiring_diagram.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/agc/agc.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';

/// ROVER/车船Parameter configuration全屏页面
///
/// 支持多种机型预设：阿克曼转向车、差速履带车、全向轮车、船艇
class RoverParameterConfigScreen extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;
  final Future<void> Function()? saveParametersToEeprom;

  const RoverParameterConfigScreen({
    super.key,
    required this.setParameterSync,
    this.saveParametersToEeprom,
  });

  @override
  State<RoverParameterConfigScreen> createState() =>
      _RoverParameterConfigScreenState();
}

class _RoverParameterConfigScreenState
    extends State<RoverParameterConfigScreen> {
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
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final config = _currentConfig;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);

    return AgcPageScaffold(
      title: l10n.roverConfigTitle,
      accentColor: AgcPalette.flightControl,
      onBack: () => Navigator.of(context).pop(),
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
                          AlwaysStoppedAnimation<Color>(glass.onSurface),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$_applyProgress/$_totalParams',
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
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
              onPressed: config != null ? _applyParameters : null,
              icon: const Icon(Icons.check),
              label: Text(l10n.roverConfigApplyParams),
              style: TextButton.styleFrom(
                backgroundColor: AgcStatus.success,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
            ),
          ),
      ],
      body: isMobile
          ? _buildMobileLayout(context, glass, config)
          : _buildDesktopLayout(context, glass, config),
    );
  }

  Widget _buildDesktopLayout(
      BuildContext context, ColorScheme glass, RoverParameterConfig? config) {
    return Row(
      children: [
        // 左侧选择面板
        Container(
          width: 340,
          decoration: BoxDecoration(
            color: glass.surfaceContainerHighest,
            border: Border(
              right: BorderSide(
                  color: glass.outlineVariant.withValues(alpha: 0.2)),
            ),
          ),
          child: _buildSelectionPanel(context, glass, isMobile: false),
        ),
        // 右侧内容区
        Expanded(
          child: _buildContentPanel(context, glass, config, isMobile: false),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(
      BuildContext context, ColorScheme glass, RoverParameterConfig? config) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 选择面板
          _buildMobileSelectionPanel(context, glass),
          const SizedBox(height: 16),
          // Tab切换
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildTabBar(context, glass),
          ),
          const SizedBox(height: 16),
          // 内容区
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _selectedTabIndex == 0
                ? _buildParameterPreviewPanel(context, glass, config,
                    isMobile: true)
                : _buildWiringPanel(context, glass, config, isMobile: true),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildTabBar(BuildContext context, ColorScheme glass) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: glass.surface,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildTabButton(
                glass, l10n.roverConfigTabPreview, 0, Icons.tune),
          ),
          Expanded(
            child: _buildTabButton(
                glass, l10n.roverConfigTabWiring, 1, Icons.electrical_services),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(
      ColorScheme glass, String label, int index, IconData icon) {
    final isSelected = _selectedTabIndex == index;
    return InkWell(
      onTap: () => setState(() => _selectedTabIndex = index),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcStatus.success.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                color: isSelected ? AgcStatus.success : glass.onSurface,
                size: 16),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AgcStatus.success : glass.onSurface,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileSelectionPanel(BuildContext context, ColorScheme glass) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        border: Border(
          bottom:
              BorderSide(color: glass.outlineVariant.withValues(alpha: 0.2)),
        ),
      ),
      child: _buildSelectionPanel(context, glass, isMobile: true),
    );
  }

  Widget _buildSelectionPanel(BuildContext context, ColorScheme glass,
      {required bool isMobile}) {
    final l10n = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 主类型选择
          Text(
            l10n.roverConfigStep1ChooseType,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (isMobile)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: RoverMainType.values.map((type) {
                return _buildMobileMainTypeCard(glass, type);
              }).toList(),
            )
          else
            ...RoverMainType.values
                .map((type) => _buildMainTypeCard(glass, type)),
          const SizedBox(height: 24),

          // 根据主类型显示不同选项
          if (_selectedMainType == RoverMainType.ackermann) ...[
            Text(
              l10n.roverConfigStep2SteeringDrive,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            // 转向方式
            Row(
              children: [
                Expanded(
                    child: _buildSteeringCard(
                        glass, RoverSteeringType.frontWheel)),
                const SizedBox(width: 8),
                Expanded(
                    child:
                        _buildSteeringCard(glass, RoverSteeringType.fourWheel)),
              ],
            ),
            const SizedBox(height: 8),
            // 驱动方式
            Row(
              children: RoverDriveType.values.map((drive) {
                return Expanded(
                    child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _buildDriveCard(glass, drive),
                ));
              }).toList(),
            ),
            const SizedBox(height: 24),
          ] else if (_selectedMainType == RoverMainType.omni) ...[
            Text(
              l10n.roverConfigStep2OmniType,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            if (isMobile)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: OmniFrameType.values
                    .map((type) => _buildMobileOmniCard(glass, type))
                    .toList(),
              )
            else
              ...OmniFrameType.values
                  .map((type) => _buildOmniTypeCard(glass, type)),
            const SizedBox(height: 24),
          ],

          // 尺寸选择
          Text(
            _selectedMainType == RoverMainType.boat
                ? l10n.roverConfigChooseBoatSize
                : l10n.roverConfigChooseSizeNumbered(
                    _selectedMainType == RoverMainType.ackermann ||
                            _selectedMainType == RoverMainType.omni
                        ? '3'
                        : '2',
                  ),
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: _getAvailableSizes().map((size) {
              return Expanded(
                  child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildSizeCard(glass, size),
              ));
            }).toList(),
          ),
        ],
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

  Widget _buildMainTypeCard(ColorScheme glass, RoverMainType type) {
    final isSelected = _selectedMainType == type;
    final icon = switch (type) {
      RoverMainType.ackermann => Icons.directions_car,
      RoverMainType.skidSteering => Icons.local_shipping,
      RoverMainType.omni => Icons.open_with,
      RoverMainType.boat => Icons.directions_boat,
    };
    final color = switch (type) {
      RoverMainType.ackermann => AgcStatus.info,
      RoverMainType.skidSteering => AgcStatus.warning,
      RoverMainType.omni => AgcSpaceColors.orbitalPurple,
      RoverMainType.boat => Colors.teal,
    };

    return InkWell(
      onTap: () {
        setState(() {
          _selectedMainType = type;
          if (type == RoverMainType.boat) {
            _selectedSize = RoverSizeCategory.boatSmall;
          } else if (type == RoverMainType.omni) {
            _selectedSize = RoverSizeCategory.small;
          } else {
            _selectedSize = RoverSizeCategory.medium;
          }
        });
      },
      borderRadius: BorderRadius.circular(AgcRadius.md),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.md),
          border: Border.all(
            color: isSelected
                ? color
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isSelected ? color : glass.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon,
                  color: isSelected ? Colors.white : color, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    type.labelZh,
                    style: TextStyle(
                      color: isSelected ? color : glass.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    type.description,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (isSelected) Icon(Icons.check_circle, color: color, size: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileMainTypeCard(ColorScheme glass, RoverMainType type) {
    final isSelected = _selectedMainType == type;
    final icon = switch (type) {
      RoverMainType.ackermann => Icons.directions_car,
      RoverMainType.skidSteering => Icons.local_shipping,
      RoverMainType.omni => Icons.open_with,
      RoverMainType.boat => Icons.directions_boat,
    };
    final color = switch (type) {
      RoverMainType.ackermann => AgcStatus.info,
      RoverMainType.skidSteering => AgcStatus.warning,
      RoverMainType.omni => AgcSpaceColors.orbitalPurple,
      RoverMainType.boat => Colors.teal,
    };

    return InkWell(
      onTap: () {
        setState(() {
          _selectedMainType = type;
          if (type == RoverMainType.boat) {
            _selectedSize = RoverSizeCategory.boatSmall;
          } else if (type == RoverMainType.omni) {
            _selectedSize = RoverSizeCategory.small;
          } else {
            _selectedSize = RoverSizeCategory.medium;
          }
        });
      },
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        width: (MediaQuery.of(context).size.width - 56) / 2,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? color
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? color : glass.onSurface, size: 24),
            const SizedBox(height: 6),
            Text(
              type.labelZh,
              style: TextStyle(
                color: isSelected ? color : glass.onSurface,
                fontSize: AgcType.bodySmall,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSteeringCard(ColorScheme glass, RoverSteeringType steering) {
    final isSelected = _selectedSteering == steering;
    return InkWell(
      onTap: () => setState(() => _selectedSteering = steering),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.indigo.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? Colors.indigo
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              steering.labelZh,
              style: TextStyle(
                color: isSelected ? Colors.indigo : glass.onSurface,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: AgcType.bodySmall,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDriveCard(ColorScheme glass, RoverDriveType drive) {
    final isSelected = _selectedDrive == drive;
    return InkWell(
      onTap: () => setState(() => _selectedDrive = drive),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcStatus.warning.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcStatus.warning
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Text(
          drive.labelZh,
          style: TextStyle(
            color: isSelected ? AgcStatus.warning : glass.onSurface,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: AgcType.bodySmall,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildOmniTypeCard(ColorScheme glass, OmniFrameType type) {
    final isSelected = _selectedOmniType == type;
    return InkWell(
      onTap: () => setState(() => _selectedOmniType = type),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcSpaceColors.orbitalPurple.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? AgcSpaceColors.orbitalPurple
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color:
                    isSelected ? AgcSpaceColors.orbitalPurple : glass.surface,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              child: Center(
                child: Text(
                  '${type.frameTypeValue}',
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : AgcSpaceColors.orbitalPurple,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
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
                    type.labelZh,
                    style: TextStyle(
                      color: isSelected
                          ? AgcSpaceColors.orbitalPurple
                          : glass.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    type.description,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: AgcType.micro,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle,
                  color: AgcSpaceColors.orbitalPurple, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileOmniCard(ColorScheme glass, OmniFrameType type) {
    final isSelected = _selectedOmniType == type;
    return InkWell(
      onTap: () => setState(() => _selectedOmniType = type),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        width: (MediaQuery.of(context).size.width - 72) / 2,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcSpaceColors.orbitalPurple.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcSpaceColors.orbitalPurple
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: isSelected
                    ? AgcSpaceColors.orbitalPurple.withValues(alpha: 0.2)
                    : glass.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Center(
                child: Text(
                  '${type.frameTypeValue}',
                  style: TextStyle(
                    color: isSelected
                        ? AgcSpaceColors.orbitalPurple
                        : glass.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              type.labelZh.split(' ')[0],
              style: TextStyle(
                color:
                    isSelected ? AgcSpaceColors.orbitalPurple : glass.onSurface,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: 11,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSizeCard(ColorScheme glass, RoverSizeCategory size) {
    final isSelected = _selectedSize == size;
    return InkWell(
      onTap: () => setState(() => _selectedSize = size),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcStatus.success.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? AgcStatus.success
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isSelected ? AgcStatus.success : glass.surface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Center(
                child: Text(
                  size.labelZh.substring(0, 1),
                  style: TextStyle(
                    color: isSelected ? Colors.white : AgcStatus.success,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              size.labelZh,
              style: TextStyle(
                color: isSelected ? AgcStatus.success : glass.onSurface,
                fontWeight: FontWeight.w600,
                fontSize: AgcType.bodySmall,
              ),
              textAlign: TextAlign.center,
            ),
            Text(
              size.sizeRange,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: AgcType.micro,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentPanel(
      BuildContext context, ColorScheme glass, RoverParameterConfig? config,
      {required bool isMobile}) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        // Tab切换（桌面端）
        if (!isMobile)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: glass.surface,
              border: Border(
                  bottom: BorderSide(
                      color: glass.outlineVariant.withValues(alpha: 0.2))),
            ),
            child: Row(
              children: [
                Expanded(
                    child: _buildTabButton(
                        glass, l10n.roverConfigTabPreview, 0, Icons.tune)),
                const SizedBox(width: 8),
                Expanded(
                    child: _buildTabButton(glass, l10n.roverConfigTabWiring, 1,
                        Icons.electrical_services)),
              ],
            ),
          ),
        // 内容区
        Expanded(
          child: _selectedTabIndex == 0
              ? _buildParameterPreviewPanel(context, glass, config,
                  isMobile: isMobile)
              : _buildWiringPanel(context, glass, config, isMobile: isMobile),
        ),
      ],
    );
  }

  Widget _buildParameterPreviewPanel(
      BuildContext context, ColorScheme glass, RoverParameterConfig? config,
      {required bool isMobile}) {
    final l10n = AppLocalizations.of(context)!;
    if (config == null) {
      return Center(
        child: Text(
          l10n.roverConfigSelectVehicleFirst,
          style: TextStyle(color: glass.onSurfaceVariant),
        ),
      );
    }

    final allParams = config.allParams;

    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶部信息栏
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AgcStatus.success.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border:
                  Border.all(color: AgcStatus.success.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: AgcStatus.success, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        config.key.displayName,
                        style: TextStyle(
                          color: glass.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        l10n.roverConfigParamsToApply(allParams.length),
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: AgcType.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AgcStatus.success,
                    borderRadius: BorderRadius.circular(AgcRadius.md),
                  ),
                  child: Text(
                    l10n.roverConfigParamsCountItems(allParams.length),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // 参数分类列表
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _buildParamCategories(context, glass, config),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildParamCategories(
      BuildContext context, ColorScheme glass, RoverParameterConfig config) {
    final l10n = AppLocalizations.of(context)!;
    final categories = <String, Map<String, double>>{};

    if (config.baseParams.isNotEmpty)
      categories[l10n.roverParamCategoryBase] = config.baseParams;
    if (config.pidParams.isNotEmpty)
      categories[l10n.roverParamCategorySteeringPid] = config.pidParams;
    if (config.filterParams.isNotEmpty)
      categories[l10n.roverParamCategoryFilter] = config.filterParams;
    if (config.navigationParams.isNotEmpty)
      categories[l10n.roverParamCategoryNavigation] = config.navigationParams;
    if (config.throttleParams.isNotEmpty)
      categories[l10n.roverParamCategoryThrottle] = config.throttleParams;
    if (config.speedParams.isNotEmpty)
      categories[l10n.roverParamCategorySpeed] = config.speedParams;
    if (config.turnParams.isNotEmpty)
      categories[l10n.roverParamCategoryTurn] = config.turnParams;
    if (config.servoParams.isNotEmpty)
      categories[l10n.roverParamCategoryServo] = config.servoParams;
    if (config.failsafeParams.isNotEmpty)
      categories[l10n.roverParamCategoryFailsafe] = config.failsafeParams;
    if (config.brakeParams.isNotEmpty)
      categories[l10n.roverParamCategoryBrake] = config.brakeParams;
    if (config.otherParams.isNotEmpty)
      categories[l10n.roverParamCategoryOther] = config.otherParams;

    return categories.entries
        .map((entry) => _buildParamCategory(glass, entry.key, entry.value))
        .expand((widget) => [widget, const SizedBox(height: 12)])
        .toList();
  }

  Widget _buildParamCategory(
      ColorScheme glass, String title, Map<String, double> params) {
    if (params.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder, color: glass.onSurface, size: 16),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  color: glass.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: glass.onSurface.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${params.length}',
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 400;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: params.entries.map((entry) {
                  final paramName = entry.key;
                  final paramValue = entry.value;
                  final unit = RoverParameterPreset.getParameterUnit(paramName);
                  final description =
                      RoverParameterPreset.getParameterDescription(paramName);

                  return Container(
                    width: isNarrow
                        ? double.infinity
                        : (constraints.maxWidth - 8) / 2,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: glass.surface,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                paramName,
                                style: TextStyle(
                                  color: glass.onSurface,
                                  fontSize: AgcType.bodySmall,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                description,
                                style: TextStyle(
                                  color: glass.onSurfaceVariant,
                                  fontSize: AgcType.micro,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: glass.onSurface.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(AgcRadius.xs),
                          ),
                          child: Text(
                            (unit?.isNotEmpty ?? false)
                                ? '${paramValue.toStringAsFixed(2)} $unit'
                                : paramValue.toStringAsFixed(2),
                            style: TextStyle(
                              color: glass.onSurface,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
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
        ],
      ),
    );
  }

  Widget _buildWiringPanel(
      BuildContext context, ColorScheme glass, RoverParameterConfig? config,
      {required bool isMobile}) {
    final l10n = AppLocalizations.of(context)!;
    if (config == null) {
      return Center(
        child: Text(
          l10n.roverConfigSelectVehicleFirst,
          style: TextStyle(color: glass.onSurfaceVariant),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 接线图表
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: glass.surface,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border: Border.all(
                    color: glass.outlineVariant.withValues(alpha: 0.2)),
              ),
              child: Column(
                children: [
                  Text(
                    l10n.roverConfigServoLayoutTitle,
                    style: TextStyle(
                      color: glass.onSurface,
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
                    size: isMobile ? 180 : 240,
                    color: AgcStatus.success,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // 接线说明文本
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AgcStatus.info.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border:
                    Border.all(color: AgcStatus.info.withValues(alpha: 0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: AgcStatus.info, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        l10n.roverConfigWiringCaption,
                        style: TextStyle(
                          color: glass.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    RoverParameterPreset.getWiringInstructions(config.key),
                    style: TextStyle(
                        color: glass.onSurface, fontSize: 13, height: 1.6),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // SERVO通道详细列表
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: glass.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border: Border.all(
                    color: glass.outlineVariant.withValues(alpha: 0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.roverConfigServoChannelTitle,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...config.servoChannels.map((channel) =>
                      _buildServoChannelRow(context, glass, channel)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServoChannelRow(
      BuildContext context, ColorScheme glass, ServoChannelConfig channel) {
    final l10n = AppLocalizations.of(context)!;
    final functionName =
        RoverParameterPreset.getServoFunctionName(channel.function);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: glass.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: channel.function == 0
                  ? glass.surfaceContainerHighest
                  : AgcStatus.success.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Text(
                'S${channel.servoNumber}',
                style: TextStyle(
                  color: channel.function == 0
                      ? glass.onSurfaceVariant
                      : AgcStatus.success,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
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
                    color: glass.onSurface,
                    fontWeight: FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                Text(
                  channel.physicalConnection,
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: glass.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AgcRadius.xs),
            ),
            child: Text(
              channel.function == 0
                  ? l10n.roverConfigServoUnconfigured
                  : l10n.roverConfigServoFunctionN(channel.function),
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _applyParameters() async {
    final config = _currentConfig;
    if (config == null) return;
    final l10n = AppLocalizations.of(context)!;

    setState(() {
      _isApplying = true;
      _applyProgress = 0;
      _totalParams = config.allParams.length;
    });

    final allParams = config.allParams;

    for (var i = 0; i < allParams.length; i++) {
      final entry = allParams.entries.elementAt(i);
      final success = await widget.setParameterSync(entry.key, entry.value);

      if (!mounted) return;
      if (success) {
        setState(() => _applyProgress = i + 1);
      } else {
        CustomAlert.showError(
            context, l10n.roverConfigSetParamFailed(entry.key));
        setState(() => _isApplying = false);
        return;
      }

      await Future.delayed(const Duration(milliseconds: 50));
    }

    // 保存到EEPROM
    if (widget.saveParametersToEeprom != null) {
      await widget.saveParametersToEeprom!();
    } else {
      if (!mounted) return;
      final p = Provider.of<TelemetryProvider>(context, listen: false);
      final t = p.resolveMavlinkAutopilotCommandTarget();
      await MavlinkCommandBuilder.saveParametersToEeprom(
        ConnectionService(),
        t.$1,
        t.$2,
      );
    }

    if (mounted) {
      setState(() => _isApplying = false);
      Navigator.of(context).pop(true);
    }
  }
}
