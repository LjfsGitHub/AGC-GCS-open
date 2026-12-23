import 'dart:typed_data';

import 'mavlink_crc_extra.dart';

class MavlinkPacketWriter {
  MavlinkPacketWriter({
    required this.systemId,
    required this.componentId,
  });

  final int systemId;
  final int componentId;
  int _sequence = 0;

  int nextSequence() {
    _sequence = (_sequence + 1) & 0xFF;
    return _sequence;
  }

  List<int> buildFrameV2({
    required int messageId,
    required List<int> payload,
    int incompatFlags = 0,
    int compatFlags = 0,
  }) {
    final seq = nextSequence();
    final header = <int>[
      0xFD,
      payload.length & 0xFF,
      incompatFlags & 0xFF,
      compatFlags & 0xFF,
      seq,
      systemId & 0xFF,
      componentId & 0xFF,
      messageId & 0xFF,
      (messageId >> 8) & 0xFF,
      (messageId >> 16) & 0xFF,
    ];
    final crcInput = <int>[
      ...header.sublist(1),
      ...payload,
    ];
    var crc = MavlinkCrcX25.calculate(crcInput);
    crc = MavlinkCrcX25.accumulate(crc, MavlinkCrcExtra.extraFor(messageId));
    return <int>[
      ...header,
      ...payload,
      crc & 0xFF,
      (crc >> 8) & 0xFF,
    ];
  }

  List<int> buildRawMessageV2({
    required int messageId,
    required List<int> payload,
  }) {
    return buildFrameV2(messageId: messageId, payload: payload);
  }

  List<int> buildCommandLong({
    required int targetSystem,
    required int targetComponent,
    required int command,
    required double param1,
    required double param2,
    required double param3,
    required double param4,
    required double param5,
    required double param6,
    required double param7,
    int confirmation = 0,
  }) {
    final payload = ByteData(33);
    payload.setFloat32(0, param1, Endian.little);
    payload.setFloat32(4, param2, Endian.little);
    payload.setFloat32(8, param3, Endian.little);
    payload.setFloat32(12, param4, Endian.little);
    payload.setFloat32(16, param5, Endian.little);
    payload.setFloat32(20, param6, Endian.little);
    payload.setFloat32(24, param7, Endian.little);
    payload.setUint16(28, command & 0xFFFF, Endian.little);
    payload.setUint8(30, targetSystem & 0xFF);
    payload.setUint8(31, targetComponent & 0xFF);
    payload.setUint8(32, confirmation & 0xFF);
    return buildFrameV2(messageId: 76, payload: payload.buffer.asUint8List());
  }

  List<int> buildParamRequestList({
    required int targetSystem,
    required int targetComponent,
  }) {
    final payload = <int>[
      targetSystem & 0xFF,
      targetComponent & 0xFF,
    ];
    return buildFrameV2(messageId: 21, payload: payload);
  }

  List<int> buildParamRequestRead({
    required int targetSystem,
    required int targetComponent,
    required String paramId,
    required int paramIndex,
  }) {
    final payload = ByteData(20);
    final idBytes = paramId.codeUnits;
    for (var i = 0; i < 16; i++) {
      payload.setUint8(i, i < idBytes.length ? idBytes[i] : 0);
    }
    payload.setInt16(16, paramIndex, Endian.little);
    payload.setUint8(18, targetSystem & 0xFF);
    payload.setUint8(19, targetComponent & 0xFF);
    return buildFrameV2(messageId: 20, payload: payload.buffer.asUint8List());
  }

  List<int> buildParamSet({
    required int targetSystem,
    required int targetComponent,
    required String paramId,
    required double value,
    required int paramType,
  }) {
    final payload = ByteData(23);
    payload.setFloat32(0, value, Endian.little);
    final idBytes = paramId.codeUnits;
    for (var i = 0; i < 16; i++) {
      payload.setUint8(4 + i, i < idBytes.length ? idBytes[i] : 0);
    }
    payload.setUint8(20, targetSystem & 0xFF);
    payload.setUint8(21, targetComponent & 0xFF);
    payload.setUint8(22, paramType & 0xFF);
    return buildFrameV2(messageId: 23, payload: payload.buffer.asUint8List());
  }

