import 'dart:typed_data';

import '../am32_failure.dart';
import '../model/mcu_info.dart';
import '../protocol/four_way_codec.dart';
import 'am32_serial_link.dart';
import 'settings_codec.dart';

/// USB direct connection to AM32 ESC (BLHeli direct protocol).
class Am32DirectClient {
  Am32DirectClient(this._link, {this.log, this.logError});

  final Am32SerialLink _link;
  final void Function(String)? log;
  final void Function(Object)? logError;

  static const goodAck = 0x30;

  static int _makeCrc(List<int> buffer) {
    var crc = 0xFFFF;
    for (final b in buffer) {
      crc ^= b;
      for (var j = 0; j < 8; j++) {
        final odd = crc & 0x0001;
        crc = crc >> 1;
        if (odd != 0) crc ^= 0xA001;
      }
    }
    return crc;
  }

  Future<Uint8List?> _writeCommand(
    int command, {
    int address = 0,
    Uint8List? payload,
    Duration timeout = const Duration(milliseconds: 2000),
  }) async {
    final buffer = <int>[command];
    switch (command) {
      case 0xFF:
        buffer.addAll([0x00, (address >> 8) & 0xFF, address & 0xFF]);
        break;
      case 0x03:
        buffer.add(payload![0]);
        break;
      case 0xFE:
        final size = payload![0];
        buffer.addAll([0x00, 0x00, size == 256 ? 0 : size]);
        break;
      case 0x04:
        buffer.clear();
        buffer.addAll(payload!);
        break;
      case 0x01:
        buffer.add(0x01);
        break;
      default:
        break;
    }
    final crc = _makeCrc(buffer);
    buffer.add(crc & 0xFF);
    buffer.add((crc >> 8) & 0xFF);

    final sentLen = buffer.length;
    final response = await _link.transact(
      Uint8List.fromList(buffer),
      timeout: timeout,
      hasCompleteResponse: (b) => b.length > sentLen,
    );
    if (response.length <= sentLen) return null;
    return response.sublist(sentLen);
  }

  Future<Am32EscInfo> init() async {
    final init = Uint8List.fromList([
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0x0D,
      0x42,
      0x4C,
      0x48,
      0x65,
      0x6C,
      0x69,
      0xF4,
      0x7D,
    ]);
    _link.drainRx();
    final ok = await _link.write(init);
    if (!ok) throw const Am32Failure(Am32Msg.directInitWriteFailed);
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while (DateTime.now().isBefore(deadline)) {
      if (_link.rxSnapshot.length > init.length) break;
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    final full = _link.rxSnapshot;
    if (full.length <= init.length) {
      throw const Am32Failure(Am32Msg.directInitNoResponse);
    }
    final infoBuffer = full.sublist(init.length);
    if (infoBuffer.length < 8) {
      throw const Am32Failure(Am32Msg.directInitShortResponse);
    }

    final message = FourWayResponse(
      command: 0,
      address: 0,
      ack: 0,
      checksum: (infoBuffer[6 + 1] << 8) | infoBuffer[7 + 1],
      params: Uint8List.fromList(infoBuffer.sublist(4, 8)),
    );
    var info = am32EscInfoFromFourWayParams(message.params);
    info.meta.input = infoBuffer[3];
    info.meta.signature = (infoBuffer[4] << 8) | infoBuffer[5];

    final mcu = Am32McuRegistry.getVariant(info.meta.signature);
    info.layoutSize = Am32McuRegistry.layoutSize;
    final settingsArray = await readChunked(mcu.eepromOffset, info.layoutSize);
    final layoutRev = settingsArray.length > 1 ? settingsArray[1] : 0;
    info.settings =
        Am32SettingsCodec.bufferToSettings(settingsArray, layoutRev);
    info.settingsBuffer = settingsArray;
    info.displayName = info.meta.fileName ?? mcu.name;
    info.firmwareName = info.firmwareVersionLabel;
    return info;
  }

  Future<Uint8List> readChunked(int address, int expected) async {
    final ack = await _writeCommand(0xFF, address: address);
    if (ack == null || ack.isEmpty || ack[0] != goodAck) {
      throw const Am32Failure(Am32Msg.directSetAddressFailed);
    }
    final part = await _writeCommand(
      0x03,
      payload: Uint8List.fromList([expected == 256 ? 0 : expected]),
    );
    if (part == null) throw const Am32Failure(Am32Msg.directReadFailed);
    return Uint8List.fromList(part);
  }

  Future<void> writeChunked(int address, Uint8List payload) async {
    final setAddress = await _writeCommand(0xFF, address: address);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (setAddress == null || setAddress.isEmpty || setAddress[0] != goodAck) {
      throw const Am32Failure(Am32Msg.directSetAddressWriteFailed);
    }
    await _writeCommand(
      0xFE,
      payload: Uint8List.fromList([
        payload.length == 256 ? 0 : payload.length,
      ]),
    );
    final send = await _writeCommand(0x04, payload: payload);
    if (send == null || send.isEmpty || send[0] != goodAck) {
      throw const Am32Failure(Am32Msg.directSendBufferFailed);
    }
    await _writeCommand(0x01);
  }
}
