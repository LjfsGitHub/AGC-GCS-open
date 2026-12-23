/// SITL（Software In The Loop）页面模型。
///
/// 依据官方 `tabs/sitl.js`：
/// - `simulators`（第 13-28 行）：X-Plane / RealFlight 两种，端口与输入通道数不同
/// - `stdProfiles`（第 30-79 行）：3 个内置 profile，不可删除
/// - `js/sitl.js` 的 `serialRXProtocolls`（第 5-40 行）：6 组串口预设
/// - `SITLProcess.start()`（`js/sitl.js:104-190`）：命令行参数拼接规则
library;

/// 官方 `simulators` 数组的一项。
class InavSitlSimulator {
  final String name;
  final int port;
  final bool isPortFixed;
  final int inputChannels;

  /// X-Plane 的 4 个通道是固定含义；RealFlight 为 12 个自由通道（官方为 false）。
  final List<String>? fixedChanMap;

  const InavSitlSimulator({
    required this.name,
    required this.port,
    required this.isPortFixed,
    required this.inputChannels,
    this.fixedChanMap,
  });
}

const inavSitlSimulators = <InavSitlSimulator>[
  InavSitlSimulator(
    name: 'X-Plane',
    port: 49001,
    isPortFixed: false,
    inputChannels: 4,
    fixedChanMap: ['Throttle', 'Roll', 'Pitch', 'Yaw'],
  ),
  InavSitlSimulator(
    name: 'RealFlight',
    port: 18083,
    isPortFixed: true,
    inputChannels: 12,
  ),
];

/// 官方 `serialRXProtocolls` 的一项（`js/sitl.js:5-40`）。
class InavSitlSerialProtocol {
  final String name;
  final int baudRate;
  final String stopBits;
  final String parity;

  const InavSitlSerialProtocol({
    required this.name,
    required this.baudRate,
    required this.stopBits,
    required this.parity,
  });
}

const inavSitlSerialProtocols = <InavSitlSerialProtocol>[
  InavSitlSerialProtocol(
      name: 'Flight Controller Proxy',
      baudRate: 115200,
      stopBits: 'One',
      parity: 'None'),
  InavSitlSerialProtocol(
      name: 'SBus', baudRate: 100000, stopBits: 'Two', parity: 'Even'),
  InavSitlSerialProtocol(
      name: 'SBus Fast', baudRate: 200000, stopBits: 'Two', parity: 'Even'),
  InavSitlSerialProtocol(
      name: 'Crossfire/Ghost',
      baudRate: 420000,
      stopBits: 'One',
      parity: 'None'),
  InavSitlSerialProtocol(
      name: 'FPort/IBus/Spektrum/SRXL2/SUMD',
      baudRate: 115200,
      stopBits: 'One',
      parity: 'None'),
  InavSitlSerialProtocol(
      name: 'JETI EX Bus',
      baudRate: 125000,
      stopBits: 'One',
      parity: 'None'),
];

/// SITL 配置档案（对应官方 `stdProfiles` 与 `store['sitlProfiles']` 里的用户档案）。
class InavSitlProfile {
  final String name;
  final String sim;
  final String eepromFileName;

  /// 官方内置的 3 个标准档案不允许删除。
  final bool isStdProfile;
  final bool simEnabled;
  final int port;
  final String ip;
  final bool useImu;

  /// 索引 = 模拟器输入通道序号（0-based），值 = INAV 输出通道。
  ///
  /// 取值域 **0..28**（官方 `getInavChannels()`，`tabs/sitl.js:514-530`）：
  /// `0` = None、`1..12` = Motor 1..12、`13..28` = Servo 1..16。
  /// 不是 1..16 —— 13 以上才是舵机段，官方 `--chanmap` 的 `S<n>` 就是 `value-12`。
  final List<int> channelMap;

  final bool useSerialReceiver;
  final String serialPort;
  final int serialUart;
  final String serialProtocol;
  final int? baudRate;
  final String? stopBits;
  final String? parity;