  List<int> buildRequestDataStream({
    required int targetSystem,
    required int targetComponent,
    required int streamId,
    required int messageRate,
    required int startStop,
  }) {
    final payload = ByteData(6);
    payload.setUint16(0, messageRate & 0xFFFF, Endian.little);
    payload.setUint8(2, streamId & 0xFF);
    payload.setUint8(3, targetSystem & 0xFF);
    payload.setUint8(4, targetComponent & 0xFF);
    payload.setUint8(5, startStop & 0xFF);
    return buildFrameV2(messageId: 66, payload: payload.buffer.asUint8List());
  }

  List<int> buildFileTransferProtocol({
    required int targetSystem,
    required int targetComponent,
    required List<int> ftpPayload251,
    int targetNetwork = 0,
  }) {
    final payload = ByteData(254);
    payload.setUint8(0, targetNetwork & 0xFF);
    payload.setUint8(1, targetSystem & 0xFF);
    payload.setUint8(2, targetComponent & 0xFF);
    for (var i = 0; i < 251; i++) {
      payload.setUint8(
          3 + i, i < ftpPayload251.length ? ftpPayload251[i] & 0xFF : 0);
    }
    return buildFrameV2(messageId: 110, payload: payload.buffer.asUint8List());
  }

  List<int> buildGpsInjectData({
    required int targetSystem,
    required int targetComponent,
    required int len,
    required List<int> data110,
  }) {
    final payload = ByteData(113);
    payload.setUint8(0, targetSystem & 0xFF);
    payload.setUint8(1, targetComponent & 0xFF);
    payload.setUint8(2, len.clamp(0, 110));
    for (var i = 0; i < 110; i++) {
      payload.setUint8(3 + i, i < data110.length ? data110[i] & 0xFF : 0);
    }
    return buildFrameV2(messageId: 123, payload: payload.buffer.asUint8List());
  }

  List<int> buildGpsRtcmData({
    required int flags,
    required int len,
    required List<int> data180,
  }) {
    final payload = ByteData(182);
    payload.setUint8(0, flags & 0xFF);
    payload.setUint8(1, len.clamp(0, 180));
    for (var i = 0; i < 180; i++) {
      payload.setUint8(2 + i, i < data180.length ? data180[i] & 0xFF : 0);
    }
    return buildFrameV2(messageId: 233, payload: payload.buffer.asUint8List());
  }

  List<int> buildOpenDroneIdSystem({
    required int targetSystem,
    required int targetComponent,
    required int operatorLatitude,
    required int operatorLongitude,
    required double areaCeiling,
    required double areaFloor,
    required double operatorAltitudeGeo,
    required int timestamp,
    required int areaCount,
    required int areaRadius,
    required List<int> idOrMac20,
    required int operatorLocationType,
    required int classificationType,
    required int categoryEu,
    required int classEu,
  }) {
    final payload = ByteData(54);
    payload.setInt32(0, operatorLatitude, Endian.little);
    payload.setInt32(4, operatorLongitude, Endian.little);
    payload.setFloat32(8, areaCeiling, Endian.little);
    payload.setFloat32(12, areaFloor, Endian.little);
    payload.setFloat32(16, operatorAltitudeGeo, Endian.little);
    payload.setUint32(20, timestamp & 0xFFFFFFFF, Endian.little);
    payload.setUint16(24, areaCount & 0xFFFF, Endian.little);
    payload.setUint16(26, areaRadius & 0xFFFF, Endian.little);
    payload.setUint8(28, targetSystem & 0xFF);
    payload.setUint8(29, targetComponent & 0xFF);
    for (var i = 0; i < 20; i++) {
      payload.setUint8(30 + i, i < idOrMac20.length ? idOrMac20[i] & 0xFF : 0);
    }
    payload.setUint8(50, operatorLocationType & 0xFF);
    payload.setUint8(51, classificationType & 0xFF);
    payload.setUint8(52, categoryEu & 0xFF);
    payload.setUint8(53, classEu & 0xFF);
    return buildFrameV2(
        messageId: 12904, payload: payload.buffer.asUint8List());
  }

  List<int> buildOpenDroneIdBasicId({
    required int targetSystem,
    required int targetComponent,
    required List<int> idOrMac20,
    required int idType,
    required int uaType,
    required List<int> uasId20,
  }) {
    final payload = ByteData(44);
    payload.setUint8(0, targetSystem & 0xFF);
    payload.setUint8(1, targetComponent & 0xFF);
    for (var i = 0; i < 20; i++) {
      payload.setUint8(2 + i, i < idOrMac20.length ? idOrMac20[i] & 0xFF : 0);
    }
    payload.setUint8(22, idType & 0xFF);
    payload.setUint8(23, uaType & 0xFF);
    for (var i = 0; i < 20; i++) {
      payload.setUint8(24 + i, i < uasId20.length ? uasId20[i] & 0xFF : 0);
    }
    return buildFrameV2(
        messageId: 12900, payload: payload.buffer.asUint8List());
  }

