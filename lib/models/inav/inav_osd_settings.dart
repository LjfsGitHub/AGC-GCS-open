// 由官方 INAV Configurator 源码机械提取，请勿手改。
//
// 来源：inav-configurator/tabs/osd.html 的 `data-setting="osd_*"`，
// 文案取 locale/en 与 locale/zh_CN 的 `osd_<name>` 条目。
// 9.x 起 OSD 的偏好/告警/小数位等全部走 settings API（MSP2_COMMON_SETTING），
// 不再从 MSP_OSD_CONFIG 的旧结构读取 —— 这里就是那份清单。

import 'package:flutter/foundation.dart';

/// OSD 设置项分组。
///
/// `dji` 是 R54 追加的：官方 `tabs/osd.html:284-320` 的
/// `#dji_settings`（`gui_box.dji-hd-container`）是独立一块，标题
/// `osd_dji_HD_FPV`。生成脚本只捞 `data-setting="osd_*"`，该块的
/// `dji_*` 项落在 `inav_osd_extra_settings.dart` 里，分组标 `dji`。
enum InavOsdSettingGroup { alarm, pref, hud, switchInd, pan, dji }

@immutable
class InavOsdSettingDef {
  const InavOsdSettingDef({
    required this.name,
    required this.en,
    required this.zh,
    required this.group,
  });
  final String name;
  final String en;
  final String zh;
  final InavOsdSettingGroup group;
  String label({required bool useZh}) {
    if (useZh && zh.isNotEmpty) return zh;
    return en.isNotEmpty ? en : name;
  }
}

