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

/// PX4 GPS 页（独立分支）。
///
/// AP 用 `GPS_TYPE` / `SERIALn_PROTOCOL=5`；PX4 用 `GPS_1_CONFIG`
/// （绑定具体串口实例）/ `GPS_1_PROTOCOL` / `SER_GPS1_BAUD`，
/// 融合质量由 `EKF2_GPS_*` 门限控制。
class Px4GpsSettings extends StatelessWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4GpsSettings({super.key, required this.setParameterSync});

  @override
  Widget build(BuildContext context) {
    return Px4SettingsScaffold(
      screenId: FcSettingsScreenId.gps,
      isReady: (p) =>
          px4HasParam(p, 'GPS_1_CONFIG') || px4HasParam(p, 'EKF2_GPS_CHECK'),
      build: (context, params, mavType) {
        final gps1 = px4ParamInt(params, 'GPS_1_CONFIG');
        final gps2 = px4ParamInt(params, 'GPS_2_CONFIG');

        return FcSettingsScrollBody(
          children: [
            FcSettingsInfoBanner(
              message: AppText.ui(
                'PX4 的 GPS 参数直接绑定串口实例（GPS_1_CONFIG = 哪个 SER_* 口），'
                '波特率在 SER_GPS1_BAUD，与 AP 的 SERIALn_PROTOCOL 体系不同。',
              ),
            ),
            const SizedBox(height: AgcSpacing.md),

            // GPS 摘要
            FcSettingsSectionCard(
              title: AppText.tr('GPS 概况', 'GPS overview'),
              icon: Icons.gps_fixed,
              showTitle: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AgcSpacing.md,
                    0,
                    AgcSpacing.md,
                    AgcSpacing.md,
                  ),
                  child: Px4SectionGrid(
                    children: [
                      Px4Section(
                        title: AppText.tr('GPS 1', 'GPS 1'),
                        icon: Icons.gps_fixed,
                        accent: Px4SectionColors.flight,
                        status: gps1 != null && gps1 != 0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Px4InfoRow(
                              label: AppText.tr('串口绑定', 'Serial binding'),
                              value: (gps1 == null || gps1 == 0)
                                  ? AppText.tr('未启用', 'Disabled')
                                  : '$gps1',
                              valueColor: (gps1 == null || gps1 == 0)
                                  ? AgcStatus.warning
                                  : null,
                            ),
                            Px4InfoRow(
                              label: AppText.tr('协议', 'Protocol'),
                              value: px4ParamInt(params, 'GPS_1_PROTOCOL')
                                      ?.toString() ??
                                  '—',
                            ),
                            Px4InfoRow(
                              label: AppText.tr('波特率', 'Baud'),
                              value: px4ParamInt(params, 'SER_GPS1_BAUD')
                                      ?.toString() ??
                                  '—',
                            ),
                          ],
                        ),
                      ),
                      Px4Section(
                        title: AppText.tr('GPS 2', 'GPS 2'),
                        icon: Icons.gps_fixed,
                        accent: Px4SectionColors.flight,
                        status: gps2 != null && gps2 != 0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Px4InfoRow(
                              label: AppText.tr('串口绑定', 'Serial binding'),
                              value: (gps2 == null || gps2 == 0)
                                  ? AppText.tr('未启用', 'Disabled')
                                  : '$gps2',
                            ),
                            Px4InfoRow(
                              label: AppText.tr('波特率', 'Baud'),
                              value: px4ParamInt(params, 'SER_GPS2_BAUD')
                                      ?.toString() ??
                                  '—',
                            ),
                          ],
                        ),
                      ),
                    ],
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
                        title: AppText.tr('GPS 1', 'GPS 1'),
                        icon: Icons.gps_fixed,
                        accent: Px4SectionColors.flight,
                        names: const [
                          'GPS_1_CONFIG',
                          'GPS_1_PROTOCOL',
                          'GPS_1_GNSS',
                          'SER_GPS1_BAUD',
                        ],
                      ),
                      Px4GroupSpec(
                        title: AppText.tr('GPS 2', 'GPS 2'),
                        icon: Icons.gps_fixed,
                        accent: Px4SectionColors.flight,
                        names: const [
                          'GPS_2_CONFIG',
                          'GPS_2_PROTOCOL',
                          'GPS_2_GNSS',
                          'SER_GPS2_BAUD',
                        ],
                      ),
                      Px4GroupSpec(
                        title: AppText.tr('EKF2 GPS 融合门限', 'EKF2 GPS gates'),
                        icon: Icons.filter_alt,
                        accent: Px4SectionColors.mode,
                        names: const [
                          'EKF2_GPS_CHECK',
                          'EKF2_GPS_P_GATE',
                          'EKF2_GPS_V_GATE',
                          'EKF2_GPS_P_NOISE',
                          'EKF2_GPS_V_NOISE',
                          'EKF2_GPS_DELAY',
                          'EKF2_GPS_CTRL',
                        ],
                      ),
                      Px4GroupSpec(
                        title: AppText.tr('辅助速度/位置源', 'Aux velocity / position'),
                        icon: Icons.assistant_direction,
                        accent: Px4SectionColors.power,
                        names: const [
                          'EKF2_AID_MASK',
                          'EKF2_HGT_REF',
                          'EKF2_RNG_CTRL',
                          'EKF2_EV_CTRL',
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
