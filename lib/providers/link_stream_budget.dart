/// 链路消息预算（link stream budget）。
///
/// ## 为什么需要这一层
///
/// 飞控按自己的默认流率均匀分发所有消息，而地面站界面各消息的价值密度
/// 差异极大：姿态每帧都要（手拨飞控时的"跟手"全看它），电压 1Hz 就够，
/// 振动/原始 IMU/风/扩展状态在飞行界面根本不显示。
///
/// BLE、4G 这类链路带宽是硬上限，不主动分配就会被无关消息平均吃掉。
/// 2026-11-30 真机实测（AET-405A-ble / ArduPlane 4.6.1）：不分配时 22 类
/// 消息各拿 5~6Hz、总共 94.5Hz，姿态只剩 5.1Hz 且 69% 的帧间隔超过 200ms；
/// 显式分配后总率降到 42.4Hz、姿态 20.05Hz、最大间隔 131ms。
///
/// ## 职责边界
///
/// 这个文件只回答"给定链路特征和飞控类型，目标消息表应该长什么样"。
/// 它不碰连接状态、不发送命令、不认识 Flutter —— 判定"我现在是什么链路"
/// 仍然由 TelemetryProvider 负责，避免两处各写一套链路判定。
///
/// ## 关于 511 的固件差异（2026-11-30 查证源码）
///
/// - ArduPilot 4.x：全量支持，interval < 0 表示关闭。已验证。
/// - INAV：只认 [mavlinkPeriodicMessageFromMessageId] 表内的 13 类消息，
///   表外返回 MAV_RESULT_UNSUPPORTED；上限 50Hz（TELEMETRY_MAVLINK_MAXRATE）。
///   所以 INAV 的计划表必须裁剪，否则每连接一次刷一串拒绝 ACK。
/// - Betaflight：任意 msgId，param2 < 0 表示关闭，单位换算与我们一致。
///   但 BF 的 MAVLink 消息集很小，姿态本就该走 MSP，不在本表讨论范围。
/// - PX4：支持 511，但默认流率还受 MAV_x_MODE 影响，需要真机验证。
class LinkStreamBudget {
  const LinkStreamBudget({
    required this.label,
    required this.attitudeHz,
    required this.plan,
    required this.allowRequestDataStream,
    required this.autopilotFamily,
  });

  /// 日志/诊断用的可读名，例如 `BLE(mtu=512)`。
  final String label;

  /// 姿态（ATTITUDE, msgId 30）目标频率。
  final double attitudeHz;

  /// 完整计划表：msgId → Hz。值为 0 表示关闭（发送 interval = -1）。
  ///
  /// 要留下的消息和频率。表里没有、又在持续往外推的，连接后会关掉，
  /// 所以换飞控也不会多占带宽。
  final Map<int, double> plan;

  /// 是否仍允许发送 REQUEST_DATA_STREAM。
  ///
  /// 该命令会让 ArduPilot 把所有 SRx 流参数重置成同一速率，并触发
  /// `stream_rates_changed()` 按 SR 参数重算每条消息的 interval，
  /// 把 511 设好的精细配置整体冲掉。除 USB 外一律禁止。
  ///
  /// **2026-12-04 更新：USB 也必须禁止。**
  /// 只有 `ArduPlane/GCS_MAVLink_Plane.h` 覆盖了 `persist_streamrates()`
  /// 返回 true（基类 `GCS_MAVLink/GCS.h` 是 false），于是
  /// `handle_request_data_stream()` 走
  /// `streamRates[i].set_and_save_ifchanged(freq)` —— **直接写 EEPROM**。
  /// 现场表现（李闯，AET 固定翼）：客户把 `SR1_RAW_SENS` 改成 10，
  /// 参数页显示已生效，但最多 30 秒内 AGC 的定时器发出
  /// `REQUEST_DATA_STREAM(ALL, 50)`，EEPROM 跟着变回 50，点重启读回来还是 50，
  /// 看起来像"设置不生效"。Mission Planner 不做这种周期性覆盖，所以同一台
  /// 飞机的同一个参数在 MP 里改得好好的。
  ///
  /// 结论：**任何链路都不该发 REQUEST_DATA_STREAM**，一律走 511。
  /// 保留这个字段是为了让「哪条链路还能发」这件事在调用点显式可读，
  /// 目前恒为 false。
  final bool allowRequestDataStream;

  /// 飞控家族，用于决定表内哪些私有 ID 可以出现。
  final AutopilotFamily autopilotFamily;

  bool get isInav => autopilotFamily == AutopilotFamily.inav;

