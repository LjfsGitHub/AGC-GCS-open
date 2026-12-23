import 'package:flutter/material.dart';
import '../models/map_marker_type.dart';
import '../services/storage_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/map_marker_type_icon.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../utils/orientation_policy.dart';
import '../utils/app_text.dart';

/// 轨迹线宽度
enum TrackLineWidth {
  thick, // 粗
  medium, // 中
  thin, // 细
}

enum InterfaceOrientationMode {
  autoRotate, // 自动旋转
  portraitOnly, // 仅竖屏
  landscapeOnly, // 仅横屏
}

/// 界面设置界面
class InterfaceSettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final bool embedded;
  final VoidCallback? onMainLayoutChanged;
  final Function(Color)? onTrackLineColorChanged;
  final Function(TrackLineWidth)? onTrackLineWidthChanged;
  final Function(MapMarkerType)? onAircraftIconChanged;

  const InterfaceSettingsScreen({
    super.key,
    this.onBack,
    this.embedded = true,
    this.onMainLayoutChanged,
    this.onTrackLineColorChanged,
    this.onTrackLineWidthChanged,
    this.onAircraftIconChanged,
  });

  @override
  State<InterfaceSettingsScreen> createState() =>
      _InterfaceSettingsScreenState();
}

class _InterfaceSettingsScreenState extends State<InterfaceSettingsScreen> {
  Color _trackLineColor = Colors.blue; // 默认蓝色
  TrackLineWidth _trackLineWidth = TrackLineWidth.medium; // 默认中等
  MapMarkerType _mapMarkerType = MapMarkerType.fixedWing; // 默认固定翼
  double _mainLayoutScale = 1.0; // 底部区域整体大小 0.6~2.5（姿态球+底部栏绑定）
  int _attitudeIndicatorStyle = 2; // 0=经典默认 1=MP 2=HUD附图
  InterfaceOrientationMode _orientationMode =
      InterfaceOrientationMode.autoRotate;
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

      // 加载轨迹线颜色
      final savedColorValue =
          _storageService.getInt('track_line_color', 0xFF00FF00);
      _trackLineColor = Color(savedColorValue);

      // 加载轨迹线宽度
      final savedWidthIndex = _storageService.getInt('track_line_width', 0);
      if (savedWidthIndex >= 0 &&
          savedWidthIndex < TrackLineWidth.values.length) {
        _trackLineWidth = TrackLineWidth.values[savedWidthIndex];
      }

      // 加载地图标记类型
      if (_storageService.containsKey(MapMarkerTypeStorage.globalKey)) {
        _mapMarkerType = MapMarkerType.fromIndex(
          _storageService.getInt(MapMarkerTypeStorage.globalKey, 0),
        );
      } else {
        final legacy = _storageService.getInt('aircraft_icon_type', 0);
        _mapMarkerType = MapMarkerType.fromLegacyAircraftIconIndex(legacy);
      }

