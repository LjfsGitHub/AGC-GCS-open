import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../firmware/px4/px4_firmware_plugin.dart';
import '../providers/telemetry_provider.dart';
import '../theme/agc_tokens.dart';
import '../utils/vehicle_type_detector.dart';
import 'agc/agc_center_sheet.dart';
import '../utils/app_text.dart';

/// 居中弹出飞行模式选择器。
Future<void> showFlightModePicker({
  required BuildContext context,
  required List<FlightModeItem> modes,
  required int currentModeValue,
  required bool isConnected,
  ValueChanged<int>? onModeSelected,
  int Function(TelemetryProvider provider)? currentModeSelector,
}) {
  return showAgcCenterSheet<void>(
    context: context,
    scrollable: false,
    maxWidth: 640,
    builder: (sheetContext) {
      final maxH = agcCenterSheetMaxHeight(sheetContext, factor: 0.84);
      if (currentModeSelector != null) {
        return SizedBox(
          height: maxH,
          width: double.infinity,
          child: Selector<TelemetryProvider, int>(
            selector: (_, p) => currentModeSelector(p),
            builder: (ctx, latestMode, __) => FlightModeDialog(
              modes: modes,
              currentModeValue: latestMode,
              isConnected: isConnected,
              onModeSelected: onModeSelected,
            ),
          ),
        );
      }
      return SizedBox(
        height: maxH,
        width: double.infinity,
        child: FlightModeDialog(
          modes: modes,
          currentModeValue: currentModeValue,
          isConnected: isConnected,
          onModeSelected: onModeSelected,
        ),
      );
    },
  );
}

/// 飞行模式选择：AGC 居中弹窗 + 响应式网格，小屏可滚动且文字完整显示。
class FlightModeDialog extends StatelessWidget {
  const FlightModeDialog({
    super.key,
    required this.modes,
    required this.currentModeValue,
    this.onModeSelected,
    this.isConnected = true,
  });

  final List<FlightModeItem> modes;
  final int currentModeValue;
  final Function(int)? onModeSelected;
  final bool isConnected;

  static int _crossAxisCount(double width) {
    if (width >= 520) return 4;
    if (width >= 360) return 3;
    return 2;
  }

  static double _tileExtent(bool hasSubtitle) => hasSubtitle ? 84 : 72;

