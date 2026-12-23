import 'dart:async';
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../models/heli_parameter_config.dart';
import '../providers/telemetry_provider.dart';
import '../utils/custom_alert.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 直升机Parameter configuration对话框（支持6种机型预设）
///
/// 6种机型：小型/中型/大型单旋翼 + 共轴/纵列式/横列式双旋翼
class HeliParameterConfigDialog extends StatefulWidget {
  final TelemetryProvider provider;
  final Future<bool> Function(String, double) setParameterSync;
  final Future<void> Function()? saveParametersToEeprom;

  const HeliParameterConfigDialog({
    super.key,
    required this.provider,
    required this.setParameterSync,
    this.saveParametersToEeprom,
  });

  @override
  State<HeliParameterConfigDialog> createState() =>
      _HeliParameterConfigDialogState();
}

class _HeliParameterConfigDialogState extends State<HeliParameterConfigDialog> {
  // 两级选择状态
  HeliMainType _selectedMainType = HeliMainType.traditional;
  HeliSizeCategory _selectedSize = HeliSizeCategory.medium;
  HeliDualMode? _selectedDualMode = HeliDualMode.coaxial;
  HeliDualSizeCategory _selectedDualSize = HeliDualSizeCategory.medium;

  bool _isApplying = false;
  int _applyProgress = 0;
  int _totalParams = 0;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  String _dualModeDescription(HeliDualMode mode) {
    switch (mode) {
      case HeliDualMode.coaxial:
        return _t(
            zh: AppText.ui('上下旋翼共轴，差速控制偏航'),
            en: 'Coaxial rotors with differential yaw control');
      case HeliDualMode.tandem:
        return _t(
            zh: AppText.ui('前后双旋翼布局，类似 CH-47'),
            en: 'Front-rear dual rotor layout like CH-47');
      case HeliDualMode.transverse:
        return _t(
            zh: AppText.ui('左右双旋翼布局，类似 V-22'),
            en: 'Left-right dual rotor layout like V-22');
    }
  }

