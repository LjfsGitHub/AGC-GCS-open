/// ArduPilot 4.x 罗盘槽位参数工具。
///
/// 槽位编号（0/1/2）与参数后缀对应关系：
/// - 槽位 0：无后缀（`COMPASS_DEV_ID`、`COMPASS_USE`、`COMPASS_OFS_X`、`COMPASS_SCALE`）
/// - 槽位 1：后缀 `2`（`COMPASS_DEV_ID2`、`COMPASS_USE2`、`COMPASS_OFS2_X`、`COMPASS_SCALE2`）
/// - 槽位 2：后缀 `3`（`COMPASS_DEV_ID3`、`COMPASS_USE3`、`COMPASS_OFS3_X`、`COMPASS_SCALE3`）
///
/// 注意：存在 `COMPASS_DEV_ID4~8`（未注册额外设备 ID），但可校准实例仍只有前 3 个槽位。
library;

const int kCompassSlotCount = 3;

double? _readDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is bool) return value ? 1.0 : 0.0;
  return double.tryParse(value.toString());
}

int? _readInt(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  if (value is bool) return value ? 1 : 0;
  final s = value.toString().trim();
  return int.tryParse(s) ?? double.tryParse(s)?.toInt();
}

/// 槽位参数名后缀：槽位 0 为空，槽位 1 为 `2`，槽位 2 为 `3`。
String compassSlotSuffix(int slotIndex) {
  if (slotIndex == 0) return '';
  if (slotIndex == 1) return '2';
  if (slotIndex == 2) return '3';
  return '${slotIndex + 1}';
}

/// 槽位设备 ID 参数名（`COMPASS_DEV_ID` / `COMPASS_DEV_ID2` / `COMPASS_DEV_ID3`）。
String compassSlotDevIdParam(int slotIndex) =>
    slotIndex == 0 ? 'COMPASS_DEV_ID' : 'COMPASS_DEV_ID${slotIndex + 1}';

/// 槽位启用参数名（`COMPASS_USE` / `COMPASS_USE2` / `COMPASS_USE3`）。
String compassSlotUseParam(int slotIndex) =>
    slotIndex == 0 ? 'COMPASS_USE' : 'COMPASS_USE${slotIndex + 1}';

/// 槽位内置/外置标记参数名。
///
/// ArduPilot 的命名不一致：第 1 个是 `COMPASS_EXTERNAL`，第 2/3 个是
/// `COMPASS_EXTERN2` / `COMPASS_EXTERN3`（没有 `AL`）。
String compassSlotExternalParam(int slotIndex) {
  if (slotIndex == 0) return 'COMPASS_EXTERNAL';
  if (slotIndex == 1) return 'COMPASS_EXTERN2';
  if (slotIndex == 2) return 'COMPASS_EXTERN3';
  return 'COMPASS_EXTERN${slotIndex + 1}';
}

/// 槽位安装朝向参数名（`COMPASS_ORIENT` / `COMPASS_ORIENT2` / `COMPASS_ORIENT3`）。
String compassSlotOrientParam(int slotIndex) =>
    slotIndex == 0 ? 'COMPASS_ORIENT' : 'COMPASS_ORIENT${slotIndex + 1}';

/// 读取槽位设备 ID；未检测到或值非法返回 0。
int compassSlotDevId(Map<String, dynamic> parameters, int slotIndex) {
  return _readInt(parameters[compassSlotDevIdParam(slotIndex)]) ?? 0;
}

/// 槽位是否启用（COMPASS_USE*）。
///
/// 兼容首个槽位的 bitmask 写法；若固件完全没有 USE 参数则视为启用。
bool compassSlotEnabled(Map<String, dynamic> parameters, int slotIndex) {
  final raw = _readInt(parameters[compassSlotUseParam(slotIndex)]);
  if (raw != null) {
    if (slotIndex == 0) return raw == 1 || (raw & 0x01) != 0;
    return raw == 1;
  }
  final anyUse = parameters.containsKey('COMPASS_USE') ||
      parameters.containsKey('COMPASS_USE2') ||
      parameters.containsKey('COMPASS_USE3');
  return !anyUse;
}

/// 槽位是否为外置罗盘。
///
/// `COMPASS_EXTERNAL` / `COMPASS_EXTERN2` / `COMPASS_EXTERN3`：
/// 0=内置，1=外置，2=强制外置（均 ≥1 视为外置）。
bool compassSlotExternal(Map<String, dynamic> parameters, int slotIndex) {
  return (_readInt(parameters[compassSlotExternalParam(slotIndex)]) ?? 0) > 0;
}

/// 读取槽位安装朝向（COMPASS_ORIENT*）。
int compassSlotOrient(Map<String, dynamic> parameters, int slotIndex) {
  return _readInt(parameters[compassSlotOrientParam(slotIndex)]) ?? 0;
}

/// 槽位是否已有校准数据落盘。
///
/// 只有真正偏离默认值的校准矩阵才算数：
/// - `COMPASS_OFS*_X/Y/Z`（默认 0）任一非 0；
/// - `COMPASS_DIA*`（默认 1.0）偏离单位阵；
/// - `COMPASS_ODI*`（默认 0）非 0；
/// - `COMPASS_SCALE*`（默认 0，0 表示不缩放）为有效且非 1 的缩放值。
///
/// 注意 DIA 的默认值就是 1.0，不能按"非 0 即已校准"判断；
/// SCALE 是标量参数 `COMPASS_SCALE` / `COMPASS_SCALE2` / `COMPASS_SCALE3`，
/// 不是 `COMPASS_SCALE_X`。
bool isCompassSlotCalibrated(Map<String, dynamic> parameters, int slotIndex) {
  if (compassSlotDevId(parameters, slotIndex) <= 0) return false;
  final suffix = compassSlotSuffix(slotIndex);

  final ofsX = _readDouble(parameters['COMPASS_OFS${suffix}_X']) ?? 0.0;
  final ofsY = _readDouble(parameters['COMPASS_OFS${suffix}_Y']) ?? 0.0;
  final ofsZ = _readDouble(parameters['COMPASS_OFS${suffix}_Z']) ?? 0.0;
  const eps2 = 1e-12;
  if (ofsX * ofsX + ofsY * ofsY + ofsZ * ofsZ > eps2) return true;

  final diaX = _readDouble(parameters['COMPASS_DIA${suffix}_X']) ?? 1.0;
  final diaY = _readDouble(parameters['COMPASS_DIA${suffix}_Y']) ?? 1.0;
  final diaZ = _readDouble(parameters['COMPASS_DIA${suffix}_Z']) ?? 1.0;
  const matrixEps = 1e-6;
  if ((diaX - 1.0).abs() > matrixEps ||
      (diaY - 1.0).abs() > matrixEps ||
      (diaZ - 1.0).abs() > matrixEps) {
    return true;
  }

  final odiX = _readDouble(parameters['COMPASS_ODI${suffix}_X']) ?? 0.0;
  final odiY = _readDouble(parameters['COMPASS_ODI${suffix}_Y']) ?? 0.0;
  final odiZ = _readDouble(parameters['COMPASS_ODI${suffix}_Z']) ?? 0.0;
  if (odiX * odiX + odiY * odiY + odiZ * odiZ > eps2) return true;

  final scale = _readDouble(parameters['COMPASS_SCALE$suffix']);
  if (scale != null && scale > 0.0 && (scale - 1.0).abs() > 1e-6) {
    return true;
  }

  return false;
}
