import '../utils/app_text.dart';
import '../utils/vehicle_type_detector.dart';

/// 飞行模式功能说明（中/英 + 可选提示）。
class FlightModeReferenceEntry {
  const FlightModeReferenceEntry({
    required this.zh,
    required this.en,
    this.tipsZh,
    this.tipsEn,
  });

  final String zh;
  final String en;
  final String? tipsZh;
  final String? tipsEn;

  String description(bool isZh) => isZh ? zh : en;
  String? tips(bool isZh) {
    final t = isZh ? tipsZh : tipsEn;
    return (t == null || t.isEmpty) ? null : t;
  }
}

enum FlightModeRefContext {
  plane,
  copter,
  helicopter,
  rover,
  px4,
}

/// 各机型飞行模式说明表（与 [FlightModeItem.getModesForAutopilot] 模式名对齐）。
abstract final class FlightModeReference {
  FlightModeReference._();

  static String normalizeKey(String label) => label.trim().toUpperCase();

  static FlightModeRefContext contextFor({
    required int autopilotType,
    required VehicleType vehicleType,
  }) {
    if (autopilotType == 12) return FlightModeRefContext.px4;
    switch (vehicleType) {
      case VehicleType.copter:
        return FlightModeRefContext.copter;
      case VehicleType.helicopter:
        return FlightModeRefContext.helicopter;
      case VehicleType.rover:
      case VehicleType.boat:
        return FlightModeRefContext.rover;
      case VehicleType.plane:
      case VehicleType.vtol:
        return FlightModeRefContext.plane;
      case VehicleType.unknown:
        return FlightModeRefContext.plane;
    }
  }

  static String contextDisplayName(FlightModeRefContext ctx, bool isZh) {
    switch (ctx) {
      case FlightModeRefContext.plane:
        return isZh ? '固定翼 / 垂起 (VTOL)' : 'Fixed-wing / VTOL';
      case FlightModeRefContext.copter:
        return isZh ? '多旋翼' : 'Multirotor';
      case FlightModeRefContext.helicopter:
        return isZh ? '直升机' : 'Helicopter';
      case FlightModeRefContext.rover:
        return isZh ? '地面 / 水面 (Rover/Boat)' : 'Rover / Boat';
      case FlightModeRefContext.px4:
        return isZh ? 'PX4 通用' : 'PX4';
    }
  }

  static FlightModeReferenceEntry? lookup({
    required FlightModeRefContext context,
    required String modeLabel,
  }) {
    final key = normalizeKey(modeLabel);
    return _tables[context]?[key] ?? _shared[key];
  }

