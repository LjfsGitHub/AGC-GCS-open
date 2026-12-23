import 'dart:typed_data';

/// MSP_API_VERSION (code=1) 响应 payload 是否像真 INAV/Betaflight 设备。
///
/// MAVLink 噪声偶发凑出 `$M>`+code=1 帧，但 payload 通常不符合 API 版本结构。
bool isPlausibleMspApiVersionPayload(Uint8List payload) {
  if (payload.length < 3) return false;
  final mspProto = payload[0] & 0xFF;
  if (mspProto > 10) return false;
  final major = payload[1] & 0xFF;
  final minor = payload[2] & 0xFF;
  if (major == 0 && minor == 0) return false;
  if (major > 20) return false;
  if (minor > 99) return false;
  return true;
}