  const InavSitlProfile({
    required this.name,
    required this.sim,
    required this.eepromFileName,
    this.isStdProfile = false,
    this.simEnabled = false,
    this.port = 49001,
    this.ip = '127.0.0.1',
    this.useImu = false,
    required this.channelMap,
    this.useSerialReceiver = true,
    this.serialPort = '',
    this.serialUart = 3,
    this.serialProtocol = 'SBus',
    this.baudRate,
    this.stopBits,
    this.parity,
  });

  /// 官方 `updateSim()`（`tabs/sitl.js:424-443`）：端口固定的模拟器
  /// （RealFlight）会用 `sim.port` 覆盖档案里的 `port`。内置 RealFlight 档案里
  /// 写的是 49001，而界面上与命令行里必须是 18083。
  InavSitlProfile withSimPortFixed() {
    final sim = inavSitlSimulators.firstWhere(
      (s) => s.name == this.sim,
      orElse: () => inavSitlSimulators.first,
    );
    if (!sim.isPortFixed || port == sim.port) return this;
    return copyWith(port: sim.port);
  }

  InavSitlProfile copyWith({
    String? name,
    String? sim,
    String? eepromFileName,
    bool? isStdProfile,
    bool? simEnabled,
    int? port,
    String? ip,
    bool? useImu,
    List<int>? channelMap,
    bool? useSerialReceiver,
    String? serialPort,
    int? serialUart,
    String? serialProtocol,
    int? baudRate,
    String? stopBits,
    String? parity,
  }) {
    return InavSitlProfile(
      name: name ?? this.name,
      sim: sim ?? this.sim,
      eepromFileName: eepromFileName ?? this.eepromFileName,
      isStdProfile: isStdProfile ?? this.isStdProfile,
      simEnabled: simEnabled ?? this.simEnabled,
      port: port ?? this.port,
      ip: ip ?? this.ip,
      useImu: useImu ?? this.useImu,
      channelMap: channelMap ?? this.channelMap,
      useSerialReceiver: useSerialReceiver ?? this.useSerialReceiver,
      serialPort: serialPort ?? this.serialPort,
      serialUart: serialUart ?? this.serialUart,
      serialProtocol: serialProtocol ?? this.serialProtocol,
      baudRate: baudRate ?? this.baudRate,
      stopBits: stopBits ?? this.stopBits,
      parity: parity ?? this.parity,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'sim': sim,
        'eepromFileName': eepromFileName,
        'isStdProfile': isStdProfile,
        'simEnabled': simEnabled,
        'port': port,
        'ip': ip,
        'useImu': useImu,
        'channelMap': channelMap,
        'useSerialReceiver': useSerialReceiver,
        'serialPort': serialPort,
        'serialUart': serialUart,
        'serialProtocol': serialProtocol,
        'baudRate': baudRate,
        'stopBits': stopBits,
        'parity': parity,
      };

  static InavSitlProfile fromJson(Map<String, dynamic> j) {
    return InavSitlProfile(
      name: (j['name'] ?? 'Unnamed').toString(),
      sim: (j['sim'] ?? 'X-Plane').toString(),
      eepromFileName: (j['eepromFileName'] ?? 'standard-configurator.bin').toString(),
      isStdProfile: j['isStdProfile'] == true,
      simEnabled: j['simEnabled'] == true,
      port: (j['port'] as num?)?.toInt() ?? 49001,
      ip: (j['ip'] ?? '127.0.0.1').toString(),
      useImu: j['useImu'] == true,
      channelMap: (j['channelMap'] as List?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [1, 15, 13, 16],
      useSerialReceiver: j['useSerialReceiver'] != false,
      serialPort: (j['serialPort'] ?? '').toString(),
      serialUart: (j['serialUart'] as num?)?.toInt() ?? 3,
      serialProtocol: (j['serialProtocol'] ?? 'SBus').toString(),
      baudRate: (j['baudRate'] as num?)?.toInt(),
      stopBits: j['stopBits']?.toString(),
      parity: j['parity']?.toString(),
    );
  }
}

/// 官方 `getInavChannels()`（`tabs/sitl.js:514-530`）的取值上限。
///
/// 选项顺序就是**值本身**：0=None、1..12=Motor、13..28=Servo 1..16。
const int inavSitlMaxInavChannel = 28;

/// 官方通道下拉的显示文本（服务端硬编码英文，`tabs/sitl.js:514-530`）。
String inavSitlInavChannelLabel(int value) {
  if (value <= 0) return 'None';
  if (value <= 12) return 'Motor $value';
  return 'Servo ${value - 12}';
}

/// 取第 [index] 个模拟器输入通道的映射值（越界按 0 = 未映射）。
///
/// 官方 `mapping` 是长度 28 的数组，档案里的 `channelMap` 可能更短，
/// `renderChanMapTable()` 直接 `mapping[i]` 会得到 `undefined`（下拉落到首项）。
int inavSitlChannelAt(List<int> map, int index) =>
    (index >= 0 && index < map.length) ? map[index] : 0;

/// 官方 `sitlProfileNew` 的新建模板（`tabs/sitl.js:271-288`）。
///
/// 注意官方新建时**不从当前档案复制**，而是固定 RealFlight + 12 通道表 + SBus：
/// - `sim: 'RealFlight'`
/// - `channelMap: [1, 13, 14, 0 ×9]`
/// - `serialUart: 3`、`serialProtocol: 'SBus'`、`useSerialReceiver: true`
/// - `eepromFileName` = 名字小写、`[^a-z0-9]` 换成 `_` 后加 `.bin`
InavSitlProfile inavSitlNewProfileTemplate({
  required String name,
  String serialPort = '',
}) {
  final eeprom = '${name.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase()}.bin';
  return InavSitlProfile(
    name: name,
    sim: 'RealFlight',
    eepromFileName: eeprom,
    simEnabled: false,
    channelMap: const [1, 13, 14, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    useSerialReceiver: true,
    serialPort: serialPort,
    serialUart: 3,
    serialProtocol: 'SBus',
  );
}

/// 官方 `stdProfiles`（`tabs/sitl.js:30-79`），三项，不可删除。
const inavSitlStdProfiles = <InavSitlProfile>[
  InavSitlProfile(
    name: '[Standard] Configurator',
    sim: 'X-Plane',
    eepromFileName: 'standard-configurator.bin',
    isStdProfile: true,
    simEnabled: false,
    channelMap: [1, 15, 13, 16],
    serialUart: 3,
    serialProtocol: 'SBus',
  ),
  InavSitlProfile(
    name: '[Standard] X-Plane',
    sim: 'X-Plane',
    eepromFileName: 'standard-x-plane.bin',
    isStdProfile: true,
    simEnabled: true,
    channelMap: [1, 15, 13, 16],
    serialUart: 3,
    serialProtocol: 'SBus',
  ),
  InavSitlProfile(
    name: '[Standard] RealFlight Flying Wing',
    sim: 'RealFlight',
    eepromFileName: 'standard-realflight.bin',
    isStdProfile: true,
    simEnabled: true,
    channelMap: [1, 13, 14, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    serialUart: 3,
    serialProtocol: 'SBus',
  ),
];

/// 生成官方 `--chanmap=` 参数值（`tabs/sitl.js:205-217`）。
///
/// 规则：输入通道 `i`（0-based）映射到 INAV 通道 `ch`：
/// - `ch == 0`  → 跳过（不写）
/// - `1..12`    → `M<ch:2>-<i+1:2>`（主通道）
/// - `> 12`     → `S<ch-12:2>-<i+1:2>`（开关通道，S01 = 通道 13）
String inavSitlChannelMapArg(List<int> channelMap) {
  final parts = <String>[];
  for (var i = 0; i < channelMap.length; i++) {
    final ch = channelMap[i];
    if (ch <= 0) continue;
    final pair = '${ch > 12 ? 'S' : 'M'}'
        '${(ch > 12 ? ch - 12 : ch).toString().padLeft(2, '0')}'
        '-'
        '${(i + 1).toString().padLeft(2, '0')}';
    parts.add(pair);
  }
  return parts.join(',');
}