  /// 请求-应答，不是持续遥测。不能因为短时间来了几包就关掉。
  static const Set<int> replyMessageIds = {
    22, // PARAM_VALUE
    39, // MISSION_ITEM
    40, // MISSION_REQUEST
    43, // MISSION_REQUEST_LIST
    44, // MISSION_COUNT
    47, // MISSION_ACK
    51, // MISSION_REQUEST_INT
    73, // MISSION_ITEM_INT
    77, // COMMAND_ACK
    110, // FILE_TRANSFER_PROTOCOL
    111, // TIMESYNC
    148, // AUTOPILOT_VERSION
    191, // MAG_CAL_PROGRESS
    253, // STATUSTEXT
  };

  /// 预算表没点名、又不是回包，就要关掉。表内频率为 0 的已经由预算下发处理。
  static bool shouldSilenceUnlisted(Map<int, double> plan, int messageId) {
    if (messageId <= 0) return false;
    if (plan.containsKey(messageId)) return false;
    if (replyMessageIds.contains(messageId)) return false;
    return true;
  }

  /// 该固件是否会接受这条 511。INAV 只认固定表，其余按标准处理。
  bool acceptsMessageId(int id) {
    if (!isInav) return true;
    return _inavSupportedIds.contains(id);
  }

  /// 计划表裁剪到固件支持的范围，避免每次连接刷一串 DENIED。
  Map<int, double> get effectivePlan => isInav
      ? {
          for (final e in plan.entries)
            if (_inavSupportedIds.contains(e.key)) e.key: e.value,
        }
      : plan;

  /// INAV `mavlinkPeriodicMessageFromMessageId()` 支持的完整集合。
  /// 来源：inav/src/main/mavlink/mavlink_streams.c（2026-11-30 核对）。
  static const Set<int> _inavSupportedIds = {
    0, // HEARTBEAT
    1, // SYS_STATUS
    2, // SYSTEM_TIME
    24, // GPS_RAW_INT
    29, // SCALED_PRESSURE
    30, // ATTITUDE
    33, // GLOBAL_POSITION_INT
    35, // RC_CHANNELS_RAW
    36, // RC_CHANNELS_SCALED
    42, // MISSION_CURRENT
    49, // GPS_GLOBAL_ORIGIN
    65, // RC_CHANNELS
    74, // VFR_HUD
    147, // BATTERY_STATUS
    245, // EXTENDED_SYS_STATE
  };

  /// 按链路与飞控类型解析出目标预算。
  ///
  /// [kind] 链路类型；[autopilot] MAV_AUTOPILOT_* 值；
  /// [mtu] BLE 单包有效载荷（非 BLE 链路忽略）；
  /// [mavType] MAV_TYPE_* 值，用于区分 Plane / Copter 的私有消息（见 11020）；
  /// [paramLoading] 拉参期间专用（只留心跳/系统状态/姿态各 1Hz）；
  /// [overrideAttitudeHz] 用户在"遥测速率"里手动指定的姿态频率。
  static LinkStreamBudget resolve({
    required LinkKind kind,
    required int autopilot,
    int mtu = 512,
    int mavType = 0,
    bool paramLoading = false,
    double? overrideAttitudeHz,
    bool appleBle = false,
  }) {
    final family = AutopilotFamily.of(autopilot);
    final attitude = overrideAttitudeHz ?? defaultAttitudeHz(kind, mtu);

    if (paramLoading) {
      // 不在表里的消息会维持上一轮的速率。只写 {心跳,状态,姿态}=1Hz
      // 时，GPS / 位置 / VFR / 电池仍按 1~5Hz 继续灌。iOS BLE 排水只有
      // 1~2KB/s，这些残流加上 param.pck 会在大约 2KB 处把模块缓冲打满，
      // 然后整包超时、回退逐条。拉参期间把基准表里的每一条都显式关掉，
      // 只留 1Hz 心跳，避免链路被判死。
      final quiet = <int, double>{
        for (final id in _basePlanOf(family, mavType).keys) id: 0,
      };
      // 姿态不在基准表里，平时是按链路另加的。不写 0 就会维持上一轮的 20Hz。
      quiet[30] = 0;
      quiet[62] = 0;
      quiet[87] = 0;
      quiet[0] = 1;
      return LinkStreamBudget(
        label: '${_labelOf(kind)} 拉参',
        attitudeHz: 0,
        plan: quiet,
        allowRequestDataStream: false,
        autopilotFamily: family,
      );
    }

    final plan = Map<int, double>.from(_basePlanOf(family, mavType));
    var liveAttitude = attitude;
    if (appleBle && kind == LinkKind.ble && liveAttitude > 10) {
      // iPhone 实测：姿态 20Hz 时命令应答稳定在 740～850ms，
      // 3D 注入只有 2～4ms。20Hz 已经把模块发送缓冲灌满。
      // 10Hz 的新数据比 20Hz 的旧数据跟手；3D 仍用 INAV 那页插值。
      // 手机当主机改不了连接间隔（CoreBluetooth 没有这个接口，
      // 只有模块固件能请求），能调的就是飞控往外推多少。
      liveAttitude = 10;
    }
    plan[30] = liveAttitude;
    if (appleBle && kind == LinkKind.ble) {
      plan[0] = 1;
      for (final id in plan.keys.toList()) {
        if (id == 0 || id == 30) continue;
        final hz = plan[id]!;
        if (hz > 1) plan[id] = 1;
      }
      // 返航时飞控默认推这两条，各约 6Hz，预算表里原来没有，所以关不掉。
      plan[62] = 0;
      plan[87] = 0;
    }

    return LinkStreamBudget(
      label: _labelOf(kind),
      attitudeHz: liveAttitude,
      plan: plan,
      allowRequestDataStream: false,
      autopilotFamily: family,
    );
  }

