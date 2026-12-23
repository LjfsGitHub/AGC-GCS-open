/// 蓝牙「飞控搜索」卡片的设备过滤。
///
/// 现场蓝牙环境（办公室 / 车间 / 客户现场）里同时开着空调、电视、音箱、
/// 手环，扫描结果全量铺成卡片会把 AET 飞控淹没 —— 用户在一堆 `midea`
/// 里找不到自己的飞机。
///
/// 这里只回答一个问题：**这个名字像不像 AET 飞控或它的串口透传模块？**
/// 名单外的设备不会被丢弃：连接面板底部还有「搜索其他设备」全量列表，
/// 用户仍然可以连任意蓝牙设备。
library;

/// 广播名里出现这些「词」就认为是 AET 飞控 / 配套模块 / 串口透传桥。
///
/// 按词匹配（前后不是字母数字），避免 `AETNA` 之类误判；大小写不敏感，
/// 同时兼容 `AET_F405_mini_ble` 这种下划线命名。
final List<RegExp> _aetFamilyPatterns = <RegExp>[
  // AET 家族：AET-F405-mini-ble / AET-H743-AIR-spp / AET-405A-SPP / AET-U7
  RegExp(r'(?:^|[^a-z0-9])aet(?:[^a-z0-9]|$)', caseSensitive: false),
  // 配套模块：WYNH-MLRS-SPP
  RegExp(r'(?:^|[^a-z0-9])(?:mlrs|wynh)(?:[^a-z0-9]|$)',
      caseSensitive: false),
  // 旧型号裸名（早期固件只广播 405MINI）
  RegExp(r'405\s*-?\s*mini', caseSensitive: false),
  // 常见串口透传桥出厂名：飞控换过 BT 模块后广播名就是这些
  RegExp(r'(?:^|[^a-z0-9])hc-?0[56](?:[^a-z0-9]|$)', caseSensitive: false),
  // 显式 SPP 标识：双模飞控的经典蓝牙端、SPP 透传模块
  RegExp(r'(?:^|[^a-z0-9])spp(?:[^a-z0-9]|$)', caseSensitive: false),
];

/// 零宽字符 / 首尾空白清理，与连接面板里的名称清洗保持一致。
String normalizeBluetoothDeviceName(String raw) => raw
    .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF\u200E\u200F]'), '')
    .trim();

/// 该蓝牙广播名是否属于 AET 飞控（含配套模块 / 串口透传桥）。
///
/// 只做「像不像」判断，不做白名单精确匹配 —— 固件版本不同，广播名会带
/// `-ble` / `-spp` / `-AIR` / 序列号等后缀。
bool isAetFlightControllerBluetoothName(String rawName) {
  final name = normalizeBluetoothDeviceName(rawName);
  if (name.isEmpty) return false;
  return _aetFamilyPatterns.any((p) => p.hasMatch(name));
}

/// 蓝牙搜索「飞控 / 已保存设备」卡片视图是否展示某个扫描结果。
///
/// 2026-12-18 实机反馈：新卡片视图对 Classic（SPP）也套了 AET 名称白名单，
/// 而 SPP 模块出厂广播名常是 `BluetoothV4.0` / 自定义名 → 搜索界面永远
/// 看不到 SPP 设备。规则改为：
/// - 已保存过的设备（真正连接成功且通过协议确认）：一律展示；
/// - 经典蓝牙（SPP）扫描结果：一律展示（数量少，且不进白名单就找不到）；
/// - BLE 扫描结果：才用 AET 飞控家族名称过滤，挡掉耳机/手环/电视噪声。
bool isVisibleInBluetoothFlightControllerCards({
  required String name,
  required bool isClassic,
  bool alreadySaved = false,
}) {
  final normalized = normalizeBluetoothDeviceName(name);
  if (normalized.isEmpty) return false;
  if (alreadySaved || isClassic) return true;
  return isAetFlightControllerBluetoothName(normalized);
}
