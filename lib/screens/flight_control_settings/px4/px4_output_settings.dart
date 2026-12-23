import 'package:flutter/material.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../theme/agc_tokens.dart';
import '../../../utils/app_text.dart';
import '../../../widgets/fc_settings/fc_settings_ui_kit.dart'
    show FcSettingsScrollBody;
import '../../../widgets/flight_control/fc_settings_ui.dart';
import 'px4_fc_param_helpers.dart';
import 'px4_param_tile.dart';
import 'px4_section.dart';
import 'px4_section_colors.dart';
import 'px4_settings_scaffold.dart';

/// PX4 输出页（独立分支）。
///
/// AP 用 `SERVO1_FUNCTION..SERVO16_FUNCTION` + `MOT_PWM_TYPE`；
/// PX4 用 `PWM_MAIN_*` / `PWM_AUX_*` 两组独立输出 + `DSHOT_CONFIG`。
/// 视觉对齐 AP：顶部提示条 + 多栏子分区卡片。
class Px4OutputSettings extends StatelessWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4OutputSettings({super.key, required this.setParameterSync});

  @override
  Widget build(BuildContext context) {
    return Px4SettingsScaffold(
      screenId: FcSettingsScreenId.output,
      isReady: (p) =>
          px4HasParam(p, 'PWM_MAIN_MIN') || px4HasParam(p, 'PWM_AUX_MIN'),
      build: (context, params, mavType) {
        final groups = <_GroupSpec>[
          _GroupSpec(
            title: AppText.tr('MAIN 输出', 'MAIN outputs'),
            icon: Icons.output,
            accent: Px4SectionColors.sensor,
            names: const [
              'PWM_MAIN_MIN',
              'PWM_MAIN_MAX',
              'PWM_MAIN_DIS',
              'PWM_MAIN_FAIL',
              'PWM_MAIN_RATE',
            ],
          ),
          _GroupSpec(
            title: AppText.tr('AUX 输出', 'AUX outputs'),
            icon: Icons.output,
            accent: Px4SectionColors.sensor,
            names: const [
              'PWM_AUX_MIN',
              'PWM_AUX_MAX',
              'PWM_AUX_DIS',
              'PWM_AUX_FAIL',
              'PWM_AUX_RATE',
              'PWM_AUX_TIM0',
            ],
          ),
          _GroupSpec(
            title: AppText.tr('DSHOT 与 IO 板', 'DSHOT / IO board'),
            icon: Icons.settings_input_component,
            accent: Px4SectionColors.power,
            names: const [
              'DSHOT_CONFIG',
              'DSHOT_TEL_CFG',
              'SYS_USE_IO',
              'MOT_PWM_TYPE',
            ],
          ),
          _GroupSpec(
            title: AppText.tr('电机测试', 'Motor test'),
            icon: Icons.engineering,
            accent: Px4SectionColors.alert,
            names: const ['COM_MOT_TEST_EN', 'COM_MOT_COUNT'],
          ),
        ];

        return FcSettingsScrollBody(
          children: [
            FcSettingsInfoBanner(
              message: AppText.ui(
                'PX4 把输出分成 MAIN 与 AUX 两组，与 ArduPilot 的 SERVOn_FUNCTION '
                '编号体系不同。若本机无 IO 板（SYS_USE_IO=0），MAIN 组可能不生效。',
              ),
            ),
            const SizedBox(height: AgcSpacing.md),
            Px4SectionGrid(
              children: [
                for (final g in groups)
                  if (g.visibleIn(params))
                    Px4Section(
                      title: g.title,
                      icon: g.icon,
                      accent: g.accent,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final n in g.names)
                            Px4ParamTile(
                              paramName: n,
                              parameters: params,
                              mavType: mavType,
                              autopilotType: kPx4Autopilot,
                              setParameterSync: setParameterSync,
                            ),
                        ],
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

/// 分组描述（输出页局部使用）。
class _GroupSpec {
  final String title;
  final IconData icon;
  final Color accent;
  final List<String> names;

  const _GroupSpec({
    required this.title,
    required this.icon,
    required this.accent,
    required this.names,
  });

  bool visibleIn(Map<String, dynamic> params) =>
      names.any((n) => px4HasParam(params, n));
}
