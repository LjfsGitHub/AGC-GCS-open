import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../models/heli_parameter_config.dart';
import '../../utils/custom_alert.dart';
import '../../services/connection_service.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/agc/agc.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';

/// 直升机Parameter configuration全屏页面（支持6种机型预设）
///
/// 6种机型：小型/中型/大型单旋翼 + 共轴/纵列式/横列式双旋翼
class HeliParameterConfigScreen extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;
  final Future<void> Function()? saveParametersToEeprom;

  const HeliParameterConfigScreen({
    super.key,
    required this.setParameterSync,
    this.saveParametersToEeprom,
  });

  @override
  State<HeliParameterConfigScreen> createState() =>
      _HeliParameterConfigScreenState();
}

class _HeliParameterConfigScreenState extends State<HeliParameterConfigScreen> {
  // 两级选择状态
  HeliMainType _selectedMainType = HeliMainType.traditional;
  HeliSizeCategory _selectedSize = HeliSizeCategory.medium;
  HeliDualMode? _selectedDualMode = HeliDualMode.coaxial;
  HeliDualSizeCategory _selectedDualSize = HeliDualSizeCategory.medium;

  // Tab切换状态：0=参数预览, 1=接线说明
  int _selectedTabIndex = 0;

  bool _isApplying = false;
  int _applyProgress = 0;
  int _totalParams = 0;

  HeliConfigKey get _currentKey {
    if (_selectedMainType == HeliMainType.traditional) {
      return HeliConfigKey.traditional(_selectedSize);
    } else {
      return HeliConfigKey.dualRotor(
        _selectedDualMode ?? HeliDualMode.coaxial,
        _selectedDualSize,
      );
    }
  }

