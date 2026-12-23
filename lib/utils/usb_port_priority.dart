import 'usb_port_classifier.dart';

/// USB 串口在「端口」下拉里的展示优先级。
///
/// ## 为什么需要排序
///
/// Windows 枚举出来的是**这台机器上所有** COM 口，顺序按驱动注册先后，
/// 与「是不是飞控」完全无关。实测一台开发机上是：
///
/// ```
/// COM5  (蓝牙链接上的标准串行)      ← 手机蓝牙 SPP 留下的残影
/// COM3  (蓝牙链接上的标准串行)
/// COM4  (蓝牙链接上的标准串行)
/// COM22 (Betaflight STM32F405)      ← 真正的飞控，排在最后
/// ```
///
/// 用户点开下拉第一眼看到的全是蓝牙残影，很容易选错口连不上，
/// 或者以为「软件没识别出飞控」。所以飞控相关的口必须先排到最上面。
///
/// ## 为什么「飞控名」经常不对
///
/// 名字不是我们编的，是 Windows 从 USB 描述符 / 驱动 INF 里读出来的：
///
/// 1. `Win32_PnPEntity.Name` 取的是**驱动注册的友好名**，不是飞控型号。
///    装的是 STM32 通用 CDC 驱动，名字就固定是
///    `STMicroelectronics Virtual COM Port`，与这块板子是谁无关。
/// 2. 只有固件把 USB `iProduct` 字符串写成具体名字（ArduPilot / Betaflight /
///    AET-xxx），Windows 才会把那个名字带出来。同一块 H743，刷 ArduPilot 官方
///    固件显示 `ArduPilot`，刷板厂固件可能显示 `USB 串行设备`。
/// 3. 板名（AET-H743-Basic 之类）真正唯一的来源是**连上之后**飞控发的
///    STATUSTEXT 板名行，只能在连接后缓存到 `usb_port_fc_names`。
///    所以「第一次插入、还没连过」时，下拉里必然是驱动名。
/// 4. 缓存按 COM 号存，而同一块板换个 USB 口就可能从 COM22 变成 COM5，
///    换了号就查不到旧名字 —— 这也是「上次还是对的，这次又变成驱动名」的原因。
///
/// 本文件只做**判断与排序**，不改设备本身的数据。
enum UsbPortTier {
  /// 已确认是飞控（描述/型号关键词命中，或连过并缓存了板名）。
  flightController,

  /// 原生 USB CDC（STM32 / pid.codes / RP2040 等）：几乎一定是飞控，
  /// 只是固件没写产品名，所以显示的是驱动名。
  nativeCdc,

  /// USB 转串口桥（CP210x / CH340 / FTDI…）：后面可能是数传、GPS、舵机测试板。
  bridge,

  /// 判不出来。
  unknown,

  /// 虚拟串口对（com0com 等）—— 不是硬件。
  virtualPort,

  /// ArduPilot SLCAN（CAN 适配接口）：名字里带 ArduPilot，但说的不是
  /// MAVLink，连上去只会一直等不到遥测，必须降权并明确标注。
  slcan,

  /// 蓝牙 SPP 串口：既不是飞控也不是数传，最容易误导用户。
  bluetooth,
}

abstract final class UsbPortPriority {
  UsbPortPriority._();

  /// 飞控/开源固件的关键词（按**词首**匹配，命中即视为飞控）。
  ///
  /// 覆盖三类：
  /// - 固件名：ardupilot / px4 / betaflight / inav / chibios / mavlink
  /// - 板厂与板型：aet / pixhawk / holybro / cube / cuav / mro / matek /
  ///   speedybee / hglrc / diatone / 3dr / fmu
  /// - 芯片族：stm32 / at32 / gd32（见 [_chipPattern]）
  ///
  /// 用「词首」而不是 `contains`：`contains('aet')` 会把任意含 aet 的英文单词
  /// 判成 AET 飞控（例如 `aerated`），而 `\baet` 只命中 `AET405MINI`
  /// 这类真正以 AET 开头、后面直接跟型号的写法。
  static const List<String> flightControllerKeywords = [
    'ardupilot',
    'ardurover',
    'arduplane',
    'arducopter',
    'ardusub',
    'px4',
    'betaflight',
    'inav',
    'chibios',
    'mavlink',
    'aet',
    'pixhawk',
    'holybro',
    'cubepilot',
    'cube',
    'cuav',
    'mro',
    'matek',
    'speedybee',
    'hglrc',
    'diatone',
    '3dr',
    'fmu',
  ];

