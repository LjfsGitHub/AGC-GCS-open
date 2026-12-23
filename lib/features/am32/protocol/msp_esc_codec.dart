import 'dart:typed_data';

/// MSP v1 encode/parse aligned with @am32/serial-msp.
abstract final class Am32MspEscCodec {
  static int crc8DvbS2(Uint8List data, int start, int end) {
    var crc = 0;
    for (var i = start; i < end; i++) {
      crc ^= data[i];
      for (var bit = 0; bit < 8; bit++) {
        if ((crc & 0x80) != 0) {
          crc = ((crc << 1) & 0xFF) ^ 0xD5;
        } else {
          crc = (crc << 1) & 0xFF;
        }
      }
    }
    return crc;
  }

  static Uint8List encodeV1(int command, Uint8List payload) {
    final out = Uint8List(6 + payload.length);
    out[0] = 0x24; // $
    out[1] = 0x4D; // M
    out[2] = 0x3C; // <
    out[3] = payload.length;
    out[4] = command;
    var checksum = out[3] ^ out[4];
    for (var i = 0; i < payload.length; i++) {
      out[5 + i] = payload[i];
      checksum ^= payload[i];
    }
    out[5 + payload.length] = checksum;
    return out;
  }

  static Am32MspParsedFrame? tryParseOne(Uint8List data) {
    var state = 0;
    var messageLengthExpected = 0;
    var messageChecksum = 0;
    var messageLengthReceived = 0;
    int? command;
    final payload = <int>[];

    for (final char in data) {
      switch (state) {
        case 0:
          if (char == 0x24) state = 1;
          break;
        case 1:
          state = char == 0x4D ? 2 : 0;
          break;
        case 2:
          if (char == 0x3C || char == 0x3E || char == 0x21) {
            state = 3;
          } else {
            state = 0;
          }
          break;
        case 3:
          messageLengthExpected = char;
          messageChecksum = char;
          messageLengthReceived = 0;
          payload.clear();
          state = 4;
          break;
        case 4:
          command = char;
          messageChecksum ^= char;
          state = messageLengthExpected > 0 ? 5 : 6;
          break;
        case 5:
          payload.add(char);
          messageChecksum ^= char;
          messageLengthReceived++;
          if (messageLengthReceived >= messageLengthExpected) state = 6;
          break;
        case 6:
          if (messageChecksum == char && command != null) {
            return Am32MspParsedFrame(
              command: command,
              payload: Uint8List.fromList(payload),
            );
          }
          break;
      }
    }
    return null;
  }

  /// Scan buffer for first complete MSP v1 response frame.
  static Am32MspParsedFrame? findFrame(Uint8List buffer) {
    for (var start = 0; start < buffer.length; start++) {
      if (buffer[start] != 0x24) continue;
      final slice = buffer.sublist(start);
      final frame = tryParseOne(slice);
      if (frame != null) return frame;
    }
    return null;
  }
}

class Am32MspParsedFrame {
  final int command;
  final Uint8List payload;

  const Am32MspParsedFrame({required this.command, required this.payload});
}