  List<int> buildOpenDroneIdOperatorId({
    required int targetSystem,
    required int targetComponent,
    required List<int> idOrMac20,
    required int operatorIdType,
    required List<int> operatorId20,
  }) {
    final payload = ByteData(43);
    payload.setUint8(0, targetSystem & 0xFF);
    payload.setUint8(1, targetComponent & 0xFF);
    for (var i = 0; i < 20; i++) {
      payload.setUint8(2 + i, i < idOrMac20.length ? idOrMac20[i] & 0xFF : 0);
    }
    payload.setUint8(22, operatorIdType & 0xFF);
    for (var i = 0; i < 20; i++) {
      payload.setUint8(
          23 + i, i < operatorId20.length ? operatorId20[i] & 0xFF : 0);
    }
    return buildFrameV2(
        messageId: 12905, payload: payload.buffer.asUint8List());
  }

  List<int> buildOpenDroneIdSelfId({
    required int targetSystem,
    required int targetComponent,
    required List<int> idOrMac20,
    required int descriptionType,
    required List<int> description23,
  }) {
    final payload = ByteData(46);
    payload.setUint8(0, targetSystem & 0xFF);
    payload.setUint8(1, targetComponent & 0xFF);
    for (var i = 0; i < 20; i++) {
      payload.setUint8(2 + i, i < idOrMac20.length ? idOrMac20[i] & 0xFF : 0);
    }
    payload.setUint8(22, descriptionType & 0xFF);
    for (var i = 0; i < 23; i++) {
      payload.setUint8(
          23 + i, i < description23.length ? description23[i] & 0xFF : 0);
    }
    return buildFrameV2(
        messageId: 12903, payload: payload.buffer.asUint8List());
  }

  List<int> buildHeartbeat({
    int customMode = 0,
    int mavType = 2,
    int autopilot = 3,
    int baseMode = 0,
    int systemStatus = 3,
  }) {
    final payload = ByteData(9);
    payload.setUint32(0, customMode, Endian.little);
    payload.setUint8(4, mavType);
    payload.setUint8(5, autopilot);
    payload.setUint8(6, baseMode);
    payload.setUint8(7, systemStatus);
    payload.setUint8(8, 3);
    return buildFrameV2(messageId: 0, payload: payload.buffer.asUint8List());
  }

  List<int> buildParamValue({
    required String paramId,
    required double value,
    required int paramType,
    int count = 1,
    int index = 0,
  }) {
    final payload = ByteData(25);
    payload.setFloat32(0, value, Endian.little);
    payload.setUint16(4, count, Endian.little);
    payload.setUint16(6, index, Endian.little);
    final id = paramId.codeUnits;
    for (var i = 0; i < 16; i++) {
      payload.setUint8(8 + i, i < id.length ? id[i] : 0);
    }
    payload.setUint8(24, paramType);
    return buildFrameV2(messageId: 22, payload: payload.buffer.asUint8List());
  }

  List<int> buildCommandAck({
    required int command,
    required int result,
    int progress = 0,
    int resultParam2 = 0,
    int targetSystem = 255,
    int targetComponent = 190,
  }) {
    final payload = ByteData(10);
    payload.setUint16(0, command, Endian.little);
    payload.setUint8(2, result);
    payload.setUint8(3, progress);
    payload.setInt32(4, resultParam2, Endian.little);
    payload.setUint8(8, targetSystem);
    payload.setUint8(9, targetComponent);
    return buildFrameV2(messageId: 77, payload: payload.buffer.asUint8List());
  }

  List<int> buildMissionAck({
    required int type,
    int targetSystem = 255,
    int targetComponent = 190,
    int missionType = 0,
  }) =>
      buildFrameV2(
        messageId: 47,
        payload: <int>[
          targetSystem,
          targetComponent,
          type,
          missionType,
        ],
      );

  List<int> buildMissionRequestInt({
    required int seq,
    int targetSystem = 255,
    int targetComponent = 190,
    int missionType = 0,
  }) {
    final payload = ByteData(5);
    payload.setUint16(0, seq, Endian.little);
    payload.setUint8(2, targetSystem);
    payload.setUint8(3, targetComponent);
    payload.setUint8(4, missionType);
    return buildFrameV2(messageId: 51, payload: payload.buffer.asUint8List());
  }
}
