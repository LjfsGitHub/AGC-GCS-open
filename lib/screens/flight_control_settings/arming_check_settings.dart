import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/fc_settings_param_manifest.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../firmware/apm/ap_arming_check_mask.dart';
import '../../utils/app_text.dart';

/// 解锁检查设置界面
class ArmingCheckSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const ArmingCheckSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<ArmingCheckSettings> createState() => _ArmingCheckSettingsState();
}

class _ArmingCheckSettingsState extends State<ArmingCheckSettings> {
  static const List<String> _logRelatedParamNames = [
    'ARMING_LOG',
    'LOG_DISARMED',
    'LOG_BITMASK',
    'LOG_BACKEND_TYPE',
  ];

  /// 检查项分组卡片之间的间距。
  static const double _groupGap = 10;

  /// 单个检查项瓦片之间的间距。
  static const double _tileGap = 8;

  /// 分组卡片内边距。
  static const double _cardPadding = 10;

  /// 检查项瓦片固定高度：保证同一行严格对齐、不随文案长度抖动。
  static const double _tileHeight = 40;

  /// 单个瓦片的目标最小宽度：宽度够就多排几列，把横向空间吃满。
  static const double _minTileWidth = 160;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      if (!provider.isConnected || provider.isCrsfProtocol) return;
      // 按 manifest 按名拉参（全链路）；避免仅依赖全量列表导致部分 LOG_* 未进缓存时 UI 不显示。
      provider.requestFcScreenParameters(FcSettingsScreenId.armingCheck);
    });
  }

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  // 本地状态：始终为 4.6 语义（开关开 = 执行检查）
  int? _localArmingCheck;
  int? _lastSyncedArmingCheck;
  /// 4.7 [ARMING_SKIPCHK] 原值，用于写回时保留未知位。
  int? _lastSyncedSkipRaw;

  /// 关闭 LOG_BITMASK 前缓存，便于再次打开时恢复
  int? _savedLogBitmaskBeforeDisable;

  bool _hasParameter(String paramName, Map<String, dynamic> parameters) {
    try {
      parameters.keys.firstWhere(
        (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 获取参数值（int）；未加载时返回 null。
  int? _getParameterIntOrNull(
    String paramName,
    Map<String, dynamic> parameters,
  ) {
    try {
      final key = parameters.keys.firstWhere(
        (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
      );
      final value = parameters[key];
      if (value != null) {
        return value.toInt();
      }
    } catch (_) {
      // parameters 中没有
    }
    return null;
  }

  /// 更新 [ARMING_CHECK] 位掩码：「全部」(bit0) 与单项互斥表示方式需正确转换。
  int _updateArmingCheckBitmask({
    required int current,
    required int itemMask,
    required bool enabled,
    required int armingCheckAll,
    required int allStandardChecksMask,
  }) {
    if (itemMask == armingCheckAll) {
      return enabled ? armingCheckAll : 0;
    }

    var base = current;
    if ((base & armingCheckAll) != 0) {
      base = allStandardChecksMask;
    }

    if (enabled) {
      base |= itemMask;
      base &= ~armingCheckAll;
      if ((base & allStandardChecksMask) == allStandardChecksMask) {
        return armingCheckAll;
      }
      return base;
    }

    return base & ~itemMask;
  }

  /// 独立行（主控条 / 机载日志参数）使用的原生开关。
  /// 启用态改用主题感知主色实底轨道 + 白色滑块，浅色/深色主题下都有足够对比度。
  Widget _buildAgcSwitch({
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final accent = AgcSurface.accent(context);
    return Switch(
      value: value,
      onChanged: onChanged,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return Theme.of(context).brightness == Brightness.light
            ? Colors.white
            : scheme.onSurfaceVariant;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return accent;
        return scheme.outline.withValues(alpha: 0.35);
      }),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return accent.withValues(alpha: 0.12);
        }
        return null;
      }),
    );
  }

  /// 机载日志参数行：说明文字占满剩余宽度，开关统一右对齐。
  Widget _buildCompactSwitchRow({
    required String label,
    String? subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
    double labelFontSize = 13,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment:
            subtitle != null ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: labelFontSize,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Padding(
            padding: EdgeInsets.only(top: subtitle != null ? 2 : 0),
            child: _buildAgcSwitch(value: value, onChanged: onChanged),
          ),
        ],
      ),
    );
  }

  Future<void> _commitArmingEnableView({
    required int newEnableView,
    required int previousEnableView,
    required bool usesSkipMask,
    required int currentSkipRaw,
    required TelemetryProvider provider,
    required void Function(void Function()) setLocalState,
    required bool confirmSkipAllIfNeeded,
  }) async {
    if (!mounted) return;

    if (usesSkipMask &&
        confirmSkipAllIfNeeded &&
        newEnableView == 0 &&
        previousEnableView != 0) {
      final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(_t(
                zh: AppText.ui('确认关闭全部解锁检查？'),
                en: 'Disable all arming checks?',
              )),
              content: Text(_t(
                zh: AppText.ui('这会写入 ARMING_SKIPCHK=-1，并跳过当前及未来的所有非强制解锁检查。仅可用于台架调试，切勿用于飞行。'),
                en: 'This writes ARMING_SKIPCHK=-1 and skips all current and future non-mandatory checks. Use only for bench testing, never for flight.',
              )),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(_t(zh: '取消', en: 'Cancel')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(_t(zh: '确认', en: 'Confirm')),
                ),
              ],
            ),
          ) ??
          false;
      if (!confirmed) {
        setLocalState(() {
          _localArmingCheck = previousEnableView;
        });
        return;
      }
    }

    try {
      _localArmingCheck = newEnableView;
      setLocalState(() {});

      if (provider.isConnected) {
        if (usesSkipMask) {
          final skip = ApArmingCheckMask.skipMaskFromEnableView(
            newEnableView,
            currentSkipMask: currentSkipRaw,
          );
          await widget.setParameterSync(
            'ARMING_SKIPCHK',
            skip.toDouble(),
          );
          _lastSyncedSkipRaw = skip;
          _lastSyncedArmingCheck = skip;
        } else {
          await widget.setParameterSync(
            'ARMING_CHECK',
            newEnableView.toDouble(),
          );
          _lastSyncedArmingCheck = newEnableView;
        }
      } else if (usesSkipMask) {
        final skip = ApArmingCheckMask.skipMaskFromEnableView(
          newEnableView,
          currentSkipMask: currentSkipRaw,
        );
        _lastSyncedSkipRaw = skip;
        _lastSyncedArmingCheck = skip;
      } else {
        _lastSyncedArmingCheck = newEnableView;
      }
    } catch (_) {
      setLocalState(() {
        _localArmingCheck = previousEnableView;
      });
    }
  }

  /// 顶部「全部检查」主控条：图标 + 标题/说明 + 启用计数 + 主开关。
  Widget _buildMasterRow({
    required bool value,
    required int enabledCount,
    required int total,
    required ValueChanged<bool> onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final accent = AgcSurface.accent(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isLight ? 0.07 : 0.12),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
            ),
            child: Icon(Icons.done_all, size: 19, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _t(zh: '全部检查', en: 'All checks'),
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _t(
                    zh: '一键开启或关闭全部标准检查项',
                    en: 'Enable or disable all standard checks at once',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: isLight ? 0.85 : 0.12),
              borderRadius: BorderRadius.circular(AgcRadius.pill),
              border: Border.all(color: accent.withValues(alpha: 0.28)),
            ),
            child: Text(
              '$enabledCount / $total',
              style: TextStyle(
                color: accent,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _buildAgcSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  /// 分组卡片：每张横向铺满内容区，瓦片按整宽计算列数。
  /// 列数只由内容区宽度决定，不依赖屏幕方向；用 Row + Expanded 分行，
  /// 避免 Wrap 在「算出来刚好等于内宽」时因浮点误差退化成单列。
  Widget _buildCheckGroups({
    required List<_ArmingCheckGroup> groups,
    required bool Function(int mask) isEnabled,
    required Future<void> Function(int mask, bool enabled) onToggle,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final innerWidth = math.max(0.0, width - _cardPadding * 2);
        final maxCols = ((innerWidth + _tileGap) / (_minTileWidth + _tileGap))
            .floor()
            .clamp(1, 8);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < groups.length; i++) ...[
              if (i > 0) const SizedBox(height: _groupGap),
              _buildGroupCard(
                group: groups[i],
                // 项数少于可用列数时按项数排，避免出现空格位浪费。
                tileColumns: math.min(maxCols, groups[i].items.length),
                isEnabled: isEnabled,
                onToggle: onToggle,
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildGroupCard({
    required _ArmingCheckGroup group,
    required int tileColumns,
    required bool Function(int mask) isEnabled,
    required Future<void> Function(int mask, bool enabled) onToggle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final enabledCount =
        group.items.where((item) => isEnabled(item.value)).length;

    return Container(
      padding: const EdgeInsets.all(_cardPadding),
      decoration: BoxDecoration(
        color: AgcSurface.panel(context),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: AgcSurface.line(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black
                .withValues(alpha: isLight ? 0.04 : 0.12),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: group.accent.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Icon(group.icon, size: 15, color: group.accent),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  group.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$enabledCount/${group.items.length}',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildTileRows(
            group: group,
            columns: tileColumns,
            isEnabled: isEnabled,
            onToggle: onToggle,
          ),
        ],
      ),
    );
  }

  /// 把分组内的检查项按 [columns] 切成若干行，每行用 Expanded 均分列宽。
  /// 末行不足时用空占位补齐，保证所有行的开关位置严格对齐。
  Widget _buildTileRows({
    required _ArmingCheckGroup group,
    required int columns,
    required bool Function(int mask) isEnabled,
    required Future<void> Function(int mask, bool enabled) onToggle,
  }) {
    final rows = <Widget>[];
    for (var start = 0; start < group.items.length; start += columns) {
      final end = math.min(start + columns, group.items.length);
      final rowItems = group.items.sublist(start, end);
      rows.add(
        Row(
          children: [
            for (var c = 0; c < columns; c++) ...[
              if (c > 0) const SizedBox(width: _tileGap),
              Expanded(
                child: c < rowItems.length
                    ? _buildCheckTile(
                        label: rowItems[c].key,
                        value: isEnabled(rowItems[c].value),
                        accent: group.accent,
                        onTap: () => onToggle(
                          rowItems[c].value,
                          !isEnabled(rowItems[c].value),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: _tileGap),
          rows[r],
        ],
      ],
    );
  }

  /// 单个检查项：等高瓦片，整块可点，开关统一右对齐。
  /// 启用/停用用底色、边框、状态点与文字权重四重区分，便于一眼扫出被关闭的项。
  Widget _buildCheckTile({
    required String label,
    required bool value,
    required Color accent,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final background = value
        ? accent.withValues(alpha: isLight ? 0.08 : 0.14)
        : (isLight
            ? AgcSurface.carbon(context)
            : Colors.white.withValues(alpha: 0.03));
    final borderColor = value
        ? accent.withValues(alpha: 0.45)
        : AgcSurface.line(context).withValues(alpha: 0.85);

    return Semantics(
      container: true,
      toggled: value,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          child: Container(
            height: _tileHeight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: value
                        ? accent
                        : scheme.onSurfaceVariant.withValues(alpha: 0.45),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message: label,
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color:
                            value ? scheme.onSurface : scheme.onSurfaceVariant,
                        fontSize: 13,
                        fontWeight:
                            value ? FontWeight.w500 : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _MiniSwitch(value: value, accent: accent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 获取参数值（int类型，不区分大小写）；缺失时用 [fallback]。
  int _getParameterInt(
    String paramName,
    Map<String, dynamic> parameters, {
    int fallback = 1,
  }) {
    return _getParameterIntOrNull(paramName, parameters) ?? fallback;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AgcSpacing.lg),
      child: Consumer<TelemetryProvider>(
        builder: (context, provider, child) {
          final parameters = provider.parameters;
          final usesSkipMask = _hasParameter('ARMING_SKIPCHK', parameters);
          final skipRaw = usesSkipMask
              ? _getParameterInt('ARMING_SKIPCHK', parameters, fallback: 0)
              : 0;
          final enableView = usesSkipMask
              ? ApArmingCheckMask.enableViewFromSkipMask(skipRaw)
              : _getParameterInt('ARMING_CHECK', parameters);

          final syncKey = usesSkipMask ? skipRaw : enableView;
          final shouldSync = _lastSyncedArmingCheck == null ||
              _lastSyncedArmingCheck != syncKey;
          if (shouldSync) {
            _localArmingCheck = enableView;
            _lastSyncedArmingCheck = syncKey;
            if (usesSkipMask) _lastSyncedSkipRaw = skipRaw;
          }

          return FcSettingsSectionCard(
            title: localizations.armingCheck,
            icon: Icons.verified_user,
            accentColor: AgcStatus.success,
            margin: EdgeInsets.zero,
            children: [
              _buildArmingCheckSection(
                enableView,
                parameters,
                provider,
                usesSkipMask: usesSkipMask,
                skipRaw: skipRaw,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildArmingCheckSection(
    int armingCheck,
    Map<String, dynamic> parameters,
    TelemetryProvider provider, {
    required bool usesSkipMask,
    required int skipRaw,
  }) {
    // ARMING_CHECK位掩码定义
    const int armingCheckAll = 1;
    const int armingCheckBaro = 2;
    const int armingCheckCompass = 4;
    const int armingCheckGps = 8;
    const int armingCheckIns = 16;
    const int armingCheckParameters = 32;
    const int armingCheckRc = 64;
    const int armingCheckVoltage = 128;
    const int armingCheckBattery = 256;
    const int armingCheckAirspeed = 512;
    const int armingCheckLogging = 1024;
    const int armingCheckSwitch = 2048;
    const int armingCheckGpsConfig = 4096;
    const int armingCheckSystem = 8192;
    const int armingCheckMission = 16384;
    const int armingCheckRangefinder = 32768;
    const int armingCheckCamera = 65536;
    const int armingCheckAuxauth = 131072;
    const int armingCheckFft = 262144;

    // 计算所有标准检查项的总掩码（不包括ARMING_CHECK_ALL）
    const int allStandardChecksMask = armingCheckBaro |
        armingCheckCompass |
        armingCheckGps |
        armingCheckIns |
        armingCheckParameters |
        armingCheckRc |
        armingCheckVoltage |
        armingCheckBattery |
        armingCheckAirspeed |
        armingCheckLogging |
        armingCheckSwitch |
        armingCheckGpsConfig |
        armingCheckSystem |
        armingCheckMission |
        armingCheckRangefinder |
        armingCheckCamera |
        armingCheckAuxauth |
        armingCheckFft;

    final ColorScheme glass = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final sensorsColor = isLight
        ? AgcDaylightColors.electricBlue
        : AgcSpaceColors.electricBlue;
    final powerColor = isLight
        ? AgcDaylightColors.warningAmber
        : AgcSpaceColors.warningAmber;
    final systemColor =
        isLight ? AgcDaylightColors.cyan : AgcSpaceColors.cyan;
    final peripheralColor = isLight
        ? AgcDaylightColors.missionGreen
        : AgcSpaceColors.missionGreen;

    // 仅调整展示分组与顺序，位掩码取值与写入语义完全不变。
    final groups = <_ArmingCheckGroup>[
      _ArmingCheckGroup(
        title: _t(zh: '传感器与导航', en: 'Sensors & Navigation'),
        icon: Icons.sensors,
        accent: sensorsColor,
        items: [
          MapEntry(_t(zh: '气压计', en: 'Barometer'), armingCheckBaro),
          MapEntry(_t(zh: '罗盘', en: 'Compass'), armingCheckCompass),
          MapEntry(_t(zh: 'GPS锁定', en: 'GPS lock'), armingCheckGps),
          const MapEntry('INS', armingCheckIns),
          MapEntry(_t(zh: '空速计', en: 'Airspeed'), armingCheckAirspeed),
          MapEntry(
              _t(zh: 'GPS配置', en: 'GPS Configuration'), armingCheckGpsConfig),
          MapEntry(_t(zh: '测距仪', en: 'Rangefinder'), armingCheckRangefinder),
        ],
      ),
      _ArmingCheckGroup(
        title: _t(zh: '电源与安全', en: 'Power & Safety'),
        icon: Icons.battery_charging_full,
        accent: powerColor,
        items: [
          MapEntry(
              _t(zh: '板载电压', en: 'Board voltage'), armingCheckVoltage),
          MapEntry(
              _t(zh: '电池电量', en: 'Battery level'), armingCheckBattery),
          MapEntry(
              _t(zh: '硬件安全开关', en: 'Hardware safety switch'),
              armingCheckSwitch),
        ],
      ),
      _ArmingCheckGroup(
        title: _t(zh: '系统与参数', en: 'System & Parameters'),
        icon: Icons.tune,
        accent: systemColor,
        items: [
          MapEntry(_t(zh: '参数', en: 'Parameters'), armingCheckParameters),
          MapEntry(_t(zh: '系统', en: 'System'), armingCheckSystem),
          MapEntry(_t(zh: '任务', en: 'Mission'), armingCheckMission),
          const MapEntry('FFT', armingCheckFft),
          const MapEntry('AuxAuth', armingCheckAuxauth),
        ],
      ),
      _ArmingCheckGroup(
        title: _t(zh: '控制与外设', en: 'Control & Peripherals'),
        icon: Icons.devices_other,
        accent: peripheralColor,
        items: [
          MapEntry(_t(zh: '遥控通道', en: 'RC Channels'), armingCheckRc),
          MapEntry(
              _t(zh: '日志可用性', en: 'Logging Available'),
              armingCheckLogging),
          MapEntry(_t(zh: '相机', en: 'Camera'), armingCheckCamera),
        ],
      ),
    ];

    return StatefulBuilder(
      builder: (context, setLocalState) {
        final currentArmingCheck = _localArmingCheck ?? armingCheck;

        bool isEnabled(int mask) =>
            (currentArmingCheck & armingCheckAll) != 0 ||
            (currentArmingCheck & mask) != 0;

        final allEnabled =
            (currentArmingCheck & armingCheckAll) != 0 ||
                (currentArmingCheck & allStandardChecksMask) ==
                    allStandardChecksMask;
        final total =
            groups.fold<int>(0, (sum, g) => sum + g.items.length);
        final enabledCount = groups.fold<int>(
          0,
          (sum, g) =>
              sum + g.items.where((e) => isEnabled(e.value)).length,
        );

        Future<void> toggle(int mask, bool enabled) async {
          final newEnableView = _updateArmingCheckBitmask(
            current: currentArmingCheck,
            itemMask: mask,
            enabled: enabled,
            armingCheckAll: armingCheckAll,
            allStandardChecksMask: allStandardChecksMask,
          );
          await _commitArmingEnableView(
            newEnableView: newEnableView,
            previousEnableView: currentArmingCheck,
            usesSkipMask: usesSkipMask,
            currentSkipRaw: _lastSyncedSkipRaw ?? skipRaw,
            provider: provider,
            setLocalState: setLocalState,
            confirmSkipAllIfNeeded: mask == armingCheckAll,
          );
        }

        return SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildMasterRow(
                value: allEnabled,
                enabledCount: enabledCount,
                total: total,
                onChanged: (enabled) async {
                  await toggle(armingCheckAll, enabled);
                },
              ),
              const SizedBox(height: AgcSpacing.md),
              _buildCheckGroups(
                groups: groups,
                isEnabled: isEnabled,
                onToggle: toggle,
              ),
              const SizedBox(height: AgcSpacing.md),
              _buildLoggingSection(parameters, provider, glass),
              const SizedBox(height: 12),
              FcSettingsInfoBanner(
                icon: Icons.warning_amber,
                message: AppLocalizations.of(context)!.armingCheckWarning,
                accent: AgcStatus.danger,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLoggingSection(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    if (!provider.isConnected || provider.isCrsfProtocol) {
      return const SizedBox.shrink();
    }

    final loadingHint = _t(zh: '参数加载中…', en: 'Loading parameter…');
    final armingLogValue = _getParameterIntOrNull('ARMING_LOG', parameters);
    final logDisarmedValue = _getParameterIntOrNull('LOG_DISARMED', parameters);
    final logBitmaskValue = _getParameterIntOrNull('LOG_BITMASK', parameters);
    final logBackendValue =
        _getParameterIntOrNull('LOG_BACKEND_TYPE', parameters);
    final logBackendDropdown = (logBackendValue ?? 1).clamp(0, 7);
    final logBackendItems = _logBackendTypeDropdownItems();
    final anyLogParamLoaded = _logRelatedParamNames
        .any((name) => _hasParameter(name, parameters));

    return FcSettingsSubSection(
      accent: AgcPalette.system,
      padding: const EdgeInsets.all(AgcSpacing.md),
      title: _t(zh: '机载日志', en: 'Onboard logging'),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _t(
              zh: AppText.ui('与「日志未启动 / 日志记录失败」等预解锁报警相关；无 SD 卡时可关闭日志检查或停用机载记录。'),
              en: 'Related to PreArm messages such as logging not started or logging failed. Without an SD card, disable logging checks or onboard recording.',
            ),
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: AgcType.caption,
            ),
          ),
          const SizedBox(height: AgcSpacing.md),
          if (!anyLogParamLoaded)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                loadingHint,
                style: TextStyle(
                  color: glass.onSurfaceVariant,
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          _buildBoolParamSwitch(
            glass: glass,
            label: _t(
              zh: AppText.ui('解锁前检查日志系统 (ARMING_LOG)'),
              en: 'Check log system before arming (ARMING_LOG)',
            ),
            subtitle: armingLogValue == null ? loadingHint : null,
            value: armingLogValue != null && armingLogValue != 0,
            onChanged: armingLogValue == null
                ? null
                : (enabled) => _setBoolParam(
                      provider,
                      'ARMING_LOG',
                      enabled,
                    ),
          ),
          _buildBoolParamSwitch(
            glass: glass,
            label: _t(
              zh: AppText.ui('未解锁时也记录日志 (LOG_DISARMED)'),
              en: 'Log while disarmed (LOG_DISARMED)',
            ),
            subtitle: logDisarmedValue == null
                ? loadingHint
                : _t(
                    zh: AppText.ui('有助于上电后尽早启动 DataFlash，减少「日志未启动」。'),
                    en: 'Starts DataFlash earlier after boot; reduces "logging not started".',
                  ),
            value: logDisarmedValue != null && logDisarmedValue != 0,
            onChanged: logDisarmedValue == null
                ? null
                : (enabled) => _setBoolParam(
                      provider,
                      'LOG_DISARMED',
                      enabled,
                    ),
          ),
          _buildBoolParamSwitch(
            glass: glass,
            label: _t(
              zh: AppText.ui('启用机载数据记录 (LOG_BITMASK)'),
              en: 'Enable onboard data logging (LOG_BITMASK)',
            ),
            subtitle: logBitmaskValue == null
                ? loadingHint
                : _t(
                    zh: AppText.ui('关闭后将 LOG_BITMASK 设为 0；再次打开时恢复上次非零值。'),
                    en: 'Off sets LOG_BITMASK to 0; turning on restores the last non-zero value.',
                  ),
            value: logBitmaskValue != null && logBitmaskValue != 0,
            onChanged: logBitmaskValue == null
                ? null
                : (enabled) async {
                    final current = logBitmaskValue;
                    if (!enabled) {
                      if (current != 0) {
                        _savedLogBitmaskBeforeDisable = current;
                      }
                      await _setBoolParam(provider, 'LOG_BITMASK', false);
                    } else {
                      final restore = _savedLogBitmaskBeforeDisable;
                      final value = (restore != null && restore != 0)
                          ? restore
                          : 65535;
                      if (!provider.isConnected) return;
                      await widget.setParameterSync(
                        'LOG_BITMASK',
                        value.toDouble(),
                      );
                    }
                  },
          ),
          const SizedBox(height: 4),
          Text(
            _t(
              zh: AppText.ui('日志后端 (LOG_BACKEND_TYPE)'),
              en: 'Log backend (LOG_BACKEND_TYPE)',
            ),
            style: TextStyle(
              color: glass.onSurface,
              fontSize: AgcType.bodySmall,
            ),
          ),
          if (logBackendValue == null) ...[
            const SizedBox(height: 4),
            Text(
              loadingHint,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: AgcType.micro,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          const SizedBox(height: 6),
          DropdownButtonFormField<int>(
            value: logBackendValue == null ? null : logBackendDropdown,
            decoration: InputDecoration(
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              hintText: loadingHint,
            ),
            dropdownColor: glass.surface,
            style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
            isExpanded: true,
            items: logBackendItems,
            onChanged: logBackendValue == null || !provider.isConnected
                ? null
                : (value) async {
                    if (value == null) return;
                    await widget.setParameterSync(
                      'LOG_BACKEND_TYPE',
                      value.toDouble(),
                    );
                  },
          ),
        ],
      );
        },
      ),
    );
  }

  /// ArduPilot [LOG_BACKEND_TYPE] 位掩码：bit0=File(SD)，bit1=MAVLink，bit2=Block(DataFlash)。
  List<DropdownMenuItem<int>> _logBackendTypeDropdownItems() {
    final labels = <int, ({String zh, String en})>{
      0: (zh: AppText.ui('0 — 关闭（无日志后端）'), en: '0 — Disabled (no backend)'),
      1: (zh: AppText.ui('1 — SD 卡文件'), en: '1 — SD card (file)'),
      2: (zh: AppText.ui('2 — MAVLink 流'), en: '2 — MAVLink stream'),
      3: (zh: AppText.ui('3 — SD 卡 + MAVLink'), en: '3 — SD card + MAVLink'),
      4: (zh: AppText.ui('4 — 板载 DataFlash'), en: '4 — Onboard DataFlash (block)'),
      5: (zh: AppText.ui('5 — SD 卡 + DataFlash'), en: '5 — SD card + DataFlash'),
      6: (zh: '6 — MAVLink + DataFlash', en: '6 — MAVLink + DataFlash'),
      7: (
        zh: AppText.ui('7 — SD 卡 + MAVLink + DataFlash（全部）'),
        en: '7 — SD card + MAVLink + DataFlash (all)',
      ),
    };
    return List.generate(8, (value) {
      final label = labels[value]!;
      return DropdownMenuItem(
        value: value,
        child: Text(
          _t(zh: label.zh, en: label.en),
          overflow: TextOverflow.ellipsis,
        ),
      );
    });
  }

  Widget _buildBoolParamSwitch({
    required ColorScheme glass,
    required String label,
    String? subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AgcSpacing.sm),
      child: _buildCompactSwitchRow(
        label: label,
        subtitle: subtitle,
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  Future<void> _setBoolParam(
    TelemetryProvider provider,
    String paramName,
    bool enabled,
  ) async {
    if (!provider.isConnected) return;
    await widget.setParameterSync(paramName, enabled ? 1.0 : 0.0);
  }
}

/// 解锁检查项的展示分组（不改变任何位掩码语义）。
class _ArmingCheckGroup {
  const _ArmingCheckGroup({
    required this.title,
    required this.icon,
    required this.accent,
    required this.items,
  });

  final String title;
  final IconData icon;
  final Color accent;
  final List<MapEntry<String, int>> items;
}

/// 网格瓦片内的紧凑开关：只负责状态呈现，点击由整块瓦片统一处理，
/// 避免与原生 Switch 争抢手势，同时让 18 个开关不再喧宾夺主。
class _MiniSwitch extends StatelessWidget {
  const _MiniSwitch({required this.value, required this.accent});

  final bool value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final track = value
        ? accent.withValues(alpha: 0.32)
        : scheme.outline.withValues(alpha: 0.30);
    final thumb = value
        ? accent
        : (isLight ? Colors.white : scheme.onSurfaceVariant);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 34,
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(AgcRadius.pill),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 160),
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: thumb,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
