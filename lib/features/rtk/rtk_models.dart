enum RtkDataSourceType {
  serial,
  udpHost,
  udpClient,
  tcpClient,
  ntrip,
}

enum RtkInjectMode {
  gpsRtcmData,
  gpsInjectData,
}

enum RtkReceiverType {
  ublox,
  septentrio,
  unicore,
}

enum RtkGgaSource {
  missionPlanningHome,
  telemetryHome,
  manual,
}

class RtkSourceConfig {
  const RtkSourceConfig({
    required this.type,
    this.serialPort = '',
    this.serialBaud = 115200,
    this.host = '',
    this.port = 0,
    this.ntripUrl = '',
    this.ntripV1 = false,
    this.ggaSource = RtkGgaSource.missionPlanningHome,
    this.manualLat = 0,
    this.manualLon = 0,
    this.manualAlt = 0,
  });

  final RtkDataSourceType type;
  final String serialPort;
  final int serialBaud;
  final String host;
  final int port;
  final String ntripUrl;
  final bool ntripV1;
  final RtkGgaSource ggaSource;
  final double manualLat;
  final double manualLon;
  final double manualAlt;

  RtkSourceConfig copyWith({
    RtkDataSourceType? type,
    String? serialPort,
    int? serialBaud,
    String? host,
    int? port,
    String? ntripUrl,
    bool? ntripV1,
    RtkGgaSource? ggaSource,
    double? manualLat,
    double? manualLon,
    double? manualAlt,
  }) {
    return RtkSourceConfig(
      type: type ?? this.type,
      serialPort: serialPort ?? this.serialPort,
      serialBaud: serialBaud ?? this.serialBaud,
      host: host ?? this.host,
      port: port ?? this.port,
      ntripUrl: ntripUrl ?? this.ntripUrl,
      ntripV1: ntripV1 ?? this.ntripV1,
      ggaSource: ggaSource ?? this.ggaSource,
      manualLat: manualLat ?? this.manualLat,
      manualLon: manualLon ?? this.manualLon,
      manualAlt: manualAlt ?? this.manualAlt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type.name,
      'serialPort': serialPort,
      'serialBaud': serialBaud,
      'host': host,
      'port': port,
      'ntripUrl': ntripUrl,
      'ntripV1': ntripV1,
      'ggaSource': ggaSource.name,
      'manualLat': manualLat,
      'manualLon': manualLon,
      'manualAlt': manualAlt,
    };
  }

  static RtkSourceConfig fromJson(Map<String, dynamic> json) {
    RtkDataSourceType parseSource(String? raw) {
      return RtkDataSourceType.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => RtkDataSourceType.ntrip,
      );
    }

    RtkGgaSource parseGga(String? raw) {
      return RtkGgaSource.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => RtkGgaSource.missionPlanningHome,
      );
    }

    return RtkSourceConfig(
      type: parseSource(json['type'] as String?),
      serialPort: (json['serialPort'] as String?) ?? '',
      serialBaud: (json['serialBaud'] as num?)?.toInt() ?? 115200,
      host: (json['host'] as String?) ?? '',
      port: (json['port'] as num?)?.toInt() ?? 0,
      ntripUrl: (json['ntripUrl'] as String?) ?? '',
      ntripV1: (json['ntripV1'] as bool?) ?? false,
      ggaSource: parseGga(json['ggaSource'] as String?),
      manualLat: (json['manualLat'] as num?)?.toDouble() ?? 0,
      manualLon: (json['manualLon'] as num?)?.toDouble() ?? 0,
      manualAlt: (json['manualAlt'] as num?)?.toDouble() ?? 0,
    );
  }
}

class RtkRuntimeStats {
  int bytesFromSource = 0;
  int bytesToVehicle = 0;
  int bpsIn = 0;
  int bpsOut = 0;
  int rtcmFrames = 0;
  int ubxFrames = 0;
  int sbpFrames = 0;
  int nmeaFrames = 0;
  int otherFrames = 0;

  final Map<int, int> rtcmTypeCounts = <int, int>{};
  DateTime? lastBaseUpdateAt;
  DateTime? gpsRtcmLastSeenAt;
  DateTime? glonassRtcmLastSeenAt;
  DateTime? galileoRtcmLastSeenAt;
  DateTime? beidouRtcmLastSeenAt;
  DateTime? baseRtcmLastSeenAt;

  void countRtcmType(int type) {
    rtcmTypeCounts[type] = (rtcmTypeCounts[type] ?? 0) + 1;
  }
}

class ReceiverProfileResult {
  const ReceiverProfileResult({
    required this.receiverType,
    required this.commandCount,
    required this.successCount,
    required this.success,
    required this.summary,
    this.failedCommands = const <String>[],
    this.failures = const <ReceiverProfileFailure>[],
  });

  final RtkReceiverType receiverType;
  final int commandCount;
  final int successCount;
  final bool success;
  final String summary;
  final List<String> failedCommands;
  final List<ReceiverProfileFailure> failures;
}

enum ReceiverProfileFailureReason {
  ackTimeout,
  ackNack,
  writeError,
}

class ReceiverProfileFailure {
  const ReceiverProfileFailure({
    required this.commandLabel,
    required this.reason,
    this.message,
  });

  final String commandLabel;
  final ReceiverProfileFailureReason reason;
  final String? message;
}

class RtkPlatformCapabilities {
  const RtkPlatformCapabilities({
    required this.supportsSerial,
    required this.supportsTcp,
    required this.supportsUdp,
    required this.supportsNtrip,
    required this.supportsAutoConfig,
    required this.supportsMapLink,
    required this.platformName,
  });

  final bool supportsSerial;
  final bool supportsTcp;
  final bool supportsUdp;
  final bool supportsNtrip;
  final bool supportsAutoConfig;
  final bool supportsMapLink;
  final String platformName;
}

class BasePosition {
  const BasePosition({
    required this.lat,
    required this.lon,
    required this.alt,
    required this.name,
    required this.updatedAtIso,
  });

  final double lat;
  final double lon;
  final double alt;
  final String name;
  final String updatedAtIso;

  BasePosition copyWith({
    double? lat,
    double? lon,
    double? alt,
    String? name,
    String? updatedAtIso,
  }) {
    return BasePosition(
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      alt: alt ?? this.alt,
      name: name ?? this.name,
      updatedAtIso: updatedAtIso ?? this.updatedAtIso,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'lat': lat,
      'lon': lon,
      'alt': alt,
      'name': name,
      'updatedAtIso': updatedAtIso,
    };
  }

  static BasePosition fromJson(Map<String, dynamic> json) {
    return BasePosition(
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lon: (json['lon'] as num?)?.toDouble() ?? 0,
      alt: (json['alt'] as num?)?.toDouble() ?? 0,
      name: (json['name'] as String?) ?? 'Unnamed',
      updatedAtIso:
          (json['updatedAtIso'] as String?) ?? DateTime.now().toIso8601String(),
    );
  }
}
