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

/// PX4 PID / 控制参数页（独立分支）。
///
/// AP 固定翼用 `PTCH2SRV_P` / `RLL2SRV_P`；PX4 用 `FW_RR_*` / `FW_PR_*` /
/// `FW_YR_*` + `FW_R_TC`/`FW_P_TC`。
/// AP 多旋翼用 `ATC_RAT_RLL_P`；PX4 用 `MC_ROLLRATE_P` + `MC_ROLL_P` 双环。
class Px4PidSettings extends StatelessWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4PidSettings({super.key, required this.setParameterSync});

  @override
  Widget build(BuildContext context) {
    return Px4SettingsScaffold(
      screenId: FcSettingsScreenId.pid,
      isReady: (p) =>
          px4HasParam(p, 'MC_ROLL_P') ||
          px4HasParam(p, 'FW_PR_P') ||
          px4HasParam(p, 'MC_ROLLRATE_P'),
      build: (context, params, mavType) {
        // MAV_TYPE 1 = 固定翼
        final isFixedWing = mavType == 1;
        final groups = isFixedWing
            ? _fixedWingGroups()
            : _multiRotorGroups();

        return FcSettingsScrollBody(
          children: [
            FcSettingsInfoBanner(
              message: isFixedWing
                  ? AppText.ui(
                      '固定翼为角速率环 + 时间常数结构：FW_RR_*（滚转速率）、'
                      'FW_PR_*（俯仰速率）、FW_YR_*（偏航速率）、FW_R_TC/FW_P_TC。',
                    )
                  : AppText.ui(
                      '多旋翼为双环结构：MC_ROLL/PITCH/YAW 为角度环，'
                      'MC_ROLLRATE/PITCHRATE/YAWRATE 为角速率环；MPC_* 为位置环。',
                    ),
            ),
            const SizedBox(height: AgcSpacing.md),
            Px4SectionList(
              groups: groups,
              parameters: params,
              mavType: mavType,
              autopilotType: kPx4Autopilot,
              setParameterSync: setParameterSync,
            ),
          ],
        );
      },
    );
  }

  List<Px4GroupSpec> _fixedWingGroups() => [
        Px4GroupSpec(
          title: AppText.tr('滚转速率环', 'Roll rate loop'),
          icon: Icons.rotate_right,
          accent: Px4SectionColors.sensor,
          names: const ['FW_RR_P', 'FW_RR_I', 'FW_RR_D', 'FW_RR_FF', 'FW_R_TC'],
        ),
        Px4GroupSpec(
          title: AppText.tr('俯仰速率环', 'Pitch rate loop'),
          icon: Icons.swap_vert,
          accent: Px4SectionColors.sensor,
          names: const ['FW_PR_P', 'FW_PR_I', 'FW_PR_D', 'FW_PR_FF', 'FW_P_TC'],
        ),
        Px4GroupSpec(
          title: AppText.tr('偏航速率环', 'Yaw rate loop'),
          icon: Icons.rotate_left,
          accent: Px4SectionColors.mode,
          names: const ['FW_YR_P', 'FW_YR_I', 'FW_YR_D', 'FW_YR_FF'],
        ),
        Px4GroupSpec(
          title: AppText.tr('空速与爬升', 'Airspeed / climb'),
          icon: Icons.air,
          accent: Px4SectionColors.power,
          names: const [
            'FW_AIRSPD_MIN',
            'FW_AIRSPD_TRIM',
            'FW_AIRSPD_MAX',
            'FW_T_CLMB_MAX',
            'FW_T_SINK_MAX',
            'FW_T_SINK_MIN',
          ],
        ),
        Px4GroupSpec(
          title: AppText.tr('姿态限制', 'Attitude limits'),
          icon: Icons.straighten,
          accent: Px4SectionColors.alert,
          names: const [
            'FW_R_LIM',
            'FW_P_LIM_MIN',
            'FW_P_LIM_MAX',
            'FW_MAN_R_MAX',
          ],
        ),
      ];

  List<Px4GroupSpec> _multiRotorGroups() => [
        Px4GroupSpec(
          title: AppText.tr('姿态环（角度）', 'Attitude loop'),
          icon: Icons.threed_rotation,
          accent: Px4SectionColors.flight,
          names: const [
            'MC_ROLL_P',
            'MC_PITCH_P',
            'MC_YAW_P',
            'MC_YAW_WEIGHT',
            'MC_AIRMODE',
          ],
        ),
        Px4GroupSpec(
          title: AppText.tr('滚转速率环', 'Roll rate loop'),
          icon: Icons.rotate_right,
          accent: Px4SectionColors.sensor,
          names: const [
            'MC_ROLLRATE_P',
            'MC_ROLLRATE_I',
            'MC_ROLLRATE_D',
            'MC_ROLLRATE_K',
          ],
        ),
        Px4GroupSpec(
          title: AppText.tr('俯仰速率环', 'Pitch rate loop'),
          icon: Icons.swap_vert,
          accent: Px4SectionColors.sensor,
          names: const [
            'MC_PITCHRATE_P',
            'MC_PITCHRATE_I',
            'MC_PITCHRATE_D',
            'MC_PITCHRATE_K',
          ],
        ),
        Px4GroupSpec(
          title: AppText.tr('偏航速率环', 'Yaw rate loop'),
          icon: Icons.rotate_left,
          accent: Px4SectionColors.mode,
          names: const [
            'MC_YAWRATE_P',
            'MC_YAWRATE_I',
            'MC_YAWRATE_D',
            'MC_YAWRATE_K',
          ],
        ),
        Px4GroupSpec(
          title: AppText.tr('位置环', 'Position loop'),
          icon: Icons.my_location,
          accent: Px4SectionColors.flight,
          names: const [
            'MPC_XY_P',
            'MPC_XY_VEL_P',
            'MPC_XY_VEL_I',
            'MPC_XY_VEL_D',
            'MPC_Z_P',
            'MPC_Z_VEL_P',
            'MPC_Z_VEL_I',
            'MPC_Z_VEL_D',
          ],
        ),
        Px4GroupSpec(
          title: AppText.tr('机体响应', 'Vehicle response'),
          icon: Icons.tune,
          accent: Px4SectionColors.power,
          names: const [
            'MPC_XY_VEL_ALL',
            'MPC_Z_VEL_ALL',
            'SYS_VEHICLE_RESP',
          ],
        ),
      ];
}