  static final Map<String, FlightModeReferenceEntry> _shared = {
    'RTL': FlightModeReferenceEntry(
      zh: AppText.ui('返航模式：飞控自动飞回 Home 点（或集结点），通常先爬升到 RTL 高度再返航。'),
      en:
          'Return to launch: the vehicle flies back to Home (or rally point), usually climbing to RTL altitude first.',
      tipsZh: '确保已正确设置 Home 与 RTL 高度；GPS 与罗盘正常时再使用。',
      tipsEn: 'Set Home and RTL altitude correctly; use when GPS and compass are healthy.',
    ),
    'GUIDED': FlightModeReferenceEntry(
      zh: AppText.ui('引导模式：地面站可实时下发目标点、高度或速度，飞控按指令飞行。'),
      en:
          'Guided mode: the GCS can send waypoints, altitude, or velocity targets in real time.',
      tipsZh: '适合临时改航、指点飞行；需保持数据链连接。',
      tipsEn: 'Good for ad-hoc redirects; requires a stable datalink.',
    ),
    'AUTO': FlightModeReferenceEntry(
      zh: AppText.ui('自动 / 任务模式：按已上传航点任务顺序执行（起飞、航点、返航等由任务定义）。'),
      en:
          'Auto / mission mode: executes the uploaded mission waypoints in order.',
      tipsZh: '切换前确认任务已下载且通过预检。',
      tipsEn: 'Confirm the mission is loaded and preflight checks pass.',
    ),
    'LOITER': FlightModeReferenceEntry(
      zh: AppText.ui('盘旋 / 悬停模式：固定翼在当前位置绕点盘旋；多旋翼为 GPS 定点悬停（PosHold 则杆量直接控制倾角）。'),
      en:
          'Loiter: fixed-wing orbits current point; multirotor GPS position hold (PosHold uses direct stick lean instead).',
    ),
    'CIRCLE': FlightModeReferenceEntry(
      zh: AppText.ui('环绕模式：以当前位置为中心持续盘旋；固定翼常用于等待/观察，多旋翼 CIRCLE 为绕前方点盘旋。'),
      en:
          'Circle: orbit around a point; fixed-wing hold/wait, copter circles a point ahead of the vehicle.',
    ),
    'LAND': FlightModeReferenceEntry(
      zh: AppText.ui('降落模式：飞控自动执行降落流程直至检测到着陆。'),
      en: 'Land: the autopilot runs an automatic landing sequence until touchdown.',
      tipsZh: '确认降落区域无障碍且电池电量充足。',
      tipsEn: 'Ensure a clear landing zone and sufficient battery.',
    ),
    'AUTOTUNE': FlightModeReferenceEntry(
      zh: AppText.ui('自动调参：在安全高度下自动激励舵面/电机，优化 PID 等控制参数。'),
      en:
          'Autotune: excites control surfaces/motors at safe altitude to tune PID and related gains.',
      tipsZh: '仅在开阔、无风、有足够高度时使用；完成后检查参数并写入。',
      tipsEn: 'Use only with ample altitude, open airspace, and mild wind; save params after tuning.',
    ),
    'INITIALIZING': FlightModeReferenceEntry(
      zh: AppText.ui('初始化中：传感器与 EKF 尚未就绪，暂不可正常飞行。'),
      en: 'Initializing: sensors/EKF not ready; normal flight is not yet available.',
    ),
    'INITIALISING': FlightModeReferenceEntry(
      zh: AppText.ui('初始化中：传感器与 EKF 尚未就绪，暂不可正常飞行。'),
      en: 'Initialising: sensors/EKF not ready; normal flight is not yet available.',
    ),
    'AVOID_ADSB': FlightModeReferenceEntry(
      zh: AppText.ui('ADS-B 避让：根据 ADS-B 交通信息自动规避其他航空器（需硬件与支持）。'),
      en:
          'ADS-B avoidance: maneuvers to avoid traffic based on ADS-B data (requires hardware/support).',
    ),
    'SMART_RTL': FlightModeReferenceEntry(
      zh: AppText.ui('智能返航：沿飞行过程中记录的轨迹折返回家（非直线返航），官方称可避开返航路径上的障碍区域。'),
      en:
          'Smart RTL: retraces the recorded flight path home instead of a straight line; useful when obstacles lie between you and home.',
      tipsZh: '需在飞行中持续记录航迹缓冲；缓冲满时无法切入此模式。',
      tipsEn: 'Requires breadcrumb recording during flight; unavailable if the path buffer is full.',
    ),
    'GUIDED_NOGPS': FlightModeReferenceEntry(
      zh: AppText.ui('无 GPS 引导：在缺少 GPS 时仍可通过地面站发送有限引导指令。'),
      en: 'Guided no GPS: limited GCS guidance when GPS is unavailable.',
    ),
    'MANUAL': FlightModeReferenceEntry(
      zh: AppText.ui('手动模式：直接映射遥控输入到舵面/电机，飞控不做姿态稳定（或最小辅助）。'),
      en:
          'Manual: RC inputs map directly to surfaces/motors with little or no stabilization.',
    ),
    'ACRO': FlightModeReferenceEntry(
      zh: AppText.ui('特技模式：角速率控制，适合翻滚、筋斗等特技；无自稳，需熟练操作。'),
      en:
          'Acro: rate control for aerobatics; no self-leveling—requires skilled piloting.',
    ),
    'STABILIZE': FlightModeReferenceEntry(
      zh: AppText.ui('自稳模式：飞控稳定姿态，松杆后回水平；高度与位置需手动控制。'),
      en:
          'Stabilize: attitude hold; releases return to level; pilot controls altitude/position.',
    ),
  };