  /// 各链路的姿态目标频率。公开给 TelemetryProvider 复用，
  /// 避免 SR 参数路径和 511 路径各算一套、慢慢分叉。
  static double defaultAttitudeHz(LinkKind kind, int mtu) {
    switch (kind) {
      case LinkKind.ble:
        // 门槛不是 270：那是 FTP 整帧（267B）的阈值，被误用到流率判定上，
        // 结果 iOS（固定 185）和 Windows（拿不到真实 MTU）双双掉进 4Hz 分支。
        // ATTITUDE 一帧 40 字节，payload ≥ 64 即可单包发出。
        return mtu >= 64 ? 20.0 : 6.0;
      case LinkKind.spp:
        return 12.0;
      case LinkKind.dtuCloud:
        return 8.0;
      case LinkKind.network:
        return 20.0;
      case LinkKind.usb:
        return 50.0;
    }
  }

  /// 慢速串口的分界波特率。
  ///
  /// `ConnectionType.usb` 同时覆盖两种链路：USB CDC 直连飞控（带宽充足）
  /// 和 USB 转串口接第三方数传（57600 约 50 帧/s）。后者按 USB 直连处理
  /// 会发出 `REQUEST_DATA_STREAM(ALL, 50)`，把每个 SR 组都顶到 50Hz，
  /// 链路立刻饱和 —— 姿态延迟 9~10s，MAVFTP 拉参一个字节都抢不到。
  ///
  /// 460800 是已验证的高速口；115200 及以下按慢速串口走 511 精细预算。
  static const int slowSerialMaxBaud = 115200;

  /// 该 USB 波特率是否应视为"慢速串口"。
  ///
  /// null / 0 表示拿不到真实波特率（USB CDC 直连常见），按高速处理，
  /// 避免把直连飞控误降频。
  static bool isSlowSerialBaud(int? baud) =>
      baud != null && baud > 0 && baud <= slowSerialMaxBaud;

  static String _labelOf(LinkKind kind) {
    switch (kind) {
      case LinkKind.ble:
        return 'BLE';
      case LinkKind.spp:
        return 'SPP';
      case LinkKind.dtuCloud:
        return '4G';
      case LinkKind.network:
        return 'TCP/UDP';
      case LinkKind.usb:
        return 'USB';
    }
  }