  HeliParameterConfig? get _currentConfig =>
      HeliParameterConfig.getConfig(_currentKey);

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final config = _currentConfig;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);

    return AgcPageScaffold(
      title: l10n.heliConfigTitle,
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
              label: Text(l10n.heliConfigApplyParams),
              style: TextButton.styleFrom(
                backgroundColor: AgcStatus.info,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
            ),
          ),
      ],
      body: isMobile
          ? _buildMobileLayout(glass, config, l10n)
          : _buildDesktopLayout(glass, config, l10n),
    );
  }

  /// 桌面/平板布局：左右分栏
  Widget _buildDesktopLayout(
      ColorScheme glass, HeliParameterConfig? config, AppLocalizations l10n) {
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
          child: _buildSelectionPanel(glass, l10n),
        ),
        // 右侧内容面板（带Tab切换）
        Expanded(
          child: _buildContentPanel(glass, config, l10n),
        ),
      ],
    );
  }

  /// 手机布局：上下分栏，选择面板可折叠
  Widget _buildMobileLayout(
      ColorScheme glass, HeliParameterConfig? config, AppLocalizations l10n) {
    return Column(
      children: [
        // 选择面板（紧凑版）
        Expanded(
          flex: 2,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: _buildMobileSelectionPanel(glass, l10n),
          ),
        ),
        const Divider(height: 1),
        // 内容面板（带Tab切换）
        Expanded(
          flex: 3,
          child: _buildContentPanel(glass, config, l10n),
        ),
      ],
    );
  }

  /// 手机端选择面板（紧凑版）
  Widget _buildMobileSelectionPanel(ColorScheme glass, AppLocalizations l10n) {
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
          // 主类型选择
          Text(
            l10n.heliConfigStep1MainType,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildMobileMainTypeCard(
                  glass,
                  HeliMainType.traditional,
                  l10n.heliConfigTraditionalMobileTitle,
                  l10n.heliConfigTraditionalMobileSubtitle,
                  Icons.flight_takeoff,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMobileMainTypeCard(
                  glass,
                  HeliMainType.dualRotor,
                  l10n.heliConfigDualMobileTitle,
                  l10n.heliConfigDualMobileSubtitle,
                  Icons.flip,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_selectedMainType == HeliMainType.traditional) ...[
            Text(
              l10n.heliConfigStep2Size,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildMobileSizeCard(
                      glass, HeliSizeCategory.small, l10n.heliSizeSmall),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMobileSizeCard(
                      glass, HeliSizeCategory.medium, l10n.heliSizeMedium),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMobileSizeCard(
                      glass, HeliSizeCategory.large, l10n.heliSizeLarge),
                ),
              ],
            ),
          ] else ...[
            Text(
              l10n.heliConfigStep2DualMode,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildMobileDualModeCard(
                      glass, HeliDualMode.coaxial, l10n.heliDualModeCoaxial),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMobileDualModeCard(
                      glass, HeliDualMode.tandem, l10n.heliDualModeTandem),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMobileDualModeCard(glass,
                      HeliDualMode.transverse, l10n.heliDualModeTransverse),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              l10n.heliConfigStep3DualSize,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildMobileDualSizeCard(
                      glass, HeliDualSizeCategory.small, l10n.heliSizeSmall),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMobileDualSizeCard(
                      glass, HeliDualSizeCategory.medium, l10n.heliSizeMedium),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMobileDualSizeCard(
                      glass, HeliDualSizeCategory.large, l10n.heliSizeLarge),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// 手机端主类型卡片
  Widget _buildMobileMainTypeCard(
    ColorScheme glass,
    HeliMainType type,
    String title,
    String subtitle,
    IconData icon,
  ) {
    final isSelected = _selectedMainType == type;

    return InkWell(
      onTap: () => setState(() => _selectedMainType = type),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcStatus.info.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcStatus.info
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: isSelected ? AgcStatus.info : glass.onSurface,
              size: 20,
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? AgcStatus.info : glass.onSurface,
                fontSize: AgcType.bodySmall,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              textAlign: TextAlign.center,
            ),
            Text(
              subtitle,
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

  /// 手机端尺寸卡片
  Widget _buildMobileSizeCard(
      ColorScheme glass, HeliSizeCategory size, String label) {
    final isSelected = _selectedSize == size;

    return InkWell(
      onTap: () => setState(() => _selectedSize = size),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcStatus.success.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcStatus.success
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? AgcStatus.success : glass.onSurface,
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  /// 手机端双旋翼模式卡片
  Widget _buildMobileDualModeCard(
      ColorScheme glass, HeliDualMode mode, String label) {
    final isSelected = _selectedDualMode == mode;

    return InkWell(
      onTap: () => setState(() => _selectedDualMode = mode),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcStatus.info.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcStatus.info
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? AgcStatus.info : glass.onSurface,
              fontSize: AgcType.bodySmall,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  /// 手机端双旋翼尺寸卡片
  Widget _buildMobileDualSizeCard(
      ColorScheme glass, HeliDualSizeCategory size, String label) {
    final isSelected = _selectedDualSize == size;

    return InkWell(
      onTap: () => setState(() => _selectedDualSize = size),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcStatus.success.withValues(alpha: 0.1)
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcStatus.success
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? AgcStatus.success : glass.onSurface,
              fontSize: AgcType.bodySmall,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  /// 桌面端选择面板
  Widget _buildSelectionPanel(ColorScheme glass, AppLocalizations l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 主类型选择
          Text(
            l10n.heliConfigStep1MainType,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          _buildMainTypeCard(
            glass,
            HeliMainType.traditional,
            l10n.heliConfigTraditionalDesktopTitle,
            l10n.heliConfigTraditionalDesktopDesc,
            Icons.flight_takeoff,
            AgcStatus.info,
          ),
          const SizedBox(height: 8),
          _buildMainTypeCard(
            glass,
            HeliMainType.dualRotor,
            l10n.heliConfigDualDesktopTitle,
            l10n.heliConfigDualDesktopDesc,
            Icons.flip,
            AgcSpaceColors.orbitalPurple,
          ),
          const SizedBox(height: 24),

          // 第二级选择
          if (_selectedMainType == HeliMainType.traditional) ...[
            Text(
              l10n.heliConfigStep2SizeDesktop,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            _buildSizeCard(
              glass,
              HeliSizeCategory.small,
              l10n.heliSizeSmall,
              l10n.heliSizeCardSmallTitle,
              l10n.heliSizeCardSmallSub,
            ),
            const SizedBox(height: 8),
            _buildSizeCard(
              glass,
              HeliSizeCategory.medium,
              l10n.heliSizeMedium,
              l10n.heliSizeCardMediumTitle,
              l10n.heliSizeCardMediumSub,
            ),
            const SizedBox(height: 8),
            _buildSizeCard(
              glass,
              HeliSizeCategory.large,
              l10n.heliSizeLarge,
              l10n.heliSizeCardLargeTitle,
              l10n.heliSizeCardLargeSub,
            ),
          ] else ...[
            Text(
              l10n.heliConfigStep2DualMode,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            _buildDualModeCard(glass, HeliDualMode.coaxial, 'C',
                l10n.heliDualModeCoaxial, l10n.heliDualModeCardCoaxDesc),
            const SizedBox(height: 8),
            _buildDualModeCard(glass, HeliDualMode.tandem, 'T',
                l10n.heliDualModeTandem, l10n.heliDualModeCardTandemDesc),
            const SizedBox(height: 8),
            _buildDualModeCard(
                glass,
                HeliDualMode.transverse,
                'X',
                l10n.heliDualModeTransverse,
                l10n.heliDualModeCardTransverseDesc),
            const SizedBox(height: 16),
            Text(
              l10n.heliConfigStep3DualSize,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                    child: _buildDualSizeCard(
                        glass, HeliDualSizeCategory.small, l10n.heliSizeSmall)),
                const SizedBox(width: 8),
                Expanded(
                    child: _buildDualSizeCard(glass,
                        HeliDualSizeCategory.medium, l10n.heliSizeMedium)),
                const SizedBox(width: 8),
                Expanded(
                    child: _buildDualSizeCard(
                        glass, HeliDualSizeCategory.large, l10n.heliSizeLarge)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMainTypeCard(
    ColorScheme glass,
    HeliMainType type,
    String title,
    String description,
    IconData icon,
    Color color,
  ) {
    final isSelected = _selectedMainType == type;

    return InkWell(
      onTap: () => setState(() => _selectedMainType = type),
      borderRadius: BorderRadius.circular(AgcRadius.md),
      child: Container(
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
                    title,
                    style: TextStyle(
                      color: isSelected ? color : glass.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: 11,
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

  Widget _buildSizeCard(
    ColorScheme glass,
    HeliSizeCategory size,
    String sizeLabel,
    String title,
    String specs,
  ) {
    final isSelected = _selectedSize == size;

    return InkWell(
      onTap: () => setState(() => _selectedSize = size),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(12),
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
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isSelected ? AgcStatus.success : glass.surface,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              child: Center(
                child: Text(
                  sizeLabel,
                  style: TextStyle(
                    color: isSelected ? Colors.white : AgcStatus.success,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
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
                    title,
                    style: TextStyle(
                      color: isSelected ? AgcStatus.success : glass.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    specs,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: AgcStatus.success, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildDualModeCard(
    ColorScheme glass,
    HeliDualMode mode,
    String badgeLetter,
    String title,
    String description,
  ) {
    final isSelected = _selectedDualMode == mode;

    return InkWell(
      onTap: () => setState(() => _selectedDualMode = mode),
      borderRadius: BorderRadius.circular(10),
      child: Container(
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
                  badgeLetter,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : AgcSpaceColors.orbitalPurple,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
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
                    title,
                    style: TextStyle(
                      color: isSelected
                          ? AgcSpaceColors.orbitalPurple
                          : glass.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    description,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: AgcType.micro,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle,
                  color: AgcSpaceColors.orbitalPurple, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildDualSizeCard(
      ColorScheme glass, HeliDualSizeCategory size, String label) {
    final isSelected = _selectedDualSize == size;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: isSelected
            ? AgcStatus.success.withValues(alpha: 0.1)
            : glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: isSelected
              ? AgcStatus.success
              : glass.outlineVariant.withValues(alpha: 0.3),
          width: isSelected ? 2 : 1,
        ),
      ),
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? AgcStatus.success : glass.onSurface,
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  /// 参数预览面板
  Widget _buildParameterPreviewPanel(
      ColorScheme glass, HeliParameterConfig? config, AppLocalizations l10n) {
    if (config == null) {
      return Center(
        child: Text(
          l10n.heliConfigSelectTypeHint,
          style: TextStyle(color: glass.onSurfaceVariant),
        ),
      );
    }

    // 构建分类参数映射
    final categorizedParams = _buildCategorizedParams(config, l10n);

    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 当前配置标题
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AgcStatus.info.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(color: AgcStatus.info.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: AgcStatus.info, size: 20),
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
                        l10n.heliConfigParamsToApply(config.allParams.length),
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
                    color: AgcStatus.info,
                    borderRadius: BorderRadius.circular(AgcRadius.md),
                  ),
                  child: Text(
                    l10n.heliConfigParamsCountItems(config.allParams.length),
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
                children: _buildParamCategories(glass, categorizedParams),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 内容面板（带Tab切换）
  Widget _buildContentPanel(
      ColorScheme glass, HeliParameterConfig? config, AppLocalizations l10n) {
    return Column(
      children: [
        // Tab切换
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
                    glass, l10n.roverConfigTabPreview, 0, Icons.tune),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildTabButton(glass, l10n.roverConfigTabWiring, 1,
                    Icons.electrical_services),
              ),
            ],
          ),
        ),
        // 内容区
        Expanded(
          child: _selectedTabIndex == 0
              ? _buildParameterPreviewPanel(glass, config, l10n)
              : _buildWiringPanel(glass, config, l10n),
        ),
      ],
    );
  }

  /// Tab按钮
  Widget _buildTabButton(
      ColorScheme glass, String label, int index, IconData icon) {
    final isSelected = _selectedTabIndex == index;
    return InkWell(
      onTap: () => setState(() => _selectedTabIndex = index),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcStatus.info.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcStatus.info
                : glass.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                color: isSelected ? AgcStatus.info : glass.onSurface, size: 18),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AgcStatus.info : glass.onSurface,
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 接线图面板
  Widget _buildWiringPanel(
      ColorScheme glass, HeliParameterConfig? config, AppLocalizations l10n) {
    if (config == null) {
      return Center(
        child: Text(
          l10n.heliConfigWiringHint,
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
            // 机型说明卡片
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AgcStatus.info.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border:
                    Border.all(color: AgcStatus.info.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: AgcStatus.info, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      config.key.displayName,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // 舵机接线表
            Text(
              l10n.heliConfigServoOutputWiring,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            ...config.servoChannels
                .map((servo) => _buildServoChannelCard(glass, servo, l10n)),
            const SizedBox(height: 16),
            // 接线提示
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AgcStatus.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border:
                    Border.all(color: AgcStatus.warning.withValues(alpha: 0.3)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb_outline,
                      color: AgcStatus.warning, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _getWiringHint(l10n, config.key.mainType),
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 舵机通道卡片
  Widget _buildServoChannelCard(
      ColorScheme glass, ServoChannelConfig servo, AppLocalizations l10n) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          // 通道编号
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: servo.function > 0 ? AgcStatus.info : glass.surface,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
            ),
            child: Center(
              child: Text(
                '${servo.servoNumber}',
                style: TextStyle(
                  color: servo.function > 0
                      ? Colors.white
                      : glass.onSurfaceVariant,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // 功能描述
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  servo.description,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  l10n.heliConfigPhysicalConnection(servo.physicalConnection),
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          // 功能编号
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: servo.function > 0
                  ? AgcStatus.info.withValues(alpha: 0.1)
                  : glass.surface,
              borderRadius: BorderRadius.circular(AgcRadius.xs),
            ),
            child: Text(
              servo.function > 0
                  ? 'FUNC ${servo.function}'
                  : l10n.heliConfigServoUnused,
              style: TextStyle(
                color: servo.function > 0
                    ? AgcStatus.info
                    : glass.onSurfaceVariant,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 获取接线提示
  String _getWiringHint(AppLocalizations l10n, HeliMainType mainType) {
    if (mainType == HeliMainType.traditional) {
      return l10n.heliConfigWiringTipTraditional;
    }
    return l10n.heliConfigWiringTipDual;
  }

  /// 根据配置构建分类参数映射
  Map<String, Map<String, double>> _buildCategorizedParams(
      HeliParameterConfig config, AppLocalizations l10n) {
    final result = <String, Map<String, double>>{};

    if (config.baseParams.isNotEmpty) {
      result[l10n.heliParamCategoryBase] = config.baseParams;
    }
    if (config.pidParams.isNotEmpty) {
      result[l10n.heliParamCategoryPid] = config.pidParams;
    }
    if (config.filterParams.isNotEmpty) {
      result[l10n.heliParamCategoryFilter] = config.filterParams;
    }
    if (config.accelParams.isNotEmpty) {
      result[l10n.heliParamCategoryAccel] = config.accelParams;
    }
    if (config.swashParams.isNotEmpty) {
      result[l10n.heliParamCategorySwash] = config.swashParams;
    }
    if (config.rscParams.isNotEmpty) {
      result[l10n.heliParamCategoryRsc] = config.rscParams;
    }
    if (config.throttleCurveParams.isNotEmpty) {
      result[l10n.heliParamCategoryThrottleCurve] = config.throttleCurveParams;
    }
    if (config.governorParams.isNotEmpty) {
      result[l10n.heliParamCategoryGovernor] = config.governorParams;
    }
    if (config.tailParams.isNotEmpty) {
      result[l10n.heliParamCategoryTail] = config.tailParams;
    }
    if (config.ddfpParams.isNotEmpty) {
      result[l10n.heliParamCategoryDdfp] = config.ddfpParams;
    }
    if (config.dualRotorParams.isNotEmpty) {
      result[l10n.heliParamCategoryDualRotor] = config.dualRotorParams;
    }
    if (config.hoverParams.isNotEmpty) {
      result[l10n.heliParamCategoryHover] = config.hoverParams;
    }
    if (config.otherParams.isNotEmpty) {
      result[l10n.heliParamCategoryOther] = config.otherParams;
    }
    if (config.vibrationParams.isNotEmpty) {
      result[l10n.heliParamCategoryVibration] = config.vibrationParams;
    }

    return result;
  }

  List<Widget> _buildParamCategories(
      ColorScheme glass, Map<String, Map<String, double>> categories) {
    final widgets = <Widget>[];

    categories.forEach((category, params) {
      if (params.isEmpty) return;

      widgets.add(_buildParamCategory(glass, category, params));
      widgets.add(const SizedBox(height: 12));
    });

    return widgets;
  }

  Widget _buildParamCategory(
    ColorScheme glass,
    String category,
    Map<String, double> params,
  ) {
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
                category,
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
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 400;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: params.entries.map((entry) {
                  final paramName = entry.key;
                  final paramValue = entry.value;
                  final unit = HeliParameterPreset.getParameterUnit(paramName);
                  final description =
                      HeliParameterPreset.getParameterDescription(paramName);

                  return Container(
                    width: isNarrow
                        ? double.infinity
                        : (constraints.maxWidth - 8) / 2,
                    padding: const EdgeInsets.all(8),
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

  /// Apply参数
  Future<void> _applyParameters() async {
    final config = _currentConfig;
    if (config == null) return;

    final l10n = AppLocalizations.of(context)!;
    final telemetry = Provider.of<TelemetryProvider>(context, listen: false);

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
            context, l10n.heliConfigSetParamFailed(entry.key));
        setState(() => _isApplying = false);
        return;
      }

      // 小延迟避免消息堆积
      await Future.delayed(const Duration(milliseconds: 50));
    }

    // 保存到EEPROM
    if (widget.saveParametersToEeprom != null) {
      await widget.saveParametersToEeprom!();
    } else {
      final t = telemetry.resolveMavlinkAutopilotCommandTarget();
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