  @override
  Widget build(BuildContext context) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    final hasSubtitle = isZh &&
        modes.any((m) {
          final parts = m.displayParts(context);
          return parts.$2 != null;
        });

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = _crossAxisCount(constraints.maxWidth);
        const spacing = AgcSpacing.sm;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AgcSpacing.lg,
                AgcSpacing.md,
                AgcSpacing.sm,
                AgcSpacing.sm,
              ),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 18,
                    decoration: BoxDecoration(
                      color: AgcSurface.accent(context),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: AgcSpacing.sm),
                  Expanded(
                    child: Text(
                      isZh ? '飞行模式' : 'Flight Mode',
                      style: TextStyle(
                        color: AgcSurface.textPrimary(context),
                        fontSize: AgcType.subtitle,
                        fontWeight: AgcType.semibold,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: Icon(
                      Icons.close,
                      color: AgcSurface.textSecondary(context),
                      size: 20,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            if (!isConnected)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AgcSpacing.lg,
                  0,
                  AgcSpacing.lg,
                  AgcSpacing.sm,
                ),
                child: Text(
                  isZh ? '未连接飞控，无法切换模式' : 'Not connected — mode switch disabled',
                  style: TextStyle(
                    color: AgcStatus.warning,
                    fontSize: AgcType.label,
                  ),
                ),
              ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(
                  AgcSpacing.lg,
                  0,
                  AgcSpacing.lg,
                  AgcSpacing.lg,
                ),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: spacing,
                  mainAxisSpacing: spacing,
                  mainAxisExtent: _tileExtent(hasSubtitle),
                ),
                itemCount: modes.length,
                itemBuilder: (context, index) {
                  final mode = modes[index];
                  final isSelected = mode.value == currentModeValue;
                  return _ModeTile(
                    mode: mode,
                    isSelected: isSelected,
                    enabled: isConnected,
                    onTap: () {
                      Navigator.pop(context);
                      Future.microtask(() => onModeSelected?.call(mode.value));
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.mode,
    required this.isSelected,
    required this.enabled,
    required this.onTap,
  });

  final FlightModeItem mode;
  final bool isSelected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AgcSurface.accent(context);
    final (primary, secondary) = mode.displayParts(context);

    return Material(
      color: isSelected
          ? accent.withValues(alpha: 0.12)
          : AgcSurface.carbon(context),
      borderRadius: BorderRadius.circular(AgcRadius.md),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AgcRadius.md),
            border: Border.all(
              color: isSelected ? accent : AgcSurface.line(context),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AgcSpacing.sm,
            vertical: AgcSpacing.sm,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                mode.icon,
                color: isSelected
                    ? accent
                    : (enabled
                        ? AgcSurface.textPrimary(context)
                        : AgcSurface.textTertiary(context)),
                size: 20,
              ),
              const SizedBox(height: 4),
              Text(
                primary,
                style: TextStyle(
                  color: isSelected
                      ? accent
                      : AgcSurface.textPrimary(context),
                  fontSize: AgcType.label,
                  fontWeight:
                      isSelected ? AgcType.semibold : AgcType.medium,
                  height: 1.15,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                softWrap: true,
              ),
              if (secondary != null) ...[
                const SizedBox(height: 2),
                Text(
                  secondary,
                  style: TextStyle(
                    color: isSelected
                        ? accent.withValues(alpha: 0.85)
                        : AgcSurface.textSecondary(context),
                    fontSize: AgcType.caption,
                    height: 1.1,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum FlightModeCategory {
  manual,
  assisted,
  auto,
}

class FlightModeItem {
  final String label;
  final int value;
  final IconData icon;
  final FlightModeCategory category;

  FlightModeItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.category,
  });

  String getChineseLabel() {
    return _flightModeChineseTranslations[label] ?? label;
  }

  /// 主标题 + 可选英文副标题（网格两行展示，避免「手动（Manual）」被截断）。
  (String primary, String? secondary) displayParts(BuildContext context) {
    final isChinese = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    if (isChinese) {
      final chinese = getChineseLabel();
      if (chinese != label) {
        return (chinese, label.toUpperCase());
      }
    }
    return (label, null);
  }

  /// 显示为「中文（英文）」；无翻译时仅英文
  String getDisplayLabel([BuildContext? context]) {
    if (context == null) return label;
    final isChinese = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    if (!isChinese) return label;
    final chinese = getChineseLabel();
    if (chinese == label) {
      return label;
    }
    return '$chinese（$label）';
  }

  /// 日志回放等：按模式英文名本地化；[mavType] 用于区分固定翼 LOITER（盘旋）与多旋翼（悬停）
  static String getDisplayLabelForModeName(
      String modeName, BuildContext context,
      {int? mavType}) {
    if (modeName.isEmpty) return modeName;
    String chinese = _flightModeChineseTranslations[modeName] ?? modeName;
    int mavTypeFixedWing = 1;
    if ((modeName == 'LOITER' || modeName == 'Loiter') &&
        mavType == mavTypeFixedWing) {
      chinese = AppText.ui('盘旋');
    }
    final isChinese = Localizations.localeOf(context).languageCode == 'zh';
    if (isChinese && chinese != modeName) return '$chinese（$modeName）';
    return modeName;
  }

  static final Map<String, String> _flightModeChineseTranslations = {
    'Manual': AppText.ui('手动'),
    'CIRCLE': AppText.ui('盘旋'),
    'STABILIZE': AppText.ui('自稳'),
    'TRAINING': AppText.ui('训练'),
    'ACRO': AppText.ui('特技'),
    'FBWA': AppText.ui('飞控辅助A'),
    'FBWB': AppText.ui('飞控辅助B'),
    'CRUISE': AppText.ui('巡航'),
    'AUTOTUNE': AppText.ui('自动调参'),
    'Auto': AppText.ui('航点'),
    'AUTO': AppText.ui('航点'),
    'RTL': AppText.ui('返航'),
    'Loiter': AppText.ui('盘旋'),
    'LOITER': AppText.ui('悬停'),
    'TAKEOFF': AppText.ui('起飞'),
    'AVOID_ADSB': AppText.ui('避让ADS-B'),
    'Guided': AppText.ui('引导'),
    'GUIDED': AppText.ui('引导'),
    'QSTABILIZE': AppText.ui('垂起自稳'),
    'QHOVER': AppText.ui('垂起定高'),
    'QLOITER': AppText.ui('垂起悬停'),
    'QLAND': AppText.ui('垂起降落'),
    'QRTL': AppText.ui('垂起返航'),
    'QAUTOTUNE': AppText.ui('垂起自动调参'),
    'QACRO': AppText.ui('垂起特技'),
    'THERMAL': AppText.ui('热气流'),
    'Loiter to QLand': AppText.ui('盘旋至垂起降'),
    'LOITER_ALT_QLAND': AppText.ui('盘旋至垂起降'),
    'AUTOLAND': AppText.ui('自动降落'),
    'INITIALIZING': AppText.ui('初始化'),
    'INITIALISING': AppText.ui('初始化'),
    'MISSION': AppText.ui('任务'),
    'ALT_HOLD': AppText.ui('定高'),
    'ALTHOLD': AppText.ui('定高'),
    'ANGLE': AppText.ui('角度'),
    'HORIZON': AppText.ui('地平线'),
    'POSHOLD': AppText.ui('定点'),
    'BRAKE': AppText.ui('刹车'),
    'LAND': AppText.ui('降落'),
    'THROW': AppText.ui('抛飞'),
    'GUIDED_NOGPS': AppText.ui('引导无GPS'),
    'SMART_RTL': AppText.ui('智能返航'),
    'DRIFT': AppText.ui('漂移'),
    'SPORT': AppText.ui('运动'),
    'FLIP': AppText.ui('翻滚'),
    'MANUAL': AppText.ui('手动'),
    'STEERING': AppText.ui('转向'),
    'HOLD': AppText.ui('保持'),
    'FOLLOW': AppText.ui('跟随'),
    'SIMPLE': AppText.ui('简单'),
    'DOCK': AppText.ui('停靠'),
    'STABILIZED': AppText.ui('自稳'),
    'ALTCTL': AppText.ui('高度控制'),
    'POSCTL': AppText.ui('位置控制'),
    'AUTONOMOUS': AppText.ui('自主'),
    'RTH': AppText.ui('返航'),
    'FAILSAFE': AppText.ui('失控保护'),
  };

  /// [firmwareName] 用于 HEARTBEAT 中 `mavType` 仍为 0（未就绪）时识别 ArduRover 等，避免误用固定翼模式表。
  ///
  /// 当提供 [parameters] 时，优先按 [VehicleTypeDetector]（含 FRAME_CLASS 回退）选择模式表，避免 Rover 已识别为车船却仍落到默认固定翼列表（含 Q 垂起模式）。
  static List<FlightModeItem> getModesForAutopilot(
    int autopilotType, {
    int? mavType,
    String? firmwareName,
    String? firmwareVersion,
    Map<String, dynamic>? parameters,
  }) {
    if (parameters != null && parameters.isNotEmpty) {
      final paramMap = parameters.map((k, v) => MapEntry(k.toString(), v));
      final vt = VehicleTypeDetector.detectVehicleType(
        paramMap,
        mavType ?? 0,
        firmwareVersion: firmwareVersion,
        firmwareName: firmwareName,
      );
      switch (vt) {
        case VehicleType.rover:
        case VehicleType.boat:
          return getArduPilotRoverModes();
        case VehicleType.copter:
          return getArduPilotCopterModes();
        case VehicleType.plane:
        case VehicleType.vtol:
          return getArduPilotPlaneModes();
        case VehicleType.helicopter:
          return getArduPilotHelicopterModes();
        case VehicleType.unknown:
          break;
      }
    }

    if (autopilotType == 3) {
      final fw = (firmwareName ?? '').toLowerCase();
      if (fw.contains('ardurover') || fw.contains('arduboat')) {
        return getArduPilotRoverModes();
      }
      if (fw.contains('arducopter') || fw.contains('ardublimp')) {
        return getArduPilotCopterModes();
      }
      if (fw.contains('arduplane')) {
        return getArduPilotPlaneModes();
      }
      if (mavType != null && mavType != 0) {
        return getModesForMavType(mavType);
      }
      return getArduPilotPlaneModes();
    } else if (autopilotType == 12) {
      return getPx4Modes();
    } else {
      return getArduPilotPlaneModes();
    }
  }

  static List<FlightModeItem> getModesForMavType(int mavType) {
    const int mavTypeFixedWing = 1;
    const int mavTypeQuadrotor = 2;
    const int mavTypeRover = 5;
    const int mavTypeGroundRover = 10;
    const int mavTypeSurfaceBoat = 11;
    const int mavTypeCoaxial = 3;
    const int mavTypeHelicopter = 4;

    if (mavType == mavTypeFixedWing) {
      return getArduPilotPlaneModes();
    } else if (mavType == mavTypeQuadrotor) {
      return getArduPilotCopterModes();
    } else if (mavType == mavTypeRover ||
        mavType == mavTypeGroundRover ||
        mavType == mavTypeSurfaceBoat) {
      return getArduPilotRoverModes();
    } else if (mavType == mavTypeCoaxial || mavType == mavTypeHelicopter) {
      return getArduPilotHelicopterModes();
    } else {
      return getArduPilotPlaneModes();
    }
  }

  static List<FlightModeItem> getArduPilotPlaneModes() {
    return [
      FlightModeItem(
          label: 'Manual',
          value: 0,
          icon: Icons.flight,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'CIRCLE',
          value: 1,
          icon: Icons.rotate_right,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'STABILIZE',
          value: 2,
          icon: Icons.center_focus_strong,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'TRAINING',
          value: 3,
          icon: Icons.flight,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'ACRO',
          value: 4,
          icon: Icons.waves,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'FBWA',
          value: 5,
          icon: Icons.flight,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'FBWB',
          value: 6,
          icon: Icons.flight,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'CRUISE',
          value: 7,
          icon: Icons.send,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'AUTOTUNE',
          value: 8,
          icon: Icons.tune,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'Auto',
          value: 10,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'RTL',
          value: 11,
          icon: Icons.home,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'Loiter',
          value: 12,
          icon: Icons.loop,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'TAKEOFF',
          value: 13,
          icon: Icons.flight_takeoff,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'AVOID_ADSB',
          value: 14,
          icon: Icons.warning,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'Guided',
          value: 15,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'QSTABILIZE',
          value: 17,
          icon: Icons.flight,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'QHOVER',
          value: 18,
          icon: Icons.flight,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'QLOITER',
          value: 19,
          icon: Icons.loop,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'QLAND',
          value: 20,
          icon: Icons.flight_land,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'QRTL',
          value: 21,
          icon: Icons.home,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'QAUTOTUNE',
          value: 22,
          icon: Icons.tune,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'QACRO',
          value: 23,
          icon: Icons.waves,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'THERMAL',
          value: 24,
          icon: Icons.thermostat,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'Loiter to QLand',
          value: 25,
          icon: Icons.flight_land,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'AUTOLAND',
          value: 26,
          icon: Icons.flight_land,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'INITIALIZING',
          value: 16,
          icon: Icons.power_settings_new,
          category: FlightModeCategory.auto),
    ];
  }

  static List<FlightModeItem> getPx4Modes() {
    IconData iconFor(String label) {
      switch (label) {
        case 'MANUAL':
          return Icons.flight;
        case 'STABILIZED':
          return Icons.center_focus_strong;
        case 'ACRO':
          return Icons.waves;
        case 'ALTCTL':
          return Icons.height;
        case 'POSCTL':
          return Icons.flight;
        case 'LOITER':
          return Icons.loop;
        case 'MISSION':
          return Icons.map;
        case 'RTL':
          return Icons.home;
        case 'OFFBOARD':
          return Icons.cloud;
        case 'RATTITUDE':
          return Icons.rotate_right;
        case 'PRECLAND':
          return Icons.precision_manufacturing;
        default:
          return Icons.flight;
      }
    }

    FlightModeCategory categoryFor(String label) {
      switch (label) {
        case 'MANUAL':
        case 'STABILIZED':
        case 'ACRO':
        case 'RATTITUDE':
          return FlightModeCategory.manual;
        case 'ALTCTL':
        case 'POSCTL':
        case 'OFFBOARD':
          return FlightModeCategory.assisted;
        default:
          return FlightModeCategory.auto;
      }
    }

    return Px4FirmwarePlugin.instance
        .settableFlightModes()
        .map(
          (e) => FlightModeItem(
            label: e.label,
            value: e.customMode,
            icon: iconFor(e.label),
            category: categoryFor(e.label),
          ),
        )
        .toList();
  }

  static List<FlightModeItem> getArduPilotCopterModes() {
    return [
      FlightModeItem(
          label: 'STABILIZE',
          value: 0,
          icon: Icons.center_focus_strong,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'ACRO',
          value: 1,
          icon: Icons.waves,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'ALT_HOLD',
          value: 2,
          icon: Icons.flight,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'POSHOLD',
          value: 16,
          icon: Icons.flight,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'BRAKE',
          value: 17,
          icon: Icons.flight,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'AUTO',
          value: 3,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'GUIDED',
          value: 4,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'LOITER',
          value: 5,
          icon: Icons.loop,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'RTL',
          value: 6,
          icon: Icons.home,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'CIRCLE',
          value: 7,
          icon: Icons.rotate_right,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'LAND',
          value: 9,
          icon: Icons.flight_land,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'AUTOTUNE',
          value: 15,
          icon: Icons.tune,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'THROW',
          value: 18,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'AVOID_ADSB',
          value: 19,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'GUIDED_NOGPS',
          value: 20,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'SMART_RTL',
          value: 21,
          icon: Icons.home,
          category: FlightModeCategory.auto),
    ];
  }

  /// ArduPilot Rover/Boat：模式序号与固件 custom_mode 一致
  static List<FlightModeItem> getArduPilotRoverModes() {
    return [
      FlightModeItem(
          label: 'MANUAL',
          value: 0,
          icon: Icons.directions_car,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'ACRO',
          value: 1,
          icon: Icons.waves,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'STEERING',
          value: 2,
          icon: Icons.settings_remote,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'HOLD',
          value: 3,
          icon: Icons.pause,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'LOITER',
          value: 5,
          icon: Icons.loop,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'FOLLOW',
          value: 6,
          icon: Icons.follow_the_signs,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'SIMPLE',
          value: 7,
          icon: Icons.touch_app,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'DOCK',
          value: 8,
          icon: Icons.anchor,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'CIRCLE',
          value: 9,
          icon: Icons.rotate_right,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'AUTO',
          value: 10,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'RTL',
          value: 11,
          icon: Icons.home,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'SMART_RTL',
          value: 12,
          icon: Icons.home,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'GUIDED',
          value: 15,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'INITIALIZING',
          value: 16,
          icon: Icons.power_settings_new,
          category: FlightModeCategory.auto),
    ];
  }

  static List<FlightModeItem> getArduPilotHelicopterModes() {
    return [
      FlightModeItem(
          label: 'STABILIZE',
          value: 0,
          icon: Icons.center_focus_strong,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'ACRO',
          value: 1,
          icon: Icons.waves,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'ALT_HOLD',
          value: 2,
          icon: Icons.flight,
          category: FlightModeCategory.manual),
      FlightModeItem(
          label: 'POSHOLD',
          value: 16,
          icon: Icons.flight,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'BRAKE',
          value: 17,
          icon: Icons.flight,
          category: FlightModeCategory.assisted),
      FlightModeItem(
          label: 'AUTO',
          value: 3,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'GUIDED',
          value: 4,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'LOITER',
          value: 5,
          icon: Icons.loop,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'RTL',
          value: 6,
          icon: Icons.home,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'CIRCLE',
          value: 7,
          icon: Icons.rotate_right,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'LAND',
          value: 9,
          icon: Icons.flight_land,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'AUTOTUNE',
          value: 15,
          icon: Icons.tune,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'THROW',
          value: 18,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'AVOID_ADSB',
          value: 19,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'GUIDED_NOGPS',
          value: 20,
          icon: Icons.flight,
          category: FlightModeCategory.auto),
      FlightModeItem(
          label: 'SMART_RTL',
          value: 21,
          icon: Icons.home,
          category: FlightModeCategory.auto),
    ];
  }

  static List<FlightModeItem> getDefaultModes() {
    return getArduPilotPlaneModes();
  }

  @Deprecated('使用 getArduPilotPlaneModes 代替')
  static List<FlightModeItem> getArduPilotModes() {
    return getArduPilotPlaneModes();
  }
}
