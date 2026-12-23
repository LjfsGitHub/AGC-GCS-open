import 'package:flutter/material.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../theme/agc_tokens.dart';
import '../../../utils/app_text.dart';
import '../../../widgets/fc_settings/fc_settings_ui_kit.dart'
    show FcSettingsScrollBody;
import '../../../widgets/flight_control/fc_settings_ui.dart';
import 'px4_fc_param_helpers.dart';
import 'px4_section.dart';
import 'px4_section_colors.dart';
import 'px4_settings_scaffold.dart';

/// PX4 DroneCAN 页（独立分支）。
///
/// AP 用 `CAN_P1_DRIVER` / `CAN_D1_PROTOCOL` / `CAN_P1_BITRATE`；
/// PX4 用 `UAVCAN_ENABLE` 单开关 + `UAVCAN_*` 子项。
class Px4DroneCanSettings extends StatelessWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4DroneCanSettings({super.key, required this.setParameterSync});

  @override
  Widget build(BuildContext context) {
    return Px4SettingsScaffold(
      screenId: FcSettingsScreenId.droneCan,
      isReady: (p) => px4HasParam(p, 'UAVCAN_ENABLE'),
      build: (context, params, mavType) {
        final enable = px4ParamInt(params, 'UAVCAN_ENABLE') ?? 0;
        final enabled = enable != 0;

        return FcSettingsScrollBody(
          children: [
            FcSettingsInfoBanner(
              message: enabled
                  ? AppText.ui('DroneCAN 已启用（UAVCAN_ENABLE = $enable）。')
                  : AppText.ui('DroneCAN 当前未启用（UAVCAN_ENABLE = 0）。'),
              icon: enabled ? Icons.check_circle_outline : Icons.info_outline,
            ),
            const SizedBox(height: AgcSpacing.md),

            // 概况
            FcSettingsSectionCard(
              title: AppText.tr('总线概况', 'Bus overview'),
              icon: Icons.hub,
              showTitle: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AgcSpacing.md,
                    0,
                    AgcSpacing.md,
                    AgcSpacing.md,
                  ),
                  child: Px4Section(
                    title: AppText.tr('DroneCAN 状态', 'DroneCAN status'),
                    icon: Icons.hub,
                    accent: Px4SectionColors.mode,
                    status: enabled,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Px4InfoRow(
                          label: 'UAVCAN_ENABLE',
                          value: enabled
                              ? AppText.tr('已启用', 'Enabled')
                              : AppText.tr('已禁用', 'Disabled'),
                          valueColor: enabled ? AgcStatus.success : null,
                        ),
                        Px4InfoRow(
                          label: AppText.tr('波特率', 'Bitrate'),
                          value: px4ParamInt(params, 'UAVCAN_BITRATE')
                                  ?.toString() ??
                              '—',
                        ),
                        Px4InfoRow(
                          label: AppText.tr('节点 ID', 'Node ID'),
                          value: px4ParamInt(params, 'UAVCAN_NODE_ID')
                                  ?.toString() ??
                              '—',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // 参数编辑
            FcSettingsSectionCard(
              title: AppText.tr('参数编辑', 'Editable parameters'),
              icon: Icons.edit_note,
              showTitle: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AgcSpacing.md,
                    0,
                    AgcSpacing.md,
                    AgcSpacing.md,
                  ),
                  child: Px4SectionList(
                    groups: [
                      Px4GroupSpec(
                        title: AppText.tr('开关与速率', 'Enable / bitrate'),
                        icon: Icons.tune,
                        accent: Px4SectionColors.sensor,
                        names: const [
                          'UAVCAN_ENABLE',
                          'UAVCAN_BITRATE',
                          'UAVCAN_NODE_ID',
                          'CANNODE_TERM',
                        ],
                      ),
                      Px4GroupSpec(
                        title: AppText.tr('电调（ESC）', 'ESC over DroneCAN'),
                        icon: Icons.electric_bolt,
                        accent: Px4SectionColors.alert,
                        names: const [
                          'UAVCAN_ESC_IDLT',
                          'UAVCAN_ESC_RT',
                          'UAVCAN_ECU_ACT',
                        ],
                      ),
                      Px4GroupSpec(
                        title: AppText.tr('传感器订阅', 'Sensor subscriptions'),
                        icon: Icons.hub,
                        accent: Px4SectionColors.mode,
                        names: const [
                          'UAVCAN_SUB_IMU',
                          'UAVCAN_SUB_MAG',
                          'UAVCAN_SUB_BARO',
                          'UAVCAN_SUB_GPS',
                          'UAVCAN_SUB_BAT',
                          'UAVCAN_SUB_ASPD',
                          'UAVCAN_SUB_FLOW',
                          'UAVCAN_SUB_RNG',
                          'UAVCAN_PUB_ARM',
                          'UAVCAN_PUB_MBD',
                          'UAVCAN_PUB_RAW_CMD',
                        ],
                      ),
                      Px4GroupSpec(
                        title: AppText.tr('FD 与通道', 'FD mode / channels'),
                        icon: Icons.settings_ethernet,
                        accent: Px4SectionColors.power,
                        names: const [
                          'UAVCAN_FD_MODE',
                          'UAVCAN_RX_QUEUE',
                          'UAVCAN_TIMER_OVERRIDE',
                        ],
                      ),
                    ],
                    parameters: params,
                    mavType: mavType,
                    autopilotType: kPx4Autopilot,
                    setParameterSync: setParameterSync,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