  static final Map<FlightModeRefContext, Map<String, FlightModeReferenceEntry>>
      _tables = {
    FlightModeRefContext.plane: {
      'MANUAL': FlightModeReferenceEntry(
        zh: AppText.ui('手动模式：直接控制舵面，无飞控增稳；适合有经验飞手或失效演练。'),
        en: 'Manual: direct surface control without stabilization.',
        tipsZh: '固定翼手动模式无姿态辅助，失速风险高。',
        tipsEn: 'No attitude assist on fixed-wing manual; stall risk is high.',
      ),
      'TRAINING': FlightModeReferenceEntry(
        zh: AppText.ui('训练模式：限制最大横滚/俯仰角，便于新手练习基本操作。'),
        en: 'Training: limits roll/pitch angles for beginner practice.',
      ),
      'FBWA': FlightModeReferenceEntry(
        zh: AppText.ui('飞控辅助 A (FBWA)：杆量设定滚转/俯仰目标角（受 ROLL/PITCH 限制），飞控稳定姿态；油门仍由飞手手动控制。'),
        en:
            'Fly By Wire A: sticks set roll/pitch targets (within limits); autopilot stabilizes attitude; throttle remains manual.',
        tipsZh: 'FBWA 不自动保持高度，需用油门控制升降；要自动控高请用 FBWB 或 CRUISE。',
        tipsEn: 'FBWA does not hold altitude—use throttle for climb/descent; use FBWB or CRUISE for auto altitude.',
      ),
      'FBWB': FlightModeReferenceEntry(
        zh: AppText.ui('飞控辅助 B (FBWB)：类似 FBWA，升降舵控制目标爬升/下降率，油门控制目标空速；升降舵回中则保持当前高度。'),
        en:
            'Fly By Wire B: like FBWA; elevator sets climb/descent rate, throttle sets target airspeed; centered elevator holds altitude.',
      ),
      'CRUISE': FlightModeReferenceEntry(
        zh: AppText.ui('巡航模式：类似 FBWB，松杆约 0.5 秒后锁定地面航迹（GPS 航向跟踪，非简单保持当前航向）；有杆量时行为接近 FBWB，适合远距离巡航。'),
        en:
            'Cruise: like FBWB with ground-course lock after ~0.5 s centered sticks (GPS track, not just current heading); stick input behaves like FBWB.',
        tipsZh: '需 GPS 与足够地速；近地或需要敏捷俯仰控制时不建议使用。',
        tipsEn: 'Requires GPS and sufficient ground speed; avoid near ground or when agile pitch control is needed.',
      ),
      'TAKEOFF': FlightModeReferenceEntry(
        zh: AppText.ui('自动起飞：按预设程序爬升到指定高度（需正确配置起飞参数）。'),
        en: 'Takeoff: automatic climb to configured altitude.',
      ),
      'QSTABILIZE': FlightModeReferenceEntry(
        zh: AppText.ui('垂起自稳：以多旋翼方式稳定姿态，用于 VTOL 悬停阶段手动控制。'),
        en: 'QStabilize: multirotor-style attitude hold for VTOL hover.',
      ),
      'QHOVER': FlightModeReferenceEntry(
        zh: AppText.ui('垂起定高：自动保持高度，水平位置由飞手控制。'),
        en: 'QHover: altitude hold; pilot controls horizontal position.',
      ),
      'QLOITER': FlightModeReferenceEntry(
        zh: AppText.ui('垂起悬停：在当前位置定点悬停并自动保持高度；松杆后减速停住（与 Copter Loiter 类似）。'),
        en:
            'QLoiter: GPS position hold with altitude hold; slows to a stop when sticks are released.',
        tipsZh: '落地后若 GPS 漂移导致电机仍争控位置，建议切 QHOVER 或 QSTABILIZE。',
        tipsEn: 'After landing, switch to QHOVER or QSTABILIZE if GPS drift causes motors to fight on the ground.',
      ),
      'QLAND': FlightModeReferenceEntry(
        zh: AppText.ui('垂起降落：以多旋翼方式垂直降落至地面。'),
        en: 'QLand: vertical descent and land in multirotor configuration.',
      ),
      'QRTL': FlightModeReferenceEntry(
        zh: AppText.ui('垂起返航：飞回 Home 并降落；默认多为固定翼 RTL 接近返航点，末端切换 VTOL 进近并垂直降落（Hybrid RTL，受 Q_RTL_MODE / Q_OPTIONS 影响）。'),
        en:
            'QRTL: return to Home and land; default is often fixed-wing RTL then VTOL final approach (hybrid RTL; see Q_RTL_MODE / Q_OPTIONS).',
        tipsZh: '纯 VTOL 全程返航需设置 Q_OPTIONS bit 16；返航点通常为解锁时的 GPS 位置。',
        tipsEn: 'Pure VTOL return requires Q_OPTIONS bit 16; home is usually the GPS position at arming.',
      ),
      'QAUTOTUNE': FlightModeReferenceEntry(
        zh: AppText.ui('垂起自动调参：在悬停状态下优化多旋翼 PID。'),
        en: 'QAutotune: tune multirotor PID while hovering.',
      ),
      'QACRO': FlightModeReferenceEntry(
        zh: AppText.ui('垂起特技：VTOL 多旋翼角速率模式，无自稳。'),
        en: 'QAcro: VTOL multirotor rate mode without self-level.',
      ),
      'THERMAL': FlightModeReferenceEntry(
        zh: AppText.ui('热气流模式：滑翔机围绕热气流中心盘旋爬升（需启用相关功能）。'),
        en: 'Thermal: soar in circles to climb in lift (soaring feature).',
      ),
      'LOITER TO QLAND': FlightModeReferenceEntry(
        zh: AppText.ui('盘旋至垂起降：固定翼形态在当前位置盘旋，随后切换 VTOL 并垂直降落（见 LOITER to QLAND 模式文档）。'),
        en:
            'Loiter to QLand: loiter in fixed-wing at current position, then transition to VTOL and land vertically.',
      ),
      'LOITER_ALT_QLAND': FlightModeReferenceEntry(
        zh: AppText.ui('盘旋至垂起降：固定翼形态在当前位置盘旋，随后切换 VTOL 并垂直降落（见 LOITER to QLAND 模式文档）。'),
        en:
            'Loiter to QLand: loiter in fixed-wing at current position, then transition to VTOL and land vertically.',
      ),
      'AUTOLAND': FlightModeReferenceEntry(
        zh: AppText.ui('自动降落：固定翼按飞控规划的自动着陆航线降落（使用 AUTOLAND_* 等参数，与 RTL_AUTOLAND 无关）。'),
        en:
            'AutoLand: fixed-wing automatic landing along the firmware landing path (AUTOLAND_* params; not RTL_AUTOLAND).',
      ),
    },
    FlightModeRefContext.copter: {
      'ALT_HOLD': FlightModeReferenceEntry(
        zh: AppText.ui('定高模式：自动保持高度，水平位置由飞手控制。'),
        en: 'Alt Hold: maintains altitude; pilot controls horizontal motion.',
      ),
      'POSHOLD': FlightModeReferenceEntry(
        zh: AppText.ui('定点模式：松杆后在当前位置悬停；与 Loiter 不同，杆量直接控制机体倾角与水平速度（官方更推荐 Loiter）。'),
        en:
            'PosHold: hover when sticks centered; unlike Loiter, sticks directly set lean and horizontal speed (Loiter is often preferred).',
      ),
      'BRAKE': FlightModeReferenceEntry(
        zh: AppText.ui('刹车模式：快速减速并在当前位置停住；进入后会忽略杆量，需切换到其他模式才能恢复手动控制。'),
        en:
            'Brake: rapid stop and hold position; ignores stick input until you switch to another mode.',
      ),
      'THROW': FlightModeReferenceEntry(
        zh: AppText.ui('抛飞模式：手抛起飞后自动稳定并保持在当前位置（仅部分多旋翼配置支持）。'),
        en:
            'Throw: after a hand-toss launch, auto-stabilize and hold position (multirotor, specific setups).',
      ),
    },
    FlightModeRefContext.helicopter: {
      'ALT_HOLD': FlightModeReferenceEntry(
        zh: AppText.ui('定高模式：自动保持高度，水平与偏航由飞手控制。'),
        en: 'Alt Hold: holds altitude; pilot controls horizontal/yaw.',
      ),
      'POSHOLD': FlightModeReferenceEntry(
        zh: AppText.ui('定点模式：GPS 良好时在现位置悬停。'),
        en: 'PosHold: GPS position hold at current location.',
      ),
      'BRAKE': FlightModeReferenceEntry(
        zh: AppText.ui('刹车模式：快速减速并悬停；进入后忽略杆量，需切换模式恢复控制。'),
        en: 'Brake: rapid deceleration to hover; ignores sticks until mode change.',
      ),
    },
    FlightModeRefContext.rover: {
      'STEERING': FlightModeReferenceEntry(
        zh: AppText.ui('转向模式：油门控制速度，转向由飞控辅助保持预期路径。'),
        en: 'Steering: throttle sets speed; autopilot assists steering.',
      ),
      'HOLD': FlightModeReferenceEntry(
        zh: AppText.ui('保持模式：停止并保持在当前位置（需 GPS）。'),
        en: 'Hold: stop and maintain current position (GPS required).',
      ),
      'FOLLOW': FlightModeReferenceEntry(
        zh: AppText.ui('跟随模式：跟随指定目标或地面站位置移动。'),
        en: 'Follow: track a designated target or GCS position.',
      ),
      'SIMPLE': FlightModeReferenceEntry(
        zh: AppText.ui('简单模式：无论机头朝向，前后左右相对飞手方向移动。'),
        en: 'Simple: translate relative to pilot regardless of heading.',
      ),
      'DOCK': FlightModeReferenceEntry(
        zh: AppText.ui('停靠模式：自动对接或停靠到预设目标（需配置）。'),
        en: 'Dock: auto-dock to a configured target.',
      ),
    },
    FlightModeRefContext.px4: {
      'STABILIZED': FlightModeReferenceEntry(
        zh: AppText.ui('自稳模式：飞控稳定姿态，适合手动飞行入门。'),
        en: 'Stabilized: attitude stabilization for manual flight.',
      ),
      'RATTITUDE': FlightModeReferenceEntry(
        zh: AppText.ui('限幅特技：小幅度内自稳，大杆量进入角速率特技。'),
        en: 'Rattitude: self-level for small inputs; acro rates at full stick.',
      ),
      'ALTCTL': FlightModeReferenceEntry(
        zh: AppText.ui('高度控制：自动保持高度，水平由飞手控制。'),
        en: 'Altitude control: holds altitude; pilot controls horizontal.',
      ),
      'POSCTL': FlightModeReferenceEntry(
        zh: AppText.ui('位置控制：GPS 下定点悬停/定高，松杆保持位置。'),
        en: 'Position control: GPS position/altitude hold when sticks centered.',
      ),
      'OFFBOARD': FlightModeReferenceEntry(
        zh: AppText.ui('板外控制：由外部计算机/Companion 通过 MAVLink 发送 setpoint。'),
        en: 'Offboard: external companion sends setpoints via MAVLink.',
      ),
      'MISSION': FlightModeReferenceEntry(
        zh: AppText.ui('任务模式：执行已上传的 PX4 任务航线。'),
        en: 'Mission: fly the uploaded PX4 mission.',
      ),
      'PRECLAND': FlightModeReferenceEntry(
        zh: AppText.ui('精准降落：配合视觉/信标自动对准降落点。'),
        en: 'Precision land: vision/beacon guided landing.',
      ),
    },
  };
}
