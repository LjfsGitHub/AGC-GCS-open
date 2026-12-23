/// 任务计划器的**默认设置**（官方 `tabs/mission_control.html#missionPlannerSettings`
/// 与 `tabs/mission_control.js:158` 的 `settings` 对象）。
///
/// 官方初值（`mission_control.js:158`）：
/// ```js
/// let settings = {speed: 0, alt: 5000, safeRadiusSH: 50,
///                 fwApproachAlt: 60, fwLandAlt: 5,
///                 maxDistSH: 0, fwApproachLength: 0, fwLoiterRadius: 0};
/// ```
/// 这 8 个字段**不写飞控**，只用 `js/store.js` 落 localStorage（键
/// `missionPlannerSettings`，`mission_control.js:634-648`）。我方落到
/// `SharedPreferences` 的 `inav_mission_settings`，键名与官方保持一一对应，
/// 便于导出/导入时互认。
///
/// 注意单位：`alt` 是**厘米**（航点内部单位），`speed` 是**厘米/秒**，
/// 其余三项是米。官方的输入框也直接显示这些原始数值
/// （`refreshSettings()` 把 `String(settings.alt)` 塞进 `#MPdefaultPointAlt`）。
///
/// `maxDistSH` / `fwApproachLength` / `fwLoiterRadius` 在官方页面里没有对应输入框
/// （只有 `settings` 对象里的历史字段，`loadSettings()` 会从旧版迁移并回写），
/// 我方保留在模型里以便读到旧配置时不丢字段，但不对外暴露控件。
class InavMissionDefaults {
  /// 新航点默认高度（厘米）。官方默认 5000 = 50 m。
  final double altCm;

  /// 新航点默认速度（厘米/秒）。官方默认 0（不指定，由飞控用当前巡航速度）。
  final double speedCmS;

  /// Safehome 安全半径（米）。官方用它画地图上的绿圈并写 FW Approach 剖面。
  final double safeRadiusSH;

  /// 固定翼进场高度（米，相对地面）。
  final double fwApproachAlt;

  /// 固定翼降落高度（米）。
  final double fwLandAlt;

  /// 历史字段（官方无控件，只做读旧配置时的透传）。
  final double maxDistSH;
  final double fwApproachLength;
  final double fwLoiterRadius;

  const InavMissionDefaults({
    this.altCm = 5000,
    this.speedCmS = 0,
    this.safeRadiusSH = 50,
    this.fwApproachAlt = 60,
    this.fwLandAlt = 5,
    this.maxDistSH = 0,
    this.fwApproachLength = 0,
    this.fwLoiterRadius = 0,
  });

  InavMissionDefaults copyWith({
    double? altCm,
    double? speedCmS,
    double? safeRadiusSH,
    double? fwApproachAlt,
    double? fwLandAlt,
    double? maxDistSH,
    double? fwApproachLength,
    double? fwLoiterRadius,
  }) {
    return InavMissionDefaults(
      altCm: altCm ?? this.altCm,
      speedCmS: speedCmS ?? this.speedCmS,
      safeRadiusSH: safeRadiusSH ?? this.safeRadiusSH,
      fwApproachAlt: fwApproachAlt ?? this.fwApproachAlt,
      fwLandAlt: fwLandAlt ?? this.fwLandAlt,
      maxDistSH: maxDistSH ?? this.maxDistSH,
      fwApproachLength: fwApproachLength ?? this.fwApproachLength,
      fwLoiterRadius: fwLoiterRadius ?? this.fwLoiterRadius,
    );
  }

  /// 官方 `store.set('missionPlannerSettings', settings)` 的等价 JSON
  /// （键名逐字相同，`mission_control.js:647-649`）。
  Map<String, dynamic> toJson() => <String, dynamic>{
        'alt': altCm,
        'speed': speedCmS,
        'safeRadiusSH': safeRadiusSH,
        'fwApproachAlt': fwApproachAlt,
        'fwLandAlt': fwLandAlt,
        'maxDistSH': maxDistSH,
        'fwApproachLength': fwApproachLength,
        'fwLoiterRadius': fwLoiterRadius,
      };

  /// 缺字段/类型不对时退回官方默认值，而不是让整份配置失效
  /// （官方 `loadSettings()` 也是「有就覆盖，没有就用默认」）。
  factory InavMissionDefaults.fromJson(Map<String, dynamic> json) {
    double d(String key, double fallback) {
      final v = json[key];
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v) ?? fallback;
      return fallback;
    }

    return InavMissionDefaults(
      altCm: d('alt', 5000),
      speedCmS: d('speed', 0),
      safeRadiusSH: d('safeRadiusSH', 50),
      fwApproachAlt: d('fwApproachAlt', 60),
      fwLandAlt: d('fwLandAlt', 5),
      maxDistSH: d('maxDistSH', 0),
      fwApproachLength: d('fwApproachLength', 0),
      fwLoiterRadius: d('fwLoiterRadius', 0),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is InavMissionDefaults &&
      other.altCm == altCm &&
      other.speedCmS == speedCmS &&
      other.safeRadiusSH == safeRadiusSH &&
      other.fwApproachAlt == fwApproachAlt &&
      other.fwLandAlt == fwLandAlt &&
      other.maxDistSH == maxDistSH &&
      other.fwApproachLength == fwApproachLength &&
      other.fwLoiterRadius == fwLoiterRadius;

  @override
  int get hashCode => Object.hash(altCm, speedCmS, safeRadiusSH, fwApproachAlt,
      fwLandAlt, maxDistSH, fwApproachLength, fwLoiterRadius);

  @override
  String toString() => 'InavMissionDefaults(alt: $altCm cm, speed: $speedCmS cm/s, '
      'safeRadiusSH: $safeRadiusSH m, fwApproachAlt: $fwApproachAlt m, '
      'fwLandAlt: $fwLandAlt m)';
}
