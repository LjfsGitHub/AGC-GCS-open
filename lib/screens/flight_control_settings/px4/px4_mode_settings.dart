import 'package:flutter/material.dart';
import '../../../firmware/px4/px4_flight_mode_codec.dart';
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

/// PX4 飞行模式页（独立分支）。
///
/// AP 用 `FLTMODE1~6`（AP 专属模式码）+ `FLTMODE_CH`；
/// PX4 用 `COM_FLTMODE1~6` + `RC_MAP_FLTMODE`，模式码体系完全不同。
/// 视觉：六个模式槽做成彩色磁贴 + 下方通道映射子分区。
class Px4ModeSettings extends StatelessWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4ModeSettings({super.key, required this.setParameterSync});

  @override
  Widget build(BuildContext context) {
    return Px4SettingsScaffold(
      screenId: FcSettingsScreenId.mode,
      isReady: (p) => px4HasParam(p, 'COM_FLTMODE1'),
      build: (context, params, mavType) {
        final scheme = Theme.of(context).colorScheme;

        return FcSettingsScrollBody(
          children: [
            FcSettingsInfoBanner(
              message: AppText.ui(
                'PX4 的六个模式槽位由遥控器开关通道触发，切换点由 '
                'COM_FLTMODE1~6 与 RC_MAP_FLTMODE 共同决定。',
              ),
            ),
            const SizedBox(height: AgcSpacing.md),

            // 六个模式槽磁贴
            FcSettingsSectionCard(
              title: AppText.tr('模式槽位', 'Mode slots'),
              icon: Icons.flight,
              showTitle: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AgcSpacing.md,
                    0,
                    AgcSpacing.md,
                    AgcSpacing.md,
                  ),
                  child: Wrap(
                    spacing: AgcSpacing.sm,
                    runSpacing: AgcSpacing.sm,
                    children: [
                      for (int i = 1; i <= 6; i++)
                        if (px4HasParam(params, 'COM_FLTMODE$i'))
                          _ModeSlotTile(
                            index: i,
                            value: px4ParamInt(params, 'COM_FLTMODE$i') ?? 0,
                          ),
                    ],
                  ),
                ),
              ],
            ),

            // 参数编辑（槽位值 + 通道映射）
            FcSettingsSectionCard(
              title: AppText.tr('参数编辑', 'Editable parameters'),
              icon: Icons.edit_note,
              showTitle: true,
              children: [
                Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding:
                        const EdgeInsets.symmetric(horizontal: AgcSpacing.md),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      AgcSpacing.md,
                      0,
                      AgcSpacing.md,
                      AgcSpacing.sm,
                    ),
                    title: Text(
                      AppText.tr('展开模式与通道参数', 'Show mode & channel params'),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: AgcType.body,
                      ),
                    ),
                    children: [
                      for (int i = 1; i <= 6; i++)
                        if (px4HasParam(params, 'COM_FLTMODE$i'))
                          Px4ParamTile(
                            paramName: 'COM_FLTMODE$i',
                            parameters: params,
                            mavType: mavType,
                            autopilotType: kPx4Autopilot,
                            setParameterSync: setParameterSync,
                          ),
                      const SizedBox(height: AgcSpacing.sm),
                      Px4SectionList(
                        groups: [
                          Px4GroupSpec(
                            title: AppText.tr('遥控通道映射', 'RC mapping'),
                            icon: Icons.settings_remote,
                            accent: Px4SectionColors.rc,
                            names: const [
                              'RC_MAP_FLTMODE',
                              'RC_MAP_ROLL',
                              'RC_MAP_PITCH',
                              'RC_MAP_THROTTLE',
                              'RC_MAP_YAW',
                              'RC_MAP_AUX1',
                              'RC_MAP_AUX2',
                              'RC_MAP_PARAM1',
                              'RC_MAP_PARAM2',
                            ],
                          ),
                        ],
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

/// 单个模式槽磁贴：槽号 + 模式名 + 原始值。
class _ModeSlotTile extends StatelessWidget {
  final int index;
  final int value;

  const _ModeSlotTile({required this.index, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = px4ModeLabel(value);
    final active = value != 0;
    final accent = active ? Px4SectionColors.mode : scheme.onSurfaceVariant;

    return Container(
      width: 132,
      padding: const EdgeInsets.all(AgcSpacing.sm),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: active ? 0.10 : 0.05),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: accent.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppText.tr('槽位 $index', 'Slot $index'),
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.caption),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: active ? scheme.onSurface : scheme.onSurfaceVariant,
              fontSize: AgcType.body,
              fontWeight: AgcType.semibold,
            ),
          ),
          Text(
            '=$value',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AgcType.caption - 1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// 模式码 → 显示名；未知返回原始码。
String px4ModeLabel(int value) {
  if (value == 0) return AppText.tr('未使用', 'Unused');
  return Px4FlightModeCodec.labelForCustomMode(value) ?? '#$value';
}