const List<InavOsdSettingDef> kInavOsdSettings = [
  InavOsdSettingDef(
    name: 'osd_use_pilot_logo',
    en: 'Use pilot logo',
    zh: '使用飞行员logo。',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_crosshairs_style',
    en: 'Crosshairs Style',
    zh: '十字准心样式',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_left_sidebar_scroll',
    en: 'Left Sidebar Scroll',
    zh: '左栏滚动',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_right_sidebar_scroll',
    en: 'Right Sidebar Scroll',
    zh: '右栏滚动',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_crsf_lq_format',
    en: 'Crossfire LQ Format',
    zh: 'Crossfire LQ 格式',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_sidebar_scroll_arrows',
    en: 'Sidebar Scroll Arrows',
    zh: '侧边栏滚动箭头',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_home_position_arm_screen',
    en: 'Home Position on Arming Screen',
    zh: '显示回家点在解锁后的屏幕上',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_main_voltage_decimals',
    en: 'Voltage Decimals',
    zh: '电压小数点',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_decimals_altitude',
    en: 'Altitude Decimals',
    zh: '高度小数位',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_decimals_distance',
    en: 'Distance Decimals',
    zh: '距离小数位',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_mah_precision',
    en: 'mAh Precision',
    zh: 'mAh 精度',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_coordinate_digits',
    en: 'Coordinate Digits',
    zh: '坐标数字',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_plus_code_digits',
    en: 'Plus Code Digits',
    zh: 'Plus Code数字',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_plus_code_short',
    en: 'Plus Code Remove Leading Digits',
    zh: 'Plus Code去掉前导数字',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_esc_rpm_precision',
    en: 'ESC RPM precision',
    zh: 'ESC RPM 精度',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_rssi_alarm',
    en: 'RSSI (%)',
    zh: 'RSSI (%)',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_link_quality_alarm',
    en: 'Link Quality Alarm',
    zh: 'CRSF 连接质量警报',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_rssi_dbm_alarm',
    en: 'RSSI dBm Alarm',
    zh: 'CRSF RSSI dBm 警报',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_snr_alarm',
    en: 'SNR Alarm Level',
    zh: 'CRSF 信噪比警报级别',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_alt_alarm',
    en: 'Altitude',
    zh: '高度',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_neg_alt_alarm',
    en: 'Negative Altitude',
    zh: '负高度',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_dist_alarm',
    en: 'Distance',
    zh: '距离',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_airspeed_alarm_min',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_airspeed_alarm_max',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_current_alarm',
    en: 'Current (A)',
    zh: '电流 (A)',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_time_alarm',
    en: 'Fly Time (minutes)',
    zh: '飞行时间 (分钟)',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_imu_temp_alarm_min',
    en: 'Minimum IMU temperature',
    zh: 'IMU 最低温度',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_imu_temp_alarm_max',
    en: 'Maximum IMU temperature',
    zh: 'IMU 最高温度',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_baro_temp_alarm_min',
    en: 'Minimum baro temperature',
    zh: 'baro 最低温度',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_baro_temp_alarm_max',
    en: 'Maximum baro temperature',
    zh: 'baro 最高温度',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_esc_temp_alarm_min',
    en: 'Minimum ESC temperature',
    zh: 'ESC 最低温度',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_esc_temp_alarm_max',
    en: 'Maximum ESC temperature',
    zh: 'ESC 最高温度',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_gforce_alarm',
    en: 'g force',
    zh: '重力',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_gforce_axis_alarm_min',
    en: 'g force axis min',
    zh: '最小重力',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_gforce_axis_alarm_max',
    en: 'g force axis max',
    zh: '最大重力',
    group: InavOsdSettingGroup.alarm,
  ),
  InavOsdSettingDef(
    name: 'osd_adsb_distance_alert',
    en: 'ADSB distance alert',
    zh: 'ADSB 距离提醒',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_adsb_distance_warning',
    en: 'ADSB distance warning',
    zh: 'ADSB 距离警告',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_speed_source',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_switch_indicators_align_left',
    en: 'Align switch names to left of switches',
    zh: '将开关名称对齐到开关的左侧',
    group: InavOsdSettingGroup.switchInd,
  ),
  InavOsdSettingDef(
    name: 'osd_switch_indicator_zero_name',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.switchInd,
  ),
  InavOsdSettingDef(
    name: 'osd_switch_indicator_zero_channel',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.switchInd,
  ),
  InavOsdSettingDef(
    name: 'osd_switch_indicator_one_name',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.switchInd,
  ),
  InavOsdSettingDef(
    name: 'osd_switch_indicator_one_channel',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.switchInd,
  ),
  InavOsdSettingDef(
    name: 'osd_switch_indicator_two_name',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.switchInd,
  ),
  InavOsdSettingDef(
    name: 'osd_switch_indicator_two_channel',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.switchInd,
  ),
  InavOsdSettingDef(
    name: 'osd_switch_indicator_three_name',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.switchInd,
  ),
  InavOsdSettingDef(
    name: 'osd_switch_indicator_three_channel',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.switchInd,
  ),
  InavOsdSettingDef(
    name: 'osd_pan_servo_index',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.pan,
  ),
  InavOsdSettingDef(
    name: 'osd_pan_servo_range_decadegrees',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.pan,
  ),
  InavOsdSettingDef(
    name: 'osd_pan_servo_indicator_show_degrees',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.pan,
  ),
  InavOsdSettingDef(
    name: 'osd_pan_servo_offcentre_warning',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.pan,
  ),
  InavOsdSettingDef(
    name: 'osd_horizon_offset',
    en: 'AHI & HUD offset',
    zh: 'AHI & HUD偏移',
    group: InavOsdSettingGroup.hud,
  ),
  InavOsdSettingDef(
    name: 'osd_hud_wp_disp',
    en: 'Maximum number of waypoint elements on screen.',
    zh: '屏幕上的航点元素的最大数量。',
    group: InavOsdSettingGroup.hud,
  ),
  InavOsdSettingDef(
    name: 'osd_hud_radar_disp',
    en: 'Maximum number of radar elements on screen.',
    zh: '屏幕上的雷达元素的最大数量。',
    group: InavOsdSettingGroup.hud,
  ),
  InavOsdSettingDef(
    name: 'osd_hud_radar_range_min',
    en: 'Minimum radar range',
    zh: '最小雷达范围',
    group: InavOsdSettingGroup.hud,
  ),
  InavOsdSettingDef(
    name: 'osd_hud_radar_range_max',
    en: 'Maximum radar range',
    zh: '最大雷达范围',
    group: InavOsdSettingGroup.hud,
  ),
  InavOsdSettingDef(
    name: 'osd_camera_fov_h',
    en: 'Camera Horizontal FOV',
    zh: '相机水平视场',
    group: InavOsdSettingGroup.hud,
  ),
  InavOsdSettingDef(
    name: 'osd_camera_fov_v',
    en: 'Camera Vertical FOV',
    zh: '相机垂直视场',
    group: InavOsdSettingGroup.hud,
  ),
  InavOsdSettingDef(
    name: 'osd_camera_uptilt',
    en: 'Camera uptilt',
    zh: '相机仰角',
    group: InavOsdSettingGroup.hud,
  ),
  InavOsdSettingDef(
    name: 'osd_video_system',
    en: '',
    zh: '',
    group: InavOsdSettingGroup.pref,
  ),
  InavOsdSettingDef(
    name: 'osd_units',
    en: 'Units',
    zh: '单位制式',
    group: InavOsdSettingGroup.pref,
  ),
];