  static final RegExp _fcKeywordPattern = RegExp(
    r'\b(?:' + flightControllerKeywords.join('|') + r')',
    caseSensitive: false,
  );

  /// 芯片族名单独判断，避免 `mro` / `cube` 这类短词误伤。
  static final RegExp _chipPattern = RegExp(
    r'\b(stm32|at32|gd32)\b',
    caseSensitive: false,
  );

  /// 只看驱动名的「通用标签」——出现这些说明系统根本没告诉我们板子型号。
  ///
  /// 这些字符串**不能**当飞控型号展示，否则用户会以为软件认错了型号。
  static const List<String> genericDriverLabels = [
    'stmicroelectronics virtual com port',
    'virtual com port',
    'usb 串行设备',
    'usb serial device',
    'usb serial port',
    'usb-serial',
    'com0com',
    'serial port emulator',
    'communications port',
    '标准串行',
    '蓝牙链接上的标准串行',
    'bluetooth link',
    'bluetooth serial',
    'ardupilot chibios',
  ];

  /// 蓝牙串口特征（`type` 字段或描述）。
  static bool isBluetoothPort(Map<String, dynamic> device) {
    final type = (device['type'] ?? '').toString();
    if (type == '蓝牙' || type.toLowerCase() == 'bluetooth') return true;
    final text = _jointText(device).toLowerCase();
    return text.contains('bluetooth') ||
        text.contains('蓝牙') ||
        text.contains('bth') ||
        text.contains('bthenum');
  }

  /// 是不是「只知道是哪种驱动、不知道是哪块板」。
  static bool isGenericDriverLabel(String label) {
    final n = label.trim().toLowerCase();
    if (n.isEmpty) return true;
    return genericDriverLabels.any((k) => n.contains(k));
  }

  /// 描述里是否出现飞控关键词。
  static bool looksLikeFlightControllerText(String text) {
    if (text.isEmpty) return false;
    if (isSlcanText(text)) return false;
    if (_fcKeywordPattern.hasMatch(text)) return true;
    return _chipPattern.hasMatch(text);
  }

  /// 是否是 ArduPilot 的 SLCAN（CAN）接口。
  ///
  /// 实测复合设备会同时暴露 `ArduPilot MAVLink (COM13)` 与
  /// `ArduPilot SLCAN (COM14)`；后者不是 MAVLink，但含 `ardupilot`
  /// 关键词，之前和 MAVLink 口同档、只按 COM 号排，可能排到第一位。
  static bool isSlcanText(String text) {
    return text.toLowerCase().contains('slcan');
  }

  static bool isSlcanPort(Map<String, dynamic> device) {
    return isSlcanText(_jointText(device));
  }

  /// 缓存下来的「板名」是否可信。
  ///
  /// 历史版本曾把驱动名当板名写进 `usb_port_fc_names`（实测本机有
  /// `"COM3":"USB-SERIAL CH340"`、`"COM8":"STMicroelectronics Virtual COM Port"`），
  /// 只要缓存非空就被当成飞控，结果 CH340 数传口反而排在真正 CDC 前面。
  static bool isUsableCachedFcName(String? name) {
    final n = (name ?? '').trim();
    if (n.isEmpty) return false;
    if (isGenericDriverLabel(n)) return false;
    if (RegExp(r'^COM\d+$', caseSensitive: false).hasMatch(n)) return false;
    return true;
  }

