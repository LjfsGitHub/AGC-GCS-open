import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/inav_adv_tuning_strings.dart';
import '../../../providers/inav/advanced_tuning_provider.dart';
import '../../../services/msp/msp_settings_models.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../config/app_theme.dart';
import '../../../theme/agc_tokens.dart';

class InavAdvancedTuningPage extends StatefulWidget {
  /// 进页后是否自动拉一次全量 setting。
  ///
  /// 正常路由下必须是 true（官方 `advanced_tuning.js:20-27` 进页即链式加载）。
  /// 只有测试或独立窗口（已经用 `debugSeed` 灌好数据、不想再打真机往返）才置 false。
  final bool autoLoad;

  const InavAdvancedTuningPage({super.key, this.autoLoad = true});

  @override
  State<InavAdvancedTuningPage> createState() => _InavAdvancedTuningPageState();
}

class _InavAdvancedTuningPageState extends State<InavAdvancedTuningPage> {
  @override
  void initState() {
    super.initState();
    if (!widget.autoLoad) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<InavAdvancedTuningProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<InavAdvancedTuningProvider>(
      builder: (context, p, _) {
        // 官方 `advanced_tuning.js:56-70`：固定翼只露 `.airplaneTuningTitle`、
        // 多旋翼只露 `.multirotorTuningTitle`、平台未知时两个都不露
        // （标题直接拼在 tab_title 里，`advanced_tuning.html:3`）。
        final titleSuffix = p.isAirplane
            ? InavAdvTuningStrings.get(context, 'inavAdvTuningTitleSuffixFw')
            : (p.isMultirotor
                ? InavAdvTuningStrings.get(
                    context, 'inavAdvTuningTitleSuffixMr')
                : '');

        return InavWebPage(
          title: InavAdvTuningStrings.get(context, 'inavAdvTuningTitle') +
              titleSuffix,
          actions: [
            InavWebOutlinedButton(
              label: p.isLoading
                  ? InavAdvTuningStrings.get(
                      context, 'inavAdvTuningRefreshBusy')
                  : InavAdvTuningStrings.get(context, 'inavAdvTuningRefresh'),
              icon: Icons.refresh,
              onPressed: p.isLoading || p.isSaving ? null : () => p.load(),
            ),
          ],
          bottomBar: _BottomSaveBar(
            canSave: !p.isLoading && !p.isSaving,
            saving: p.isSaving,
            onSave: () => p.saveAndReboot(),
          ),
          bottomBarInScroll: true,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (p.error != null) ...[
                  InavWebWarning(text: p.error!),
                  const SizedBox(height: 8),
                ],
                // 官方固定翼 / 多旋翼两块没有分节标题——平台名直接拼在
                // tab_title 上（`advanced_tuning.html:3`），页内只有通用块
                // 带一条 `tab_subtitle`（`:399`）。
                if (p.showAirplaneTuning) ...[
                  _TwoColumn(
                    left: _AirplaneLeft(p: p),
                    right: _AirplaneRight(p: p),
                  ),
                  const SizedBox(height: 8),
                ],
                if (p.showMultirotorTuning) ...[
                  _TwoColumn(
                    left: _MultirotorLeft(p: p),
                    right: _MultirotorRight(p: p),
                  ),
                  const SizedBox(height: 8),
                ],
                _InavTabSubTitle(
                  text: InavAdvTuningStrings.get(
                      context, 'inavAdvTuningSubtitleGenericSettings'),
                ),
                const SizedBox(height: 4),
                _TwoColumn(
                  left: _CommonLeft(p: p),
                  right: _CommonRight(p: p),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 官方 `div.tab_subtitle`（`src/css/main.css:1279-1286`）：1.5em 细体、
/// 25px 行高、底部 1px `#37a8db`、下间距 8。
class _InavTabSubTitle extends StatelessWidget {
  final String text;
  const _InavTabSubTitle({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      alignment: Alignment.centerLeft,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFF37A8DB))),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: InavWebColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w300,
          height: 1,
        ),
      ),
    );
  }
}

class _TwoColumn extends StatelessWidget {
  final Widget left;
  final Widget right;
  const _TwoColumn({required this.left, required this.right});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final twoCol = InavLayout.fitsTwoColumn(context, c.maxWidth);
        if (!twoCol) {
          return Column(
            children: [
              left,
              const SizedBox(height: 8),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 14),
            Expanded(child: right),
          ],
        );
      },
    );
  }
}

