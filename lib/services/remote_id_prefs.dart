/// SharedPreferences keys for GCS Remote ID (OpenDroneID outbound).
class RemoteIdPrefsKeys {
  RemoteIdPrefsKeys._();

  static const String sendEnabled = 'rid_send_enabled';

  /// When true (default), only send after at least one OPEN_DRONE_ID_ARM_STATUS (QGC-style).
  static const String requireArmStatus = 'rid_require_arm_status';
  static const String uaType = 'rid_ua_type';
  static const String uasId = 'rid_uas_id';
  static const String idType = 'rid_id_type';
  static const String sendOperator = 'rid_send_operator';
  static const String sendSelf = 'rid_send_self';
  static const String operatorId = 'rid_operator_id';
  static const String selfDescription = 'rid_self_desc';

  /// true = live GNSS, false = fixed operator position
  static const String locationLive = 'rid_location_live';
  static const String fixedLat = 'rid_fixed_lat';
  static const String fixedLon = 'rid_fixed_lon';
  static const String fixedAlt = 'rid_fixed_alt';

  /// 主界面地图叠加显示附近 Remote ID 目标（持续扫描，与附近远程 ID 页共享数据）。
  static const String ridMapOverlayEnabled = 'rid_map_overlay_enabled';

  /// 附近 Remote ID 扫描路径：0=仅蓝牙，1=仅 Wi‑Fi，2=蓝牙+Wi‑Fi（默认 2）。
  static const String ridNearbyScanTransport = 'rid_nearby_scan_transport';

  /// 附近 Remote ID：水平距离小于该阈值（米）时播放系统提示音（需本机 GNSS）。
  static const String ridProximityAlertEnabled = 'rid_proximity_alert_enabled';
  static const String ridProximityAlertRadiusM = 'rid_proximity_alert_radius_m';
}