  /// 判定端口属于哪一档。
  ///
  /// [cachedFcName] 是本机缓存过的板名（连过一次才知道）；必须是真实板名
  /// （[isUsableCachedFcName]），且设备本身不是 USB 转串口桥，才抬成飞控档。
  /// 桥后面可能接数传，从 USB 侧看不是飞控直连，不能压过原生 CDC。
  static UsbPortTier tierOf(
    Map<String, dynamic> device, {
    String? cachedFcName,
  }) {
    if (isBluetoothPort(device)) return UsbPortTier.bluetooth;

    final portId = _portId(device);
    final text = _jointText(device);
    final lower = text.toLowerCase();

    // SLCAN 必须排在缓存板名/关键词之前：它是 CAN 口，不能当飞控。
    if (isSlcanText(text)) return UsbPortTier.slcan;

    if (lower.contains('com0com') ||
        lower.contains('serial port emulator') ||
        lower.contains('emulator')) {
      return UsbPortTier.virtualPort;
    }

    final kind = UsbPortClassifier.classify(
      vendorId: _asInt(device['vendorId'] ?? device['vendorID']),
      productId: _asInt(device['productId'] ?? device['productID']),
      description: text,
    );

    // USB 转串口桥（CH340/CP210x/FTDI…）永远不升档：哪怕描述或缓存里
    // 带了飞控名字，也只有后面接的数传/飞控，不是 USB 直连。
    if (kind == UsbPortKind.uartBridge) return UsbPortTier.bridge;

    if (isUsableCachedFcName(cachedFcName)) {
      return UsbPortTier.flightController;
    }

    if (looksLikeFlightControllerText(text)) {
      return UsbPortTier.flightController;
    }

    // 型号名里明确写了 AET（板厂私有命名），上面关键词已覆盖，这里兜底。
    if (RegExp(r'\bAET[- ]?[A-Za-z0-9]').hasMatch(portId)) {
      return UsbPortTier.flightController;
    }

    switch (kind) {
      case UsbPortKind.nativeCdc:
        return UsbPortTier.nativeCdc;
      case UsbPortKind.uartBridge:
        return UsbPortTier.bridge;
      case UsbPortKind.unknown:
        return UsbPortTier.unknown;
    }
  }

  /// 排序权重：越小越靠前。
  static int rankOf(UsbPortTier tier) {
    switch (tier) {
      case UsbPortTier.flightController:
        return 0;
      case UsbPortTier.nativeCdc:
        return 1;
      case UsbPortTier.bridge:
        return 2;
      case UsbPortTier.unknown:
        return 3;
      case UsbPortTier.virtualPort:
        return 4;
      case UsbPortTier.slcan:
        return 5;
      case UsbPortTier.bluetooth:
        return 6;
    }
  }

  /// 该端口是否可以当作「已确认的飞控口」保留默认选中 / 自动连接。
  ///
  /// 只有飞控档（描述/缓存命中飞控）与原生 CDC 档（STM32/pid.codes 等）算数；
  /// 蓝牙 SPP、SLCAN、串口桥、未知、虚拟串口都不算。
  static bool isTrustedFlightControllerPort(
    Map<String, dynamic> device, {
    String? cachedFcName,
  }) {
    final tier = tierOf(device, cachedFcName: cachedFcName);
    return tier == UsbPortTier.flightController ||
        tier == UsbPortTier.nativeCdc;
  }

  /// 自动选中端口用的分数：越大越优先。
  static int autoSelectScore(
    Map<String, dynamic> device, {
    String? cachedFcName,
  }) {
    final tier = tierOf(device, cachedFcName: cachedFcName);
    switch (tier) {
      case UsbPortTier.flightController:
        // 有可信缓存板名比只靠关键词更可信。
        return isUsableCachedFcName(cachedFcName) ? 120 : 100;
      case UsbPortTier.nativeCdc:
        return 80;
      case UsbPortTier.bridge:
        return 40;
      case UsbPortTier.unknown:
        return 20;
      case UsbPortTier.virtualPort:
        return 5;
      case UsbPortTier.slcan:
        return 2;
      case UsbPortTier.bluetooth:
        return 0;
    }
  }

  /// 稳定排序：先按档位，同档按 COM 号（数字）升序，再按原始名。
  ///
  /// 不修改传入的 list，返回新列表。
  static List<Map<String, dynamic>> sortDevices(
    List<Map<String, dynamic>> devices, {
    String? Function(Map<String, dynamic> device)? cachedFcNameOf,
  }) {
    final indexed = <_IndexedDevice>[];
    for (var i = 0; i < devices.length; i++) {
      final device = devices[i];
      final cached = cachedFcNameOf?.call(device);
      final tier = tierOf(device, cachedFcName: cached);
      indexed.add(
        _IndexedDevice(
          device: device,
          rank: rankOf(tier),
          comNumber: _comNumber(_portId(device)),
          name: _portId(device).toUpperCase(),
          originalIndex: i,
        ),
      );
    }
    indexed.sort((a, b) {
      if (a.rank != b.rank) return a.rank.compareTo(b.rank);
      if (a.comNumber != b.comNumber) return a.comNumber.compareTo(b.comNumber);
      final byName = a.name.compareTo(b.name);
      if (byName != 0) return byName;
      return a.originalIndex.compareTo(b.originalIndex);
    });
    return [for (final e in indexed) e.device];
  }