// --- Airplane blocks ---
class _AirplaneLeft extends StatelessWidget {
  final InavAdvancedTuningProvider p;
  const _AirplaneLeft({required this.p});

  @override
  Widget build(BuildContext context) {
    String s(String key) => InavAdvTuningStrings.get(context, key);
    return Column(
      children: [
        InavWebSection(
          title: s('inavAdvTuningSectionLaunch'),
          child: Column(
            children: [
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_idle_thr',
                  label: s('inavAdvTuningLaunchIdleThr'),
                  unit: 'uS',
                  warn: p.idleThrottleRequiredWarning),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_idle_motor_delay',
                  label: s('inavAdvTuningLaunchIdleDelay'),
                  unit: 'ms'),
              _LookupRow(
                  p: p,
                  name: 'nav_fw_launch_wiggle_to_wake_idle',
                  label: s('inavAdvTuningWiggleWakeIdle')),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_max_angle',
                  label: s('inavAdvTuningLaunchMaxAngle'),
                  unit: '°'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_motor_delay',
                  label: s('inavAdvTuningLaunchMotorDelay'),
                  unit: 'ms'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_min_time',
                  label: s('inavAdvTuningLaunchMinTime'),
                  unit: 'ms'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_spinup_time',
                  label: s('inavAdvTuningLaunchSpinupTime'),
                  unit: 'ms'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_thr',
                  label: s('inavAdvTuningLaunchThr'),
                  unit: 'uS'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_climb_angle',
                  label: s('inavAdvTuningLaunchClimbAngle'),
                  unit: '°'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_timeout',
                  label: s('inavAdvTuningLaunchTimeout'),
                  unit: 'ms'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_max_altitude',
                  label: s('inavAdvTuningLaunchMaxAltitude'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_launch_end_time',
                  label: s('inavAdvTuningLaunchEndTime'),
                  unit: 'ms'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InavWebSection(
          title: s('inavAdvTuningSectionFixedWingLanding'),
          child: Column(
            children: [
              _NumberRow(
                  p: p,
                  name: 'nav_fw_land_approach_length',
                  label: s('inavAdvTuningFwLandApproachLength'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_land_final_approach_pitch2throttle_mod',
                  label: s('inavAdvTuningFwLandFinalApproachPitch2throttle'),
                  unit: '%'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_land_glide_alt',
                  label: s('inavAdvTuningFwLandGlideAlt'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_land_flare_alt',
                  label: s('inavAdvTuningFwLandFlareAlt'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_land_glide_pitch',
                  label: s('inavAdvTuningFwLandGlidePitch'),
                  unit: '°'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_land_flare_pitch',
                  label: s('inavAdvTuningFwLandFlarePitch'),
                  unit: '°'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_land_max_tailwind',
                  label: s('inavAdvTuningFwLandMaxTailwind'),
                  unit: 'cm/s'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InavWebSection(
          title: s('inavAdvTuningSectionPower'),
          child: Column(
            children: [
              _NumberRow(
                  p: p,
                  name: 'idle_power',
                  label: s('inavAdvTuningIdlePower'),
                  unit: 'cW'),
              _NumberRow(
                  p: p,
                  name: 'cruise_power',
                  label: s('inavAdvTuningCruisePower'),
                  unit: 'cW'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_cruise_speed',
                  label: s('inavAdvTuningCruiseSpeed'),
                  unit: 'cm/s'),
              _NumberRow(
                  p: p,
                  name: 'rth_energy_margin',
                  label: s('inavAdvTuningRthEnergyMargin'),
                  unit: '%'),
            ],
          ),
        ),
      ],
    );
  }
}

class _AirplaneRight extends StatelessWidget {
  final InavAdvancedTuningProvider p;
  const _AirplaneRight({required this.p});

  @override
  Widget build(BuildContext context) {
    String s(String key) => InavAdvTuningStrings.get(context, key);
    return InavWebSection(
      title: s('inavAdvTuningSectionFixedWingNav'),
      child: Column(
        children: [
          _NumberRow(
              p: p,
              name: 'nav_fw_min_thr',
              label: s('inavAdvTuningMinThrottle'),
              unit: 'uS'),
          _NumberRow(
              p: p,
              name: 'nav_fw_max_thr',
              label: s('inavAdvTuningMaxThrottle'),
              unit: 'uS'),
          _NumberRow(
              p: p,
              name: 'nav_fw_cruise_thr',
              label: s('inavAdvTuningCruiseThrottle'),
              unit: 'uS'),
          _BoolRow(
              p: p,
              name: 'nav_fw_allow_manual_thr_increase',
              label: s('inavAdvTuningAllowManualThrIncrease')),
          _NumberRow(
              p: p,
              name: 'fw_min_throttle_down_pitch',
              label: s('inavAdvTuningMinThrottleDownPitch'),
              unit: 'deci°'),
          _NumberRow(
              p: p,
              name: 'nav_fw_pitch2thr',
              label: s('inavAdvTuningPitchToThrottle'),
              unit: 'uS'),
          _NumberRow(
              p: p,
              name: 'nav_fw_pitch2thr_smoothing',
              label: s('inavAdvTuningPitch2thrSmoothing'),
              unit: ''),
          _NumberRow(
              p: p,
              name: 'nav_fw_pitch2thr_threshold',
              label: s('inavAdvTuningPitch2thrThreshold'),
              unit: 'deci°'),
          _NumberRow(
              p: p,
              name: 'nav_fw_bank_angle',
              label: s('inavAdvTuningMaxBankAngle'),
              unit: '°'),
          _NumberRow(
              p: p,
              name: 'nav_fw_manual_climb_rate',
              label: s('inavAdvTuningNavManualClimbRate'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_fw_climb_angle',
              label: s('inavAdvTuningMaxClimbAngle'),
              unit: '°'),
          _NumberRow(
              p: p,
              name: 'nav_fw_dive_angle',
              label: s('inavAdvTuningMaxDiveAngle'),
              unit: '°'),
          _NumberRow(
              p: p,
              name: 'nav_cruise_yaw_rate',
              label: s('inavAdvTuningCruiseYawRate'),
              unit: ''),
          _NumberRow(
              p: p,
              name: 'nav_fw_loiter_radius',
              label: s('inavAdvTuningLoiterRadius'),
              unit: 'cm'),
          _LookupRow(
              p: p,
              name: 'fw_loiter_direction',
              label: s('inavAdvTuningLoiterDirection')),
          _NumberRow(
              p: p,
              name: 'nav_fw_control_smoothness',
              label: s('inavAdvTuningControlSmoothness'),
              unit: ''),
          _BoolRow(
              p: p,
              name: 'nav_fw_soaring_motor_stop',
              label: s('inavAdvTuningSoaringMotorStop')),
          _NumberRow(
              p: p,
              name: 'nav_fw_soaring_pitch_deadband',
              label: s('inavAdvTuningSoaringPitchDeadband'),
              unit: '°'),
          _NumberRow(
              p: p,
              name: 'nav_fw_alt_control_response',
              label: s('inavAdvTuningAltControlResponse'),
              unit: '°'),
        ],
      ),
    );
  }
}

// --- Multirotor blocks ---
class _MultirotorLeft extends StatelessWidget {
  final InavAdvancedTuningProvider p;
  const _MultirotorLeft({required this.p});

  @override
  Widget build(BuildContext context) {
    String s(String key) => InavAdvTuningStrings.get(context, key);
    return InavWebSection(
      title: s('inavAdvTuningSectionMultiRotorNav'),
      child: Column(
        children: [
          _LookupRow(
              p: p,
              name: 'nav_user_control_mode',
              label: s('inavAdvTuningUserControlMode')),
          _NumberRow(
              p: p,
              name: 'nav_auto_speed',
              label: s('inavAdvTuningDefaultAutoSpeed'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_max_auto_speed',
              label: s('inavAdvTuningMaxAutoSpeed'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_manual_speed',
              label: s('inavAdvTuningMaxManualSpeed'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_mc_auto_climb_rate',
              label: s('inavAdvTuningNavAutoClimbRate'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_mc_manual_climb_rate',
              label: s('inavAdvTuningNavManualClimbRate'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_mc_bank_angle',
              label: s('inavAdvTuningMaxBankAngle'),
              unit: '°'),
          _LookupRow(
              p: p,
              name: 'nav_mc_althold_throttle',
              label: s('inavAdvTuningAltholdThrottle')),
          _NumberRow(
              p: p,
              name: 'nav_mc_hover_thr',
              label: s('inavAdvTuningHoverThrottle'),
              unit: 'uS'),
          _BoolRow(
              p: p,
              name: 'nav_mc_wp_slowdown',
              label: s('inavAdvTuningWpSlowdown')),
        ],
      ),
    );
  }
}

class _MultirotorRight extends StatelessWidget {
  final InavAdvancedTuningProvider p;
  const _MultirotorRight({required this.p});

  @override
  Widget build(BuildContext context) {
    String s(String key) => InavAdvTuningStrings.get(context, key);
    return InavWebSection(
      title: s('inavAdvTuningSectionMultirotorBraking'),
      child: Column(
        children: [
          _NumberRow(
              p: p,
              name: 'nav_mc_braking_speed_threshold',
              label: s('inavAdvTuningBrakingSpeedThreshold'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_mc_braking_disengage_speed',
              label: s('inavAdvTuningBrakingDisengageSpeed'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_mc_braking_timeout',
              label: s('inavAdvTuningBrakingTimeout'),
              unit: 'ms'),
          _NumberRow(
              p: p,
              name: 'nav_mc_braking_boost_factor',
              label: s('inavAdvTuningBrakingBoostFactor'),
              unit: ''),
          _NumberRow(
              p: p,
              name: 'nav_mc_braking_boost_timeout',
              label: s('inavAdvTuningBrakingBoostTimeout'),
              unit: 'ms'),
          _NumberRow(
              p: p,
              name: 'nav_mc_braking_boost_speed_threshold',
              label: s('inavAdvTuningBoostSpeedThreshold'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_mc_braking_boost_disengage_speed',
              label: s('inavAdvTuningBoostDisengageSpeed'),
              unit: 'cm/s'),
          _NumberRow(
              p: p,
              name: 'nav_mc_braking_bank_angle',
              label: s('inavAdvTuningBrakingBankAngle'),
              unit: '°'),
        ],
      ),
    );
  }
}

// --- Common blocks ---
class _CommonLeft extends StatelessWidget {
  final InavAdvancedTuningProvider p;
  const _CommonLeft({required this.p});

  @override
  Widget build(BuildContext context) {
    String s(String key) => InavAdvTuningStrings.get(context, key);
    return Column(
      children: [
        InavWebSection(
          title: s('inavAdvTuningSectionRth'),
          child: Column(
            children: [
              _LookupRow(
                  p: p,
                  name: 'nav_rth_alt_mode',
                  label: s('inavAdvTuningRthAltMode')),
              _NumberRow(
                  p: p,
                  name: 'nav_rth_altitude',
                  label: s('inavAdvTuningRthAltitude'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_rth_home_altitude',
                  label: s('inavAdvTuningRthHomeAltitude'),
                  unit: 'cm',
                  warn: p.linearDescentHomeAltRequiredWarning),
              _LookupRow(
                  p: p,
                  name: 'nav_rth_climb_first',
                  label: s('inavAdvTuningClimbFirst')),
              _LookupRow(
                  p: p,
                  name: 'nav_rth_climb_first_stage_mode',
                  label: s('inavAdvTuningTwoStageClimbMode')),
              _NumberRow(
                  p: p,
                  name: 'nav_rth_climb_first_stage_altitude',
                  label: s('inavAdvTuningTwoStageAltitude'),
                  unit: 'cm'),
              _BoolRow(
                  p: p,
                  name: 'nav_rth_use_linear_descent',
                  label: s('inavAdvTuningUseLinearDescent')),
              _NumberRow(
                  p: p,
                  name: 'nav_rth_linear_descent_start_distance',
                  label: s('inavAdvTuningLinearDescentStartDistance'),
                  unit: 'm'),
              _BoolRow(
                  p: p,
                  name: 'nav_rth_climb_ignore_emerg',
                  label: s('inavAdvTuningClimbIgnoreEmerg')),
              _BoolRow(
                  p: p,
                  name: 'nav_rth_alt_control_override',
                  label: s('inavAdvTuningAltControlOverride')),
              _LookupRow(
                  p: p,
                  name: 'nav_rth_trackback_mode',
                  label: s('inavAdvTuningTrackbackMode')),
              _NumberRow(
                  p: p,
                  name: 'nav_rth_trackback_distance',
                  label: s('inavAdvTuningTrackbackDistance'),
                  unit: 'm'),
              _LookupRow(
                  p: p,
                  name: 'safehome_usage_mode',
                  label: s('inavAdvTuningSafehomeUsageMode')),
              _NumberRow(
                  p: p,
                  name: 'safehome_max_distance',
                  label: s('inavAdvTuningSafehomeMaxDistance'),
                  unit: 'cm'),
              if (!p.isAirplane)
                _BoolRow(
                    p: p,
                    name: 'nav_rth_tail_first',
                    label: s('inavAdvTuningTailFirst')),
              _LookupRow(
                  p: p,
                  name: 'nav_rth_allow_landing',
                  label: s('inavAdvTuningAllowLanding')),
              _NumberRow(
                  p: p,
                  name: 'nav_min_rth_distance',
                  label: s('inavAdvTuningMinRthDistance'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_rth_abort_threshold',
                  label: s('inavAdvTuningAbortThreshold'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'failsafe_mission_delay',
                  label: s('inavAdvTuningFailsafeMissionDelay'),
                  unit: 's'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (p.geoZoneEnabled) ...[
          InavWebSection(
            title: s('inavAdvTuningSectionGeozone'),
            child: Column(
              children: [
                _NumberRow(
                    p: p,
                    name: 'geozone_detection_distance',
                    label: s('inavAdvTuningDetectionDistance'),
                    unit: 'cm'),
                _NumberRow(
                    p: p,
                    name: 'geozone_avoid_altitude_range',
                    label: s('inavAdvTuningAvoidAltitudeRange'),
                    unit: 'cm'),
                _NumberRow(
                    p: p,
                    name: 'geozone_safe_altitude_distance',
                    label: s('inavAdvTuningSafeAltitudeDistance'),
                    unit: 'cm'),
                _BoolRow(
                    p: p,
                    name: 'geozone_safehome_as_inclusive',
                    label: s('inavAdvTuningSafehomeAsInclusive')),
                _LookupRow(
                    p: p,
                    name: 'geozone_safehome_zone_action',
                    label: s('inavAdvTuningSafehomeZoneAction')),
                _NumberRow(
                    p: p,
                    name: 'geozone_mr_stop_distance',
                    label: s('inavAdvTuningMrStopDistance'),
                    unit: 'cm'),
                _LookupRow(
                    p: p,
                    name: 'geozone_no_way_home_action',
                    label: s('inavAdvTuningNoWayHomeAction')),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _CommonRight extends StatelessWidget {
  final InavAdvancedTuningProvider p;
  const _CommonRight({required this.p});

  @override
  Widget build(BuildContext context) {
    String s(String key) => InavAdvTuningStrings.get(context, key);
    return Column(
      children: [
        InavWebSection(
          title: s('inavAdvTuningSectionGeneralNav'),
          child: Column(
            children: [
              _NumberRow(
                  p: p,
                  name: 'nav_max_altitude',
                  label: s('inavAdvTuningMaxAltitude'),
                  unit: 'cm'),
              _LookupRow(
                  p: p,
                  name: 'nav_overrides_motor_stop',
                  label: s('inavAdvTuningOverridesMotorStop')),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InavWebSection(
          title: s('inavAdvTuningSectionWaypoint'),
          child: Column(
            children: [
              _NumberRow(
                  p: p,
                  name: 'nav_wp_radius',
                  label: s('inavAdvTuningWaypointRadius'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_wp_max_safe_distance',
                  label: s('inavAdvTuningWaypointSafeDistance'),
                  unit: 'm'),
              _BoolRow(
                  p: p,
                  name: 'nav_wp_load_on_boot',
                  label: s('inavAdvTuningLoadOnBoot')),
              _NumberRow(
                  p: p,
                  name: 'nav_wp_enforce_altitude',
                  label: s('inavAdvTuningEnforceAltitude'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_wp_tracking_accuracy',
                  label: s('inavAdvTuningFwTrackingAccuracy'),
                  unit: ''),
              _NumberRow(
                  p: p,
                  name: 'nav_fw_wp_tracking_max_angle',
                  label: s('inavAdvTuningFwTrackingMaxAngle'),
                  unit: '°'),
              _LookupRow(
                  p: p,
                  name: 'nav_fw_wp_turn_smoothing',
                  label: s('inavAdvTuningFwTurnSmoothing')),
              _LookupRow(
                  p: p,
                  name: 'nav_wp_mission_restart',
                  label: s('inavAdvTuningMissionRestart')),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InavWebSection(
          title: s('inavAdvTuningSectionAutoLanding'),
          child: Column(
            children: [
              _NumberRow(
                  p: p,
                  name: 'nav_land_maxalt_vspd',
                  label: s('inavAdvTuningMaxAltVspd'),
                  unit: 'cm/s'),
              _NumberRow(
                  p: p,
                  name: 'nav_land_slowdown_maxalt',
                  label: s('inavAdvTuningSlowdownMaxAlt'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_land_slowdown_minalt',
                  label: s('inavAdvTuningSlowdownMinAlt'),
                  unit: 'cm'),
              _NumberRow(
                  p: p,
                  name: 'nav_land_minalt_vspd',
                  label: s('inavAdvTuningMinAltVspd'),
                  unit: 'cm/s'),
              _NumberRow(
                  p: p,
                  name: 'nav_emerg_landing_speed',
                  label: s('inavAdvTuningEmergencyDescentRate'),
                  unit: 'cm/s'),
            ],
          ),
        ),
      ],
    );
  }
}

// --- Field rows ---
class _FieldRowBase extends StatelessWidget {
  final Widget field;
  final String label;
  const _FieldRowBase({required this.field, required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 120, maxWidth: 200),
              child: field),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label,
                style: const TextStyle(
                    color: InavWebColors.textSecondary,
                    fontSize: AgcType.bodySmall,
                    height: 1.25)),
          ),
        ],
      ),
    );
  }
}

class _NumberRow extends StatelessWidget {
  final InavAdvancedTuningProvider p;
  final String name;
  final String label;
  final String unit;
  final bool warn;

  const _NumberRow({
    required this.p,
    required this.name,
    required this.label,
    required this.unit,
    this.warn = false,
  });

  @override
  Widget build(BuildContext context) {
    final info = p.settingInfo(name);
    if (info == null) return const SizedBox.shrink();

    final v = p.settingValue(name);
    final initial = v == null ? '' : v.toString();

    final decoration =
        _inavFieldDecoration(unit: unit.isEmpty ? null : unit, warn: warn);

    return _FieldRowBase(
      label: label,
      // 官方给每个控件挂 `title="CLI: <setting>"`（`js/settings.js:138`），
      // 鼠标悬停就能看到要敲哪条 CLI 命令。
      field: Tooltip(
        message: 'CLI: $name',
        waitDuration: const Duration(milliseconds: 500),
        child: TextFormField(
          key: ValueKey('${p.loadEpoch}|$name'),
          initialValue: initial,
          keyboardType: const TextInputType.numberWithOptions(
              decimal: true, signed: true),
          decoration: decoration,
          onChanged: (s) {
            final parsed = num.tryParse(s.trim());
            if (parsed == null) return;
            // 官方 `js/settings.js:651-657`：读值后先用固件的
            // `default-min` / `default-max` 夹一次再下发。
            // 不夹的后果不是「值被忽略」——固件对越界值回 `MSP_RESULT_ERROR`
            // （`fc_msp.c:4223-4234`），我方保存链在第 N 个设置抛异常中止，
            // 后面的设置一条都不写、也不落 EEPROM。
            var value = parsed;
            if (info.max > info.min) {
              value = parsed.clamp(info.min, info.max);
            }
            if (info.type == MspSettingType.float32) {
              p.setSettingValueByName(name, value.toDouble());
            } else {
              p.setSettingValueByName(name, value.toInt());
            }
          },
        ),
      ),
    );
  }
}

class _LookupRow extends StatelessWidget {
  final InavAdvancedTuningProvider p;
  final String name;
  final String label;
  const _LookupRow({required this.p, required this.name, required this.label});

  @override
  Widget build(BuildContext context) {
    final info = p.settingInfo(name);
    // 官方 `js/settings.js:126-131`：`getSetting` 返回空就把整行从 DOM 移除，
    // 而不是留一条占位横线。
    if (info == null) return const SizedBox.shrink();
    if (!info.isLookup) {
      // 固件把该设置当数值而不是枚举：官方这里是 min..max 拉一个纯数字下拉
      // （`settings.js:143-160` 的 `fillSelectOption` 回退到序号），实际会拉出
      // 几千项。改成数值输入框，行为等价且不会卡死。
      return _NumberRow(p: p, name: name, label: label, unit: '');
    }
    final values = info.lookupValues ?? const <String>[];
    final current = p.settingValue(name);
    final curStr = (current is String) ? current : current?.toString();

    if (values.isEmpty) {
      return _FieldRowBase(
        label: label,
        field: Text(
          curStr ?? '-',
          style:
              const TextStyle(color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
        ),
      );
    }

    return _FieldRowBase(
      label: label,
      field: Tooltip(
        message: 'CLI: $name',
        waitDuration: const Duration(milliseconds: 500),
        child: DropdownButtonFormField<String>(
          key: ValueKey('${p.loadEpoch}|$name'),
          initialValue:
              (curStr != null && values.contains(curStr)) ? curStr : values.first,
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          decoration: _inavFieldDecoration(),
          items: [
            for (final s in values)
              DropdownMenuItem(
                  value: s, child: Text(s, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) {
            if (v == null) return;
            p.setSettingValueByName(name, v);
          },
        ),
      ),
    );
  }
}

class _BoolRow extends StatelessWidget {
  final InavAdvancedTuningProvider p;
  final String name;
  final String label;
  const _BoolRow({required this.p, required this.name, required this.label});

  @override
  Widget build(BuildContext context) {
    final info = p.settingInfo(name);
    if (info == null) return const SizedBox.shrink();
    final v = p.settingValue(name);
    final enabled = _asBool(v);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 120, maxWidth: 200),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Tooltip(
                message: 'CLI: $name',
                waitDuration: const Duration(milliseconds: 500),
                child: Checkbox(
                  value: enabled,
                  onChanged: (b) =>
                      p.setSettingValueByName(name, (b ?? false) ? 1 : 0),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label,
                style: const TextStyle(
                    color: InavWebColors.textSecondary,
                    fontSize: AgcType.bodySmall,
                    height: 1.25)),
          ),
        ],
      ),
    );
  }
}

/// 官方必填警告样式：`.inputRequiredWarning { border: 3px solid #d40000 }`
/// （`src/css/main.css:63-65`）。
const Color _kInputRequiredRed = Color(0xFFD40000);

InputDecoration _inavFieldDecoration({String? unit, bool warn = false}) {
  final borderSide = BorderSide(
      color: warn ? _kInputRequiredRed : InavWebColors.panelBorder,
      width: warn ? 3 : 1);
  final border = OutlineInputBorder(
      borderRadius: BorderRadius.zero, borderSide: borderSide);
  return InputDecoration(
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(
          color: warn ? _kInputRequiredRed : InavWebColors.accent,
          width: warn ? 3 : 1),
    ),
    suffixText: unit,
  );
}

bool _asBool(dynamic v) {
  if (v == null) return false;
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = v.toString().toLowerCase().trim();
  return s == '1' || s == 'true' || s == 'yes' || s == 'on';
}

class _BottomSaveBar extends StatelessWidget {
  final bool canSave;
  final bool saving;
  final VoidCallback onSave;
  const _BottomSaveBar(
      {required this.canSave, required this.saving, required this.onSave});

  @override
  Widget build(BuildContext context) {
    final label = saving
        ? InavAdvTuningStrings.get(context, 'inavAdvTuningSaveBusy')
        : InavAdvTuningStrings.get(context, 'inavAdvTuningSaveReboot');
    return Container(
      decoration: const BoxDecoration(
        color: InavWebColors.panelHeaderBg,
        border: Border(top: BorderSide(color: InavWebColors.panelBorder)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          const Spacer(),
          InavWebPrimaryButton(
            label: label,
            icon: Icons.save,
            onPressed: canSave ? onSave : null,
          ),
        ],
      ),
    );
  }
}
