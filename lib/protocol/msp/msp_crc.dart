/// MSP 校验算法集合
///
/// - MSPv1: 1字节 XOR 校验
/// - MSPv2: CRC8-DVB-S2 (poly=0xD5, init=0x00)

int mspV1XorChecksum(Iterable<int> bytes) {
  var c = 0;
  for (final b in bytes) {
    c ^= (b & 0xFF);
  }
  return c & 0xFF;
}

int crc8DvbS2(int crc, int ch) {
  var c = (crc ^ (ch & 0xFF)) & 0xFF;
  for (var i = 0; i < 8; i++) {
    if ((c & 0x80) != 0) {
      c = ((c << 1) & 0xFF) ^ 0xD5;
    } else {
      c = (c << 1) & 0xFF;
    }
  }
  return c & 0xFF;
}

int crc8DvbS2Of(Iterable<int> bytes, {int init = 0}) {
  var crc = init & 0xFF;
  for (final b in bytes) {
    crc = crc8DvbS2(crc, b);
  }
  return crc & 0xFF;
}