  /// 该端口是否值得在标签里额外标注「飞控 CDC」。
  static bool needsFlightControllerHint(
    Map<String, dynamic> device, {
    String? cachedFcName,
  }) {
    if (isUsableCachedFcName(cachedFcName)) return false;
    return tierOf(device) == UsbPortTier.nativeCdc;
  }

  static String _jointText(Map<String, dynamic> device) {
    final parts = <String>[
      (device['description'] ?? '').toString(),
      (device['productName'] ?? '').toString(),
      (device['manufacturerName'] ?? '').toString(),
      (device['manufacturer'] ?? '').toString(),
    ];
    return parts.where((e) => e.isNotEmpty).join(' ').trim();
  }

  static String _portId(Map<String, dynamic> device) =>
      (device['name'] ?? device['deviceName'] ?? device['path'] ?? '')
          .toString()
          .trim();

  static int _comNumber(String portId) {
    final m = RegExp(r'(\d+)\s*$').firstMatch(portId);
    if (m == null) return 1 << 20;
    return int.tryParse(m.group(1)!) ?? (1 << 20);
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  /// 几乎只可能是飞控的原生 CDC 厂商。
  ///
  /// 用于「自动连接」的最后一层兜底：这些 VID 的 CDC 设备后面基本就是飞控
  /// （板厂刷了自家固件、USB iProduct 只写「USB 串行设备」时 QGC 的
  /// usb_board_info.json 完全匹配不到）。
  ///
  /// **故意不含 0x2E8A（RP2040）/ 0x1FC9（NXP）**：树莓派 Pico、各类 NXP
  /// 开发板也会暴露 CDC，若在这里放行，自动连接会反复去连一块根本不说
  /// MAVLink 的板子，每秒重试一次，日志和用户体验都很糟。
  static const Set<int> strongFlightControllerVids = {
    0x0483, // STMicroelectronics
    0x1209, // pid.codes（ArduPilot / PX4）
    0x26AC, // 3DR / Pixhawk
    0x3162, // Holybro
    0x2DAE, // Hex / ProfiCNC
  };

  /// 该端口是否可以按「几乎确定是飞控」处理（自动连接兜底用）。
  static bool isLikelyFlightControllerCdc(
    Map<String, dynamic> device, {
    String? cachedFcName,
  }) {
    if (isBluetoothPort(device)) return false;
    final tier = tierOf(device, cachedFcName: cachedFcName);
    if (tier == UsbPortTier.flightController) return true;
    if (tier != UsbPortTier.nativeCdc) return false;
    final vid = _asInt(device['vendorId'] ?? device['vendorID']);
    return strongFlightControllerVids.contains(vid);
  }

  /// 序列号里这些是「固件没写」的占位值，多块板会完全一样，不能当唯一键。
  ///
  /// 实测样本：`USB\VID_0483&PID_5740\0X8000000` —— 这是 STM32 默认的
  /// USB 序列号描述（本质是 0x08000000 Flash 基址），同一型号的板子都一样。
  /// 拿它做指纹会把 A 板的板名显示到 B 板上，比按 COM 号更糟。
  static final RegExp _serialPlaceholderPattern = RegExp(
    r'^(0+|[1-9a-f]0+|0x0+)$',
    caseSensitive: false,
  );

  /// 硬件指纹：`VID_PID_序列号`。序列号不可用时返回 null（调用方退回 COM 号）。
  static String? deviceFingerprint(Map<String, dynamic> device) {
    final vid = _asInt(device['vendorId'] ?? device['vendorID']);
    final pid = _asInt(device['productId'] ?? device['productID']);
    if (vid <= 0) return null;
    var serial = (device['serialNumber'] ?? '').toString().trim();
    if (serial.isEmpty) return null;
    // 去掉 `&0` 之类的复合设备实例后缀。
    serial = serial.replaceAll(RegExp(r'&.*$'), '').trim();
    if (serial.isEmpty) return null;
    final hexBody =
        serial.replaceFirst(RegExp(r'^0x', caseSensitive: false), '');
    if (_serialPlaceholderPattern.hasMatch(hexBody)) return null;
    // 太短（3 个字符以内）不可能唯一，宁可退回 COM 号。
    if (hexBody.length <= 3) return null;
    return '${vid}_${pid}_${serial.toUpperCase()}';
  }
}

class _IndexedDevice {
  _IndexedDevice({
    required this.device,
    required this.rank,
    required this.comNumber,
    required this.name,
    required this.originalIndex,
  });

  final Map<String, dynamic> device;
  final int rank;
  final int comNumber;
  final String name;
  final int originalIndex;
}
