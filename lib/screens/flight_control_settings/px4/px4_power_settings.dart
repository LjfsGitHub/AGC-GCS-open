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

/// PX4 电源页（独立分支）。
///
/// AP 用 `BATT_MONITOR` / `BATT_VOLT_PIN` / `BATT_CAPACITY`；
/// PX4 用 `BAT1_SOURCE` / `BAT1_V_DIV` / `BAT1_A_PER_V`，电量以
/// `BAT1_V_EMPTY` / `BAT1_V_CHARGED` 表达。
class Px4PowerSettings extends StatelessWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4PowerSettings({super.key, required this.setParameterSync});

  @override
  Widget build(BuildContext context) {
    return Px4SettingsScaffold(
      screenId: FcSettingsScreenId.power,
      isReady: (p) =>
          px4HasParam(p, 'BAT1_N_CELLS') || px4HasParam(p, 'BAT1_SOURCE'),
      build: (context, params, mavType) {
        final cells = px4ParamInt(params, 'BAT1_N_CELLS');
        final source = px4ParamInt(params, 'BAT1_SOURCE');

        return FcSettingsScrollBody(
          children: [
            FcSettingsInfoBanner(
              message: AppText.ui(
                'PX4 的电池参数前缀是 BAT1_ / BAT2_（不是 AP 的 BATT_）。'
                '电压标定靠 BAT1_V_DIV，电流标定靠 BAT1_A_PER_V。',
              ),
            ),
            const SizedBox(height: AgcSpacing.md),

            // 电池摘要
            FcSettingsSectionCard(
              title: AppText.tr('电池概况', 'Battery overview'),
              icon: Icons.battery_charging_full,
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
                        title: AppText.tr('电池 1', 'Battery 1'),
                        icon: Icons.battery_5_bar,
                        accent: Px4SectionColors.power,
                        status: source != null && source != 0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Px4InfoRow(
                              label: AppText.tr('数据源', 'Source'),
                              value: (source == null || source == 0)
                                  ? AppText.tr('禁用', 'Disabled')
                                  : '$source',
                            ),
                            Px4InfoRow(
                              label: AppText.tr('串数', 'Cells'),
                              value: (cells == null || cells == 0)
                                  ? AppText.tr('未设置', 'Not set')
                                  : '$cells',
                              valueColor: (cells == null || cells == 0)
                                  ? AgcStatus.warning
                                  : null,
                            ),
                            Px4InfoRow(
                              label: AppText.tr('电压系数', 'V divider'),
                              value: params['BAT1_V_DIV']?.toString() ?? '—',
                            ),
                          ],
                        ),
                      ),
                      Px4Section(
                        title: AppText.tr('电池 2', 'Battery 2'),
                        icon: Icons.battery_3_bar,
                        accent: Px4SectionColors.power,
                        status: (px4ParamInt(params, 'BAT2_SOURCE') ?? 0) != 0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Px4InfoRow(
                              label: AppText.tr('数据源', 'Source'),
                              value: px4ParamInt(params, 'BAT2_SOURCE')
                                      ?.toString() ??
                                  '—',
                            ),
                            Px4InfoRow(
                              label: AppText.tr('串数', 'Cells'),
                              value: px4ParamInt(params, 'BAT2_N_CELLS')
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
                        title: AppText.tr('电池 1', 'Battery 1'),
                        icon: Icons.battery_5_bar,
                        accent: Px4SectionColors.power,
                        names: const [
                          'BAT1_SOURCE',
                          'BAT1_N_CELLS',
                          'BAT1_V_DIV',
                          'BAT1_A_PER_V',
                          'BAT1_V_CHARGED',
                          'BAT1_V_EMPTY',
                          'BAT1_V_LOAD_DROP',
                          'BAT1_R_INTERNAL',
                          'BAT1_CAPACITY',
                        ],
                      ),
                      Px4GroupSpec(
                        title: AppText.tr('电池 2', 'Battery 2'),
                        icon: Icons.battery_3_bar,
                        accent: Px4SectionColors.power,
                        names: const [
                          'BAT2_SOURCE',
                          'BAT2_N_CELLS',
                          'BAT2_V_DIV',
                          'BAT2_A_PER_V',
                          'BAT2_V_CHARGED',
                          'BAT2_V_EMPTY',
                          'BAT2_CAPACITY',
                        ],
                      ),
                      Px4GroupSpec(
                        title: AppText.tr('低电量保护', 'Low battery action'),
                        icon: Icons.battery_alert,
                        accent: Px4SectionColors.alert,
                        names: const ['COM_LOW_BAT_ACT', 'COM_BAT_ACT_T'],
                      ),
                      Px4GroupSpec(
                        title: AppText.tr('电压/电流校准', 'V/I calibration'),
                        icon: Icons.speed,
                        accent: Px4SectionColors.alert,
                        names: const [
                          'BAT1_V_OFFSET',
                          'BAT1_I_OFFSET',
                          'BAT1_I_CHANNEL',
                          'BAT1_V_CHANNEL',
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