  /// 基准计划表。所有数值都来自真机实测，不是拍脑袋：
  ///
  /// - 未在表内的消息会按飞控默认大方发送。实测这台 ArduPlane 4.6.1 上
  ///   RAW_IMU 12.7Hz、SCALED_PRESSURE 12.5Hz、SYSTEM_TIME 12.9Hz、
  ///   WIND 12.6Hz、EKF_STATUS_REPORT 13.3Hz、VIBRATION 14.5Hz，
  ///   六条合计 78.5Hz，占总接收量 100.9Hz 的 78%，把姿态挤在 11.3Hz。
  /// - HEARTBEAT 必须显式给 5Hz：飞行模式文字完全依赖它的 custom_mode，
  ///   默认 1Hz 且链路紧张时会被挤掉，实测切模式后 UI 要等 3.9~11.2 秒。
  /// - 不要出现 110(CAMERA_TRIGGER)、105(HIGHRES_IMU)、111(ALTITUDE)：
  ///   ArduPilot 的 ap_message 表里没有这三个，发 511 会让飞控回 STATUSTEXT
  ///   「No ap_message for mavlink id (105)」。111 是标准里已废弃的 ALTITUDE，
  ///   任何现代固件都不会按流发送；105 的编译开关是
  ///   `HAL_PROGRAM_SIZE_LIMIT_KB > 1024`（1MB 小 Flash 板子直接关掉），
  ///   删掉后交回固件默认即可。
  /// - 11020(AOA_SSA) 更特殊：`mavlink_id_to_ap_message_id()` 里它被
  ///   `#if APM_BUILD_TYPE(APM_BUILD_ArduPlane)` 包着，Copter/Rover/Sub
  ///   上没有这个映射，发过去同样会回「No ap_message」。所以必须判机型。
  static Map<int, double> _basePlanOf(AutopilotFamily family, int mavType) {
    switch (family) {
      case AutopilotFamily.inav:
        return {
          0: 5,
          1: 2,
          24: 1,
          33: 2,
          65: 1,
          74: 2,
          147: 1,
          2: 0,
          29: 0,
          42: 0,
        };
      case AutopilotFamily.px4:
        // PX4 的默认流率由 MAV_x_MODE 控制，这里只做轻量裁剪，
        // 避免误关它特有的必要消息（后续需真机验证）。
        return {0: 5, 1: 2, 24: 1, 33: 2, 65: 1, 74: 2, 147: 1};
      case AutopilotFamily.ardupilot:
      case AutopilotFamily.unknown:
        return {
          0: 5, // HEARTBEAT —— 飞行模式/解锁状态的唯一来源
          1: 2, // SYS_STATUS
          2: 0, // SYSTEM_TIME —— 12.9Hz，界面不显示
          24: 1, // GPS_RAW_INT
          27: 0, // RAW_IMU —— 12.7Hz，飞行界面用不到
          29: 0, // SCALED_PRESSURE —— 12.5Hz
          32: 0, // LOCAL_POSITION_NED
          33: 2, // GLOBAL_POSITION_INT
          36: 0, // SERVO_OUTPUT_RAW
          42: 0, // MISSION_CURRENT
          65: 1, // RC_CHANNELS
          74: 2, // VFR_HUD
          125: 1, // POWER_STATUS
          147: 1, // BATTERY_STATUS
          152: 0, // MEMINFO
          163: 0, // AHRS
          168: 0, // WIND —— 12.6Hz
          193: 0, // EKF_STATUS_REPORT —— 13.3Hz
          241: 0, // VIBRATION —— 14.5Hz
          // AOA_SSA 只在 ArduPlane 存在，且家族判定为 ArduPilot 还不够，
          // 必须再确认机型是固定翼/垂起。unknown 家族一律不发。
          if (family == AutopilotFamily.ardupilot && isPlaneLikeMavType(mavType))
            11020: 0,
        };
    }
  }

  /// MAV_TYPE_* 里属于 ArduPlane 的取值：固定翼与各型垂起。
  /// 判错的代价是飞控回一条「No ap_message」，所以宁可漏发不误发。
  static bool isPlaneLikeMavType(int mavType) {
    switch (mavType) {
      case 1: // FIXED_WING
      case 19: // VTOL_QUADROTOR
      case 20: // VTOL_TRIROTOR
      case 21: // VTOL_RESERVED2
      case 22: // VTOL_RESERVED3
      case 23: // VTOL_RESERVED4
      case 24: // VTOL_RESERVED5
      case 25: // VTOL_RESERVED6
        return true;
      default:
        return false;
    }
  }
}

/// 链路类型。与 ConnectionType 区分：这里只关心带宽特征，不关心传输实现。
enum LinkKind {
  /// BLE（GATT 通知），吞吐受 MTU 与连接间隔约束。
  ble,

  /// 经典蓝牙串口（SPP），带宽约 2Mbps，但多为 MLRS 等低带宽数传桥接。
  spp,

  /// 4G 数传（云端中转），带宽尚可但延迟高、抖动大。
  dtuCloud,

  /// TCP/UDP 直连，带宽充裕。
  network,

  /// USB 直连，带宽充裕且稳定。
  usb,
}

/// 飞控家族。决定计划表里能用哪些私有消息 ID。
enum AutopilotFamily {
  ardupilot,
  px4,
  inav,
  unknown;

  static AutopilotFamily of(int mavAutopilot) {
    switch (mavAutopilot) {
      case 3: // MAV_AUTOPILOT_ARDUPILOTMEGA
        return AutopilotFamily.ardupilot;
      case 12: // MAV_AUTOPILOT_PX4
        return AutopilotFamily.px4;
      case 26: // MAV_AUTOPILOT_INAV
        return AutopilotFamily.inav;
      default:
        return AutopilotFamily.unknown;
    }
  }
}
