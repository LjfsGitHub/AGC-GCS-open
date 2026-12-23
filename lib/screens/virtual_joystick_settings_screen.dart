import 'package:flutter/material.dart';
import 'dart:io' show Platform;
import '../elrs/joystick_hand_mode.dart';
import '../services/rc_overlay_settings_notifier.dart';
import '../services/storage_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart' show ProtocolType;
import '../widgets/agc/agc.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 虚拟摇杆设置选项
class _SegmentedOption<T> {
  final T value;
  final String label;

  const _SegmentedOption({
    required this.value,
    required this.label,
  });
}

/// 虚拟摇杆设置界面
class VirtualJoystickSettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  /// 浮层形态（300px，给地面站侧边面板用）。
  /// 作为整页路由打开时必须传 false。
  final bool embedded;

  const VirtualJoystickSettingsScreen({
    super.key,
    this.onBack,
    this.embedded = true,
  });

  @override
  State<VirtualJoystickSettingsScreen> createState() =>
      _VirtualJoystickSettingsScreenState();
}

class _VirtualJoystickSettingsScreenState
    extends State<VirtualJoystickSettingsScreen> {
  bool _virtualJoystickEnabled = false;
  bool _virtualJoystickDirectControl = false;
  VirtualJoystickHandMode _virtualJoystickHandMode =
      VirtualJoystickHandMode.american;
  bool _virtualJoystickThrottleCenter = true;
  bool _keyboardControlEnabled = false; // 键盘控制开关（仅电脑端）
  bool _keyboardHideUi = false; // 键盘控制时隐藏摇杆 UI
  bool _joystickPro = true; // UI 模式：与 ELRS 设置页交互保持一致
  final StorageService _storageService = StorageService();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      if (!_storageService.isInitialized) {
        await _storageService.init();
      }

      // 加载虚拟摇杆设置
      _virtualJoystickEnabled = _storageService.getVirtualJoystickEnabled();
      _virtualJoystickDirectControl =
          _storageService.getBool('virtual_joystick_direct_control', false);
      final handModeIndex =
          _storageService.getInt('virtual_joystick_hand_mode', 0);
      if (handModeIndex >= 0 &&
          handModeIndex < VirtualJoystickHandMode.values.length) {
        _virtualJoystickHandMode =
            VirtualJoystickHandMode.values[handModeIndex];
      }
      _virtualJoystickThrottleCenter =
          _storageService.getBool('virtual_joystick_throttle_center', true);
      _keyboardControlEnabled = _storageService.getBool(
          StorageService.keyVirtualJoystickKeyboardEnabled, false);
      _keyboardHideUi = _storageService.getVirtualJoystickKeyboardHideUi();
      _joystickPro =
          (_storageService.getString('virtual_joystick_ui_mode') ?? 'pro') !=
              'simple';

      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      // 使用默认值
    }
  }

  Future<void> _saveVirtualJoystickEnabled(bool value) async {
    await _storageService.setVirtualJoystickEnabled(value);
  }

  Future<void> _saveVirtualJoystickDirectControl(bool value) async {
    await _storageService.setBool('virtual_joystick_direct_control', value);
    RcOverlaySettingsNotifier.instance.notifyChanged();
  }

  Future<void> _saveVirtualJoystickHandMode(
      VirtualJoystickHandMode value) async {
    await _storageService.setInt('virtual_joystick_hand_mode', value.index);
    RcOverlaySettingsNotifier.instance.notifyChanged();
  }

  Future<void> _saveVirtualJoystickThrottleCenter(bool value) async {
    await _storageService.setBool('virtual_joystick_throttle_center', value);
    RcOverlaySettingsNotifier.instance.notifyChanged();
  }

  Future<void> _saveKeyboardControlEnabled(bool value) async {
    await _storageService.setBool(
        StorageService.keyVirtualJoystickKeyboardEnabled, value);
    RcOverlaySettingsNotifier.instance.notifyChanged();
  }

  Future<void> _saveKeyboardHideUi(bool value) async {
    await _storageService.setVirtualJoystickKeyboardHideUi(value);
  }

  Future<void> _saveJoystickUiMode(bool pro) async {
    await _storageService.setString(
        'virtual_joystick_ui_mode', pro ? 'pro' : 'simple');
    RcOverlaySettingsNotifier.instance.notifyChanged();
  }

  @override
  Widget build(BuildContext context) {
    final panel = _panel(context);
    if (widget.embedded) return panel;
    return AgcPageScaffold(
      title: AppLocalizations.of(context)!.virtualJoystick,
      onBack: widget.onBack,
      // 宽屏上限：这两个页面内容少，铺满 1600 会变成大片空白
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: panel,
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return SizedBox(
      // 整页模式下必须铺满：写死 300 会变成"整页标题 + 一条窄浮层"
      width: widget.embedded ? 300 : double.infinity,
      child: AgcFlatPanel(
        radius: AgcRadius.md,
        child: Column(
          children: [
            // 标题栏
            // 整页模式下已经有 AgcPageScaffold 的标题栏，这里不再重复
            if (widget.embedded) _buildHeader(context, glass),
            // 内容区域
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Consumer<TelemetryProvider>(
                      builder: (context, telemetryProvider, _) {
                        final proto = telemetryProvider.currentProtocol;
                        final isMavlink = proto == ProtocolType.mavlink ||
                            proto == ProtocolType.mavlink2;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    AppLocalizations.of(context)!
                                        .virtualJoystick,
                                    style: TextStyle(
                                      color: glass.onSurface,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                Switch(
                                  value: _virtualJoystickEnabled,
                                  onChanged: (value) {
                                    setState(
                                        () => _virtualJoystickEnabled = value);
                                    _saveVirtualJoystickEnabled(value);
                                  },
                                ),
                              ],
                            ),
                            if (!isMavlink)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  AppLocalizations.of(context)!
                                      .virtualJoystickRequiresMavlink,
                                  style: TextStyle(
                                    color: glass.onSurfaceVariant,
                                    fontSize: AgcType.bodySmall,
                                  ),
                                ),
                              ),
                            if (_virtualJoystickEnabled) ...[
                              const SizedBox(height: 20),
                              Text(
                                _t(zh: '摇杆类型', en: 'Joystick Type'),
                                style: TextStyle(
                                  color: glass.onSurfaceVariant,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _buildSegmentedControl<bool>(
                                glass: glass,
                                options: [
                                  _SegmentedOption<bool>(
                                    value: true,
                                    label: _t(zh: '专业版', en: 'Pro'),
                                  ),
                                  _SegmentedOption<bool>(
                                    value: false,
                                    label: _t(zh: '车船模式', en: 'Rover/Boat'),
                                  ),
                                ],
                                selectedValue: _joystickPro,
                                onChanged: (v) {
                                  setState(() => _joystickPro = v);
                                  _saveJoystickUiMode(v);
                                },
                              ),
                              const SizedBox(height: 24),
                              Text(
                                AppLocalizations.of(context)!
                                    .virtualJoystickHandMode,
                                style: TextStyle(
                                  color: glass.onSurfaceVariant,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _buildSegmentedControl<VirtualJoystickHandMode>(
                                glass: glass,
                                options: [
                                  _SegmentedOption<VirtualJoystickHandMode>(
                                    value: VirtualJoystickHandMode.american,
                                    label: AppLocalizations.of(context)!
                                        .americanHand,
                                  ),
                                  _SegmentedOption<VirtualJoystickHandMode>(
                                    value: VirtualJoystickHandMode.japanese,
                                    label: AppLocalizations.of(context)!
                                        .japaneseHand,
                                  ),
                                ],
                                selectedValue: _virtualJoystickHandMode,
                                onChanged: (mode) {
                                  setState(
                                      () => _virtualJoystickHandMode = mode);
                                  _saveVirtualJoystickHandMode(mode);
                                },
                              ),
                              const SizedBox(height: 24),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      AppLocalizations.of(context)!
                                          .virtualJoystickDirectControl,
                                      style: TextStyle(
                                        color: glass.onSurface,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  Switch(
                                    value: _virtualJoystickDirectControl,
                                    onChanged: (value) {
                                      setState(() =>
                                          _virtualJoystickDirectControl = value);
                                      _saveVirtualJoystickDirectControl(value);
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                AppLocalizations.of(context)!
                                    .virtualJoystickDirectControlHint,
                                style: TextStyle(
                                  color: glass.onSurfaceVariant
                                      .withValues(alpha: 0.85),
                                  fontSize: AgcType.bodySmall,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 24),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      AppLocalizations.of(context)!
                                          .virtualJoystickThrottleCenter,
                                      style: TextStyle(
                                        color: glass.onSurface,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  Switch(
                                    value: _virtualJoystickThrottleCenter,
                                    onChanged: (value) {
                                      setState(() =>
                                          _virtualJoystickThrottleCenter =
                                              value);
                                      _saveVirtualJoystickThrottleCenter(value);
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                AppLocalizations.of(context)!
                                    .virtualJoystickThrottleCenterHint,
                                style: TextStyle(
                                  color: glass.onSurfaceVariant
                                      .withValues(alpha: 0.85),
                                  fontSize: AgcType.bodySmall,
                                  height: 1.35,
                                ),
                              ),
                            ],
                            // 键盘控制（仅电脑端显示）
                            if (_isDesktopPlatform()) ...[
                              const SizedBox(height: 24),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color:
                                      glass.surfaceContainerHighest.withOpacity(0.5),
                                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                                  border: Border.all(
                                    color: glass.outlineVariant
                                        .withValues(alpha: 0.2),
                                    width: 1,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _t(zh: '高级设置', en: 'Advanced'),
                                      style: TextStyle(
                                        color: glass.onSurfaceVariant,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    // 键盘控制开关
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            AppLocalizations.of(context)!
                                                .enableKeyboardControl,
                                            style: TextStyle(
                                              color: glass.onSurface,
                                              fontSize: 16,
                                            ),
                                          ),
                                        ),
                                        Switch(
                                          value: _keyboardControlEnabled,
                                          onChanged: (value) {
                                            setState(() {
                                              _keyboardControlEnabled = value;
                                              if (!value) {
                                                _keyboardHideUi = false;
                                              }
                                            });
                                            _saveKeyboardControlEnabled(value);
                                            if (!value) {
                                              _saveKeyboardHideUi(false);
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                    if (_keyboardControlEnabled) ...[
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              _t(
                                                zh: AppText.ui('隐藏虚拟摇杆界面'),
                                                en: 'Hide Joystick UI',
                                              ),
                                              style: TextStyle(
                                                color: glass.onSurface,
                                                fontSize: 16,
                                              ),
                                            ),
                                          ),
                                          Switch(
                                            value: _keyboardHideUi,
                                            onChanged: (value) {
                                              setState(
                                                  () => _keyboardHideUi = value);
                                              _saveKeyboardHideUi(value);
                                            },
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _t(
                                          zh: AppText.ui('开启后仅保留键盘控制，主界面不再显示摇杆与通道条，地图区域更完整。'),
                                          en: 'When enabled, only keyboard input is used and the on-screen sticks are hidden for a clearer map view.',
                                        ),
                                        style: TextStyle(
                                          color: glass.onSurfaceVariant
                                              .withValues(alpha: 0.85),
                                          fontSize: AgcType.bodySmall,
                                          height: 1.35,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Divider(
                                        color: glass.outlineVariant
                                            .withValues(alpha: 0.3),
                                        height: 1,
                                      ),
                                      const SizedBox(height: 16),
                                      // 键位说明标题
                                      Text(
                                        AppLocalizations.of(context)!
                                            .keyMappingDescription,
                                        style: TextStyle(
                                          color: glass.onSurface,
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      // 键位列表
                                      _buildKeyMappingItem(
                                        context,
                                        glass,
                                        AppLocalizations.of(context)!.keyUp,
                                        AppLocalizations.of(context)!.keyW,
                                      ),
                                      _buildKeyMappingItem(
                                        context,
                                        glass,
                                        AppLocalizations.of(context)!.keyDown,
                                        AppLocalizations.of(context)!.keyS,
                                      ),
                                      _buildKeyMappingItem(
                                        context,
                                        glass,
                                        AppLocalizations.of(context)!.keyLeft,
                                        AppLocalizations.of(context)!.keyA,
                                      ),
                                      _buildKeyMappingItem(
                                        context,
                                        glass,
                                        AppLocalizations.of(context)!.keyRight,
                                        AppLocalizations.of(context)!.keyD,
                                      ),
                                      _buildKeyMappingItem(
                                        context,
                                        glass,
                                        AppLocalizations.of(context)!
                                            .keyForward,
                                        AppLocalizations.of(context)!
                                            .keyUpArrow,
                                      ),
                                      _buildKeyMappingItem(
                                        context,
                                        glass,
                                        AppLocalizations.of(context)!
                                            .keyBackward,
                                        AppLocalizations.of(context)!
                                            .keyDownArrow,
                                      ),
                                      _buildKeyMappingItem(
                                        context,
                                        glass,
                                        AppLocalizations.of(context)!
                                            .keyMoveLeft,
                                        AppLocalizations.of(context)!
                                            .keyLeftArrow,
                                      ),
                                      _buildKeyMappingItem(
                                        context,
                                        glass,
                                        AppLocalizations.of(context)!
                                            .keyMoveRight,
                                        AppLocalizations.of(context)!
                                            .keyRightArrow,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 判断是否为桌面平台（Windows、macOS、Linux）
  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  bool _isDesktopPlatform() {
    try {
      return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    } catch (e) {
      // 如果无法判断平台，默认显示（网页环境）
      return true;
    }
  }

  /// 构建键位说明项
  Widget _buildKeyMappingItem(
    BuildContext context,
    ColorScheme glass,
    String action,
    String key,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: glass.outlineVariant.withValues(alpha: 0.1),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              action,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: 14,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: glass.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AgcRadius.xs),
              border: Border.all(
                color: glass.outlineVariant.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Text(
              key,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ColorScheme glass) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: glass.outlineVariant.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: glass.onSurface),
            onPressed: () {
              if (widget.onBack != null) {
                widget.onBack!();
              } else {
                Navigator.pop(context);
              }
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.virtualJoystick,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedControl<T>({
    required ColorScheme glass,
    required List<_SegmentedOption<T>> options,
    required T selectedValue,
    required Function(T) onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      child: Row(
        children: options.map((option) {
          final isSelected = option.value == selectedValue;
          return Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => onChanged(option.value),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFFFF9800)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AgcRadius.sm),
                  ),
                  child: Text(
                    option.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isSelected ? Colors.white : glass.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