  String _configDisplayName() {
    if (_selectedMainType == HeliMainType.traditional) {
      return _t(
          zh: '${_selectedSize.labelZh}${AppText.ui('单旋翼')}',
          en: '${_selectedSize.labelEn} Single Rotor');
    }
    final mode = _selectedDualMode ?? HeliDualMode.coaxial;
    return _t(
        zh: '${_selectedDualSize.labelZh}${mode.labelZh}',
        en: '${_selectedDualSize.labelEn} ${mode.labelEn}');
  }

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
    final glass = FrostedGlassTheme.of(context);
    final config = _currentConfig;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 900,
        height: 650,
        decoration: BoxDecoration(
          color: glass.controlBackground,
          borderRadius: BorderRadius.circular(AgcRadius.md),
          border: Border.all(color: glass.panelBorder.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            _buildHeader(glass),
            Expanded(
              child: Row(
                children: [
                  // 左侧选择面板
                  SizedBox(
                    width: 320,
                    child: _buildSelectionPanel(glass),
                  ),
                  VerticalDivider(color: glass.panelBorder, width: 1),
                  // 右侧参数预览
                  Expanded(
                    child: _buildParameterPreviewPanel(glass, config),
                  ),
                ],
              ),
            ),
            _buildFooter(glass, config),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(FrostedGlassTheme glass) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: glass.panelBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        border: Border(
            bottom:
                BorderSide(color: glass.panelBorder.withValues(alpha: 0.2))),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.flight_takeoff, color: Colors.blue, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _t(zh: '直升机机型预设', en: 'Helicopter presets'),
                  style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
                ),
                Text(
                  _t(
                      zh: AppText.ui('选择机型类型和尺寸，一键应用优化参数'),
                      en: 'Select type and size, then apply optimized parameters'),
                  style: TextStyle(color: glass.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.close, color: glass.textSecondary, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionPanel(FrostedGlassTheme glass) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 第一级：主类型选择（单旋翼/双旋翼）
            Text(
              _t(zh: '1. 选择主类型', en: '1. Select main type'),
              style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ...HeliMainType.values
                .map((type) => _buildMainTypeCard(glass, type)),
            const SizedBox(height: 20),
            // 第二级：根据主类型显示不同选项
            if (_selectedMainType == HeliMainType.traditional) ...[
              Text(
                _t(zh: '2. 选择尺寸', en: '2. Select size'),
                style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...HeliSizeCategory.values
                  .map((size) => _buildSizeCard(glass, size)),
            ] else ...[
              Text(
                _t(zh: '2. 选择双旋翼类型', en: '2. Select dual-rotor mode'),
                style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...HeliDualMode.values
                  .map((mode) => _buildDualModeCard(glass, mode)),
              const SizedBox(height: 16),
              Text(
                _t(zh: '3. 选择尺寸', en: '3. Select size'),
                style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...HeliDualSizeCategory.values
                  .map((size) => _buildDualSizeCard(glass, size)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMainTypeCard(FrostedGlassTheme glass, HeliMainType type) {
    final isSelected = _selectedMainType == type;
    return GestureDetector(
      onTap: () => setState(() => _selectedMainType = type),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.blue.withValues(alpha: 0.15)
              : glass.panelBackground,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected ? Colors.blue : glass.panelBorder,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              type == HeliMainType.traditional ? Icons.flight : Icons.flip,
              color: isSelected ? Colors.blue : glass.iconColor,
              size: 22,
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
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    _t(
                        zh: type.hasTailRotor ? '带尾桨布局' : AppText.ui('无尾桨布局'),
                        en: type.hasTailRotor
                            ? 'Tail-rotor layout'
                            : 'No-tail layout'),
                    style: TextStyle(color: glass.textSecondary, fontSize: AgcType.micro),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle, color: Colors.blue, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildSizeCard(FrostedGlassTheme glass, HeliSizeCategory size) {
    final isSelected = _selectedSize == size;
    return GestureDetector(
      onTap: () => setState(() => _selectedSize = size),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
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
                    '${_t(zh: size.labelZh, en: size.labelEn)} (${size.sizeRange})',
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                  Text(
                    '${size.weightRange} | ${size.rpmRange}',
                    style: TextStyle(color: glass.textSecondary, fontSize: AgcType.micro),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle, color: Colors.green, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildDualModeCard(FrostedGlassTheme glass, HeliDualMode mode) {
    final isSelected = _selectedDualMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _selectedDualMode = mode),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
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
            Icon(
              mode == HeliDualMode.coaxial
                  ? Icons.flip
                  : mode == HeliDualMode.tandem
                      ? Icons.arrow_upward
                      : Icons.swap_horiz,
              color: isSelected ? Colors.purple : glass.iconColor,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t(zh: mode.labelZh, en: mode.labelEn),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                  Text(
                    _dualModeDescription(mode),
                    style: TextStyle(color: glass.textSecondary, fontSize: 9),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle, color: Colors.purple, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildDualSizeCard(
      FrostedGlassTheme glass, HeliDualSizeCategory size) {
    final isSelected = _selectedDualSize == size;
    return GestureDetector(
      onTap: () => setState(() => _selectedDualSize = size),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.orange.withValues(alpha: 0.15)
              : glass.panelBackground,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected ? Colors.orange : glass.panelBorder,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.orange.withValues(alpha: 0.2)
                    : glass.controlBackground,
                borderRadius: BorderRadius.circular(AgcRadius.lg),
              ),
              child: Center(
                child: Text(
                  _t(
                      zh: size.labelZh.substring(0, 1),
                      en: size.labelEn.substring(0, 1)),
                  style: TextStyle(
                    color: isSelected ? Colors.orange : glass.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${_t(zh: size.labelZh, en: size.labelEn)}\n${size.sizeRange}',
                style: TextStyle(
                  color: glass.textPrimary,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 11,
                ),
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle, color: Colors.orange, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildParameterPreviewPanel(
      FrostedGlassTheme glass, HeliParameterConfig? config) {
    if (config == null) {
      return Center(
        child: Text(
            _t(zh: '请选择机型配置', en: 'Please select vehicle configuration'),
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
              color: Colors.blue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue, size: 18),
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
                    color: Colors.blue,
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
                  _buildParamCategory(glass, AppText.ui('基础设置'), config.baseParams),
                  _buildParamCategory(glass, AppText.ui('PID控制'), config.pidParams),
                  _buildParamCategory(glass, AppText.ui('滤波器'), config.filterParams),
                  _buildParamCategory(glass, AppText.ui('加速度限制'), config.accelParams),
                  _buildParamCategory(glass, AppText.ui('总距与斜盘'), config.swashParams),
                  _buildParamCategory(glass, AppText.ui('转速控制(RSC)'), config.rscParams),
                  _buildParamCategory(
                      glass, AppText.ui('油门曲线'), config.throttleCurveParams),
                  _buildParamCategory(glass, _t(zh: '调速器', en: 'Governor'),
                      config.governorParams),
                  if (config.tailParams.isNotEmpty)
                    _buildParamCategory(glass, AppText.ui('尾桨设置'), config.tailParams),
                  if (config.ddfpParams.isNotEmpty)
                    _buildParamCategory(glass, AppText.ui('DDFP尾桨'), config.ddfpParams),
                  if (config.dualRotorParams.isNotEmpty)
                    _buildParamCategory(glass, AppText.ui('双旋翼协调'), config.dualRotorParams),
                  _buildParamCategory(glass, AppText.ui('悬停学习'), config.hoverParams),
                  _buildParamCategory(glass, AppText.ui('其他'), config.otherParams),
                  _buildParamCategory(glass, AppText.ui('振动抑制'), config.vibrationParams),
                ],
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
                      color: Colors.blue,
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
                    color: Colors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${params.length}',
                    style: TextStyle(
                        color: Colors.blue,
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
                        HeliParameterPreset.getParameterDescription(entry.key);
                    final unit =
                        HeliParameterPreset.getParameterUnit(entry.key);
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
                                      fontWeight: FontWeight.w500),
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

  Widget _buildFooter(FrostedGlassTheme glass, HeliParameterConfig? config) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: glass.panelBackground,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
        border: Border(
            top: BorderSide(color: glass.panelBorder.withValues(alpha: 0.2))),
      ),
      child: Row(
        children: [
          if (_isApplying) ...[
            SizedBox(
              width: 18,
              height: 18,
              child:
                  CircularProgressIndicator(strokeWidth: 2, color: Colors.blue),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _t(
                    zh: '${AppText.ui('正在应用参数 (')}${_applyProgress}${'/'}${_totalParams}${')...'}',
                    en: 'Applying parameters ($_applyProgress/$_totalParams)...'),
                style: TextStyle(color: glass.textSecondary, fontSize: 13),
              ),
            ),
          ] else ...[
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                foregroundColor: glass.textSecondary,
                side: BorderSide(color: glass.panelBorder),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              child: Text(_t(zh: '取消', en: 'Cancel')),
            ),
          ],
          const Spacer(),
          ElevatedButton.icon(
            onPressed: (_isApplying || config == null)
                ? null
                : () => _applyParameters(config),
            icon: _isApplying
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check, size: 18),
            label: Text(_isApplying
                ? _t(zh: '应用中...', en: 'Applying...')
                : _t(zh: '应用参数', en: 'Apply Parameters')),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              disabledBackgroundColor: glass.panelBorder.withValues(alpha: 0.5),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _applyParameters(HeliParameterConfig config) async {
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
      if (failCount == 0) {
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted) Navigator.of(context).pop(true);
        });
      }
    }
  }
}

/// 显示直升机Parameter configuration对话框
Future<bool?> showHeliParameterConfigDialog({
  required BuildContext context,
  required TelemetryProvider provider,
  required Future<bool> Function(String, double) setParameterSync,
  Future<void> Function()? saveParametersToEeprom,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => HeliParameterConfigDialog(
      provider: provider,
      setParameterSync: setParameterSync,
      saveParametersToEeprom: saveParametersToEeprom,
    ),
  );
}
