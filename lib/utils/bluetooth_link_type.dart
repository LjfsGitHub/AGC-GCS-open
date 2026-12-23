/// 蓝牙链路类型判定工具。
///
/// 双模飞控（例如 AET-F405-mini）会用**同一个 MAC 地址**同时广播
/// `xxx-ble`（LE）与 `xxx-spp`（BR/EDR）。所以不能仅凭 remoteId 是不是
/// MAC 来区分 BLE / SPP —— Android 上 flutter_blue_plus 的 BLE remoteId
/// 恰好就是 MAC。判定必须优先依赖「来源信息」（扫描结果、卡片持久化记录、
/// 最近一次链路快照），只有这些信息全部缺失时才回退到设备名与 id 形态。
library;

/// 链路类型；[BluetoothLinkKind.unknown] 表示信息不足，由调用方兜底。
enum BluetoothLinkKind { ble, classic, unknown }

/// 解析扫描结果 / 持久化记录里的类型字符串。
BluetoothLinkKind parseBluetoothLinkKind(String? raw) {
  final value = (raw ?? '').trim().toLowerCase();
  if (value == 'ble' || value == 'le') return BluetoothLinkKind.ble;
  if (value == 'classic' || value == 'spp' || value == 'bredr') {
    return BluetoothLinkKind.classic;
  }
  return BluetoothLinkKind.unknown;
}

final RegExp _bleNameSuffix =
    RegExp(r'(?:^|[-_\s])ble$', caseSensitive: false);
final RegExp _classicNameSuffix =
    RegExp(r'(?:^|[-_\s])(?:spp|classic|bt)$', caseSensitive: false);
final RegExp _uuidRemoteId = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);
final RegExp _macRemoteId = RegExp(
  r'^([0-9a-f]{2}[:-]){5}[0-9a-f]{2}$',
  caseSensitive: false,
);

/// 解析一条设备记录该走 BLE 还是经典蓝牙（SPP）。
///
/// 优先级：
/// 1. [persistedLinkType]：卡片/持久化里明确记录的类型，最可信；
/// 2. 设备名后缀 `-ble` / `-spp`（设备自身标识，比"上次连了哪种"可靠）；
/// 3. 最近一次链路快照（[lastLinkIsClassic]），仅在
///    [lastLinkDeviceId] 与 [id] 一致时生效，避免串到另一台设备；
/// 4. Darwin / Windows 的 UUID 形式 remoteId 视为 BLE；
/// 5. 其余（含 Android 标准 MAC）返回 [BluetoothLinkKind.unknown]。
///
/// 关键修复：旧逻辑把「MAC 格式的 id」一律判为经典蓝牙，导致 Android 上
/// 所有已保存的 BLE 设备在重启后点卡片都会走 SPP 的 createBond() 配对。
BluetoothLinkKind resolveBluetoothLinkKind({
  String? persistedLinkType,
  String? lastLinkDeviceId,
  bool? lastLinkIsClassic,
  String name = '',
  String id = '',
}) {
  // 1) 设备名后缀优先于一切持久化状态。
  //
  // 双模飞控（AET-405A 这类）BLE / SPP 共用一个 MAC：用户上次若用
  // "-spp" 连过，持久化和 lastBluetoothLink 都会记成 classic，
  // 于是 "-ble" 卡片也会被送去走 SPP createBond —— 实测要白等 10 秒
  // 连接失败后才回退 BLE。设备名是设备自身的标识，比"上次连了哪种"可靠。
  final trimmedName = name.trim();
  if (_bleNameSuffix.hasMatch(trimmedName)) return BluetoothLinkKind.ble;
  if (_classicNameSuffix.hasMatch(trimmedName)) {
    return BluetoothLinkKind.classic;
  }

  // 2) 卡片/扫描结果里明确记录的类型
  final explicit = parseBluetoothLinkKind(persistedLinkType);
  if (explicit != BluetoothLinkKind.unknown) return explicit;

  final lastId = (lastLinkDeviceId ?? '').trim().toUpperCase();
  final currentId = id.trim().toUpperCase();
  if (lastLinkIsClassic != null && lastId.isNotEmpty && lastId == currentId) {
    return lastLinkIsClassic
        ? BluetoothLinkKind.classic
        : BluetoothLinkKind.ble;
  }

  final trimmedId = id.trim();
  if (_uuidRemoteId.hasMatch(trimmedId)) return BluetoothLinkKind.ble;
  if (_macRemoteId.hasMatch(trimmedId)) {
    return BluetoothLinkKind.unknown;
  }
  return BluetoothLinkKind.unknown;
}