      // 主界面布局
      final layoutSettings = _storageService.loadMainLayoutSettings();
      _mainLayoutScale = (layoutSettings['scale'] ?? 1.0) as double;
      _attitudeIndicatorStyle =
          ((layoutSettings['attitudeStyle'] ?? 2) as int).clamp(0, 2);
      final orientationMode = _storageService.getInterfaceOrientationMode();
      if (orientationMode >= 0 &&
          orientationMode < InterfaceOrientationMode.values.length) {
        _orientationMode = InterfaceOrientationMode.values[orientationMode];
      }

      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      // 使用默认值
    }
  }

  Future<void> _saveTrackLineColor(Color color) async {
    final argb = ((color.a * 255.0).round().clamp(0, 255) << 24) |
        ((color.r * 255.0).round().clamp(0, 255) << 16) |
        ((color.g * 255.0).round().clamp(0, 255) << 8) |
        (color.b * 255.0).round().clamp(0, 255);
    await _storageService.setInt('track_line_color', argb);
  }

  Future<void> _saveTrackLineWidth(TrackLineWidth width) async {
    await _storageService.setInt('track_line_width', width.index);
  }

  Future<void> _saveMapMarkerType(MapMarkerType type) async {
    await _storageService.setInt(MapMarkerTypeStorage.globalKey, type.index);
    await _storageService.setInt('aircraft_icon_type', type.index);
  }

  void _onTrackLineColorChanged(Color color) {
    setState(() {
      _trackLineColor = color;
    });
    _saveTrackLineColor(color);
    widget.onTrackLineColorChanged?.call(color);
  }

  void _onTrackLineWidthChanged(TrackLineWidth width) {
    setState(() {
      _trackLineWidth = width;
    });
    _saveTrackLineWidth(width);
    widget.onTrackLineWidthChanged?.call(width);
  }

  void _onMapMarkerTypeChanged(MapMarkerType type) {
    setState(() {
      _mapMarkerType = type;
    });
    _saveMapMarkerType(type);
    widget.onAircraftIconChanged?.call(type);
  }

  Future<void> _saveMainLayoutSettings(
      {double? scale, int? attitudeStyle}) async {
    final ok = await _storageService.saveMainLayoutSettings(
      scale: scale ?? _mainLayoutScale,
      attitudeStyle: attitudeStyle ?? _attitudeIndicatorStyle,
    );
    if (ok) widget.onMainLayoutChanged?.call();
  }

  Future<void> _onOrientationModeChanged(InterfaceOrientationMode mode) async {
    setState(() {
      _orientationMode = mode;
    });
    await _storageService.setInterfaceOrientationMode(mode.index);
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final logicalShortestSide =
        view.physicalSize.shortestSide / view.devicePixelRatio;
    await OrientationPolicy.applyStartupPolicy(
      logicalShortestSide: logicalShortestSide,
      orientationMode: mode.index,
    );
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final msg = switch (mode) {
      InterfaceOrientationMode.autoRotate =>
        l10n.orientationSwitchedToAutoRotate,
      InterfaceOrientationMode.portraitOnly =>
        l10n.orientationSwitchedToPortraitOnly,
      InterfaceOrientationMode.landscapeOnly =>
        l10n.orientationSwitchedToLandscapeOnly,
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    final content = SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 主题/毛玻璃风格（仅在“界面设置”里切换）
          AgcSettingsSection(
            title: AppLocalizations.of(context)!.switchAppTheme,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AgcSpacing.md,
                  vertical: AgcSpacing.sm,
                ),
                child: Consumer<ThemeProvider>(
                  builder: (context, themeProvider, child) {
                    return _buildSegmentedControl<ThemeMode>(
                      glass: glass,
                      options: [
                        _SegmentedOption<ThemeMode>(
                          value: ThemeMode.system,
                          label: AppLocalizations.of(context)!.followSystem,
                        ),
                        _SegmentedOption<ThemeMode>(
                          value: ThemeMode.light,
                          label: AppLocalizations.of(context)!.lightTheme,
                        ),
                        _SegmentedOption<ThemeMode>(
                          value: ThemeMode.dark,
                          label: AppLocalizations.of(context)!.darkTheme,
                        ),
                      ],
                      selectedValue: themeProvider.themeMode,
                      onChanged: (mode) => themeProvider.setThemeMode(mode),
                    );
                  },
                ),
              ),
            ],
          ),

          Consumer<ThemeProvider>(
            builder: (context, themeProvider, _) {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  AppLocalizations.of(context)!.lowPerformanceMode,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 16,
                  ),
                ),
                subtitle: Text(
                  AppLocalizations.of(context)!.lowPerformanceModeDescription,
                  style: TextStyle(
                    color: glass.onSurfaceVariant.withValues(alpha: 0.9),
                    fontSize: AgcType.bodySmall,
                    height: 1.35,
                  ),
                ),
                value: themeProvider.lowPerformanceMode,
                onChanged: (v) => themeProvider.setLowPerformanceMode(v),
              );
            },
          ),
          const SizedBox(height: 16),

          AgcSettingsSection(
            title: AppLocalizations.of(context)!.interfaceScreenOrientation,
            subtitle:
                AppLocalizations.of(context)!.interfaceScreenOrientationHint,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AgcSpacing.md,
                  vertical: AgcSpacing.sm,
                ),
                child: _buildSegmentedControl<InterfaceOrientationMode>(
                  glass: glass,
                  options: [
                    _SegmentedOption<InterfaceOrientationMode>(
                      value: InterfaceOrientationMode.autoRotate,
                      label:
                          AppLocalizations.of(context)!.orientationAutoRotate,
                    ),
                    _SegmentedOption<InterfaceOrientationMode>(
                      value: InterfaceOrientationMode.portraitOnly,
                      label:
                          AppLocalizations.of(context)!.orientationPortraitOnly,
                    ),
                    _SegmentedOption<InterfaceOrientationMode>(
                      value: InterfaceOrientationMode.landscapeOnly,
                      label: AppLocalizations.of(context)!
                          .orientationLandscapeOnly,
                    ),
                  ],
                  selectedValue: _orientationMode,
                  onChanged: (mode) {
                    _onOrientationModeChanged(mode);
                  },
                ),
              ),
            ],
          ),

          // 毛玻璃强度（主要影响黑色主题下的半透明面板/卡片）
          Text(
            AppLocalizations.of(context)!.glassStrength,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppLocalizations.of(context)!.glassStrengthDescription,
            style: TextStyle(
              color: glass.onSurfaceVariant.withValues(alpha: 0.85),
              fontSize: AgcType.bodySmall,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),
          Consumer<ThemeProvider>(
            builder: (context, themeProvider, child) {
              final strength = themeProvider.glassStrength;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: strength,
                          min: ThemeProvider.minGlassStrength,
                          max: ThemeProvider.maxGlassStrength,
                          divisions: ((ThemeProvider.maxGlassStrength -
                                      ThemeProvider.minGlassStrength) /
                                  0.05)
                              .round(),
                          label: '${(strength * 100).round()}%',
                          onChanged: themeProvider.previewGlassStrength,
                          onChangeEnd: themeProvider.setGlassStrength,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 52,
                        child: Text(
                          '${(strength * 100).round()}%',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: glass.onSurface,
                            fontSize: AgcType.bodySmall,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        themeProvider.setGlassStrength(
                          ThemeProvider.defaultGlassStrength,
                        );
                      },
                      child: Text(
                        AppLocalizations.of(context)!.restoreDefault,
                        style: TextStyle(color: glass.onSurfaceVariant),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),

          // 轨迹线颜色
          Text(
            AppLocalizations.of(context)!.trackLineColor,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          _buildColorPickerCard(glass),
          const SizedBox(height: 16),

          // 轨迹线宽度
          Text(
            AppLocalizations.of(context)!.trackLineWidth,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          _buildSegmentedControl<TrackLineWidth>(
            glass: glass,
            options: [
              _SegmentedOption<TrackLineWidth>(
                value: TrackLineWidth.thick,
                label: AppLocalizations.of(context)!.thick,
              ),
              _SegmentedOption<TrackLineWidth>(
                value: TrackLineWidth.medium,
                label: AppLocalizations.of(context)!.medium,
              ),
              _SegmentedOption<TrackLineWidth>(
                value: TrackLineWidth.thin,
                label: AppLocalizations.of(context)!.thin,
              ),
            ],
            selectedValue: _trackLineWidth,
            onChanged: _onTrackLineWidthChanged,
          ),
          const SizedBox(height: 16),

          // 飞机图标
          Text(
            AppLocalizations.of(context)!.aircraftIcon,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          _buildAircraftIconSelector(glass),
          const SizedBox(height: 24),

          // 主界面布局（姿态球+底部栏绑定为一个整体）
          Text(
            AppLocalizations.of(context)!.interfaceMainPanelLayout,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppLocalizations.of(context)!.interfaceMainPanelLayoutHint,
            style: TextStyle(
              color: glass.onSurfaceVariant.withValues(alpha: 0.85),
              fontSize: AgcType.bodySmall,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context)!.interfaceBottomAreaSize,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: _mainLayoutScale,
                  min: 0.6,
                  max: 2.5,
                  divisions: 19,
                  onChanged: (v) {
                    setState(() => _mainLayoutScale = v);
                  },
                  onChangeEnd: (v) => _saveMainLayoutSettings(scale: v),
                ),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '${(_mainLayoutScale * 100).round()}%',
                  style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context)!.interfaceAttitudeIndicatorStyle,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 8),
          _buildSegmentedControl<int>(
            glass: glass,
            options: [
              _SegmentedOption<int>(
                value: 2,
                label: AppLocalizations.of(context)!.interfaceAttitudeStyleHud,
              ),
              _SegmentedOption<int>(
                value: 1,
                label: AppLocalizations.of(context)!.interfaceAttitudeStyleMp,
              ),
              _SegmentedOption<int>(
                value: 0,
                label:
                    AppLocalizations.of(context)!.interfaceAttitudeStyleDefault,
              ),
            ],
            selectedValue: _attitudeIndicatorStyle,
            onChanged: (v) {
              setState(() => _attitudeIndicatorStyle = v);
              _saveMainLayoutSettings(attitudeStyle: v);
            },
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                setState(() {
                  _mainLayoutScale = 1.0;
                  _attitudeIndicatorStyle = 2;
                });
                _saveMainLayoutSettings(scale: 1.0, attitudeStyle: 2);
              },
              child: Text(
                AppLocalizations.of(context)!.restoreDefault,
                style: TextStyle(color: glass.onSurfaceVariant),
              ),
            ),
          ),
        ],
      ),
    );

    return AgcPageScaffold(
      title: l10n.interfaceSettings,
      onBack: widget.onBack,
      embedded: widget.embedded,
      body: content,
    );
  }

  Widget _buildColorPickerCard(ColorScheme glass) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showColorPicker(),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: glass.outlineVariant,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: glass.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Icon(Icons.palette, size: 24, color: glass.onSurface),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.currentColor,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppLocalizations.of(context)!.clickToChange,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              // 颜色圆点
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _trackLineColor,
                  border: Border.all(
                    color: glass.outlineVariant,
                    width: 2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showColorPicker() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        // 不再写死 #2C2C2C：它比全站深色面板（#172331）更黑，
        // 在暗色里弹出就是一个"另一个 App 的对话框"。
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
        title: Text(
          AppLocalizations.of(context)!.selectColor,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        content: SingleChildScrollView(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Colors.blue,
              Colors.red,
              Colors.green,
              Colors.yellow,
              Colors.orange,
              Colors.purple,
              Colors.cyan,
              Colors.pink,
              Colors.teal,
              Colors.indigo,
              Colors.amber,
              Colors.lime,
            ].map((color) {
              return GestureDetector(
                onTap: () {
                  _onTrackLineColorChanged(color);
                  Navigator.pop(context);
                },
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(
                      color: _trackLineColor == color
                          ? Theme.of(context).colorScheme.outlineVariant
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.cancel),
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
    // 统一走 AGC 扁平分段控件（替换原自绘实现）。
    return AgcSegmentedControl<T>(
      selected: selectedValue,
      onChanged: onChanged,
      segments: options
          .map((o) => AgcSegment<T>(value: o.value, label: o.label))
          .toList(),
    );
  }

  Widget _buildAircraftIconSelector(ColorScheme glass) {
    final labels = {
      MapMarkerType.fixedWing: AppText.ui('固定翼'),
      MapMarkerType.multirotor: AppText.ui('多旋翼'),
      MapMarkerType.car: AppText.ui('车'),
      MapMarkerType.boat: AppText.ui('船'),
    };
    return Container(
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      child: Row(
        children: MapMarkerType.values.map((type) {
          final isSelected = _mapMarkerType == type;
          return Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _onMapMarkerTypeChanged(type),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    // 这一页的选中态统一是 AgcPalette.flightControl（见
                    // _buildSegmentedControl）。原来这里写死 #FF9800（Material
                    // Orange），和旁边分段控件的 #FFB84D 差一档，同页两个橙。
                    color: isSelected
                        ? AgcPalette.flightControl
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AgcRadius.sm),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        opacity: isSelected ? 1 : 0.55,
                        child: MapMarkerTypeIcon(type: type, size: 26),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        labels[type] ?? '',
                        style: TextStyle(
                          fontSize: AgcType.micro,
                          color: isSelected
                              ? Colors.white
                              : glass.onSurfaceVariant,
                        ),
                      ),
                    ],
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

class _SegmentedOption<T> {
  final T value;
  final String label;

  _SegmentedOption({
    required this.value,
    required this.label,
  });
}
