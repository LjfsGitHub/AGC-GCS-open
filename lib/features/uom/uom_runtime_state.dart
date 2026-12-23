class UomRuntimeState {
  const UomRuntimeState({
    required this.isRunning,
    required this.lastOrderId,
    required this.successCount,
    required this.failedCount,
    required this.consecutiveFailures,
    required this.queueDepth,
    required this.lastError,
    required this.lastResponseCode,
    required this.lastSentAtMs,
    required this.lastFlightTimestampMs,
    required this.averageSendIntervalMs,
    required this.unknownValueRatio,
    required this.maxRealtimeLagMs,
    required this.lastPacketHex,
    required this.lastSignHex,
    required this.lastReportPath,
  });

  final bool isRunning;
  final String lastOrderId;
  final int successCount;
  final int failedCount;
  final int consecutiveFailures;
  final int queueDepth;
  final String lastError;
  final int lastResponseCode;
  final int lastSentAtMs;
  final int lastFlightTimestampMs;
  final double averageSendIntervalMs;
  final double unknownValueRatio;
  final int maxRealtimeLagMs;
  final String lastPacketHex;
  final String lastSignHex;
  final String lastReportPath;

  factory UomRuntimeState.initial() => const UomRuntimeState(
        isRunning: false,
        lastOrderId: '',
        successCount: 0,
        failedCount: 0,
        consecutiveFailures: 0,
        queueDepth: 0,
        lastError: '',
        lastResponseCode: 0,
        lastSentAtMs: 0,
        lastFlightTimestampMs: 0,
        averageSendIntervalMs: 0,
        unknownValueRatio: 0,
        maxRealtimeLagMs: 0,
        lastPacketHex: '',
        lastSignHex: '',
        lastReportPath: '',
      );

  UomRuntimeState copyWith({
    bool? isRunning,
    String? lastOrderId,
    int? successCount,
    int? failedCount,
    int? consecutiveFailures,
    int? queueDepth,
    String? lastError,
    int? lastResponseCode,
    int? lastSentAtMs,
    int? lastFlightTimestampMs,
    double? averageSendIntervalMs,
    double? unknownValueRatio,
    int? maxRealtimeLagMs,
    String? lastPacketHex,
    String? lastSignHex,
    String? lastReportPath,
  }) {
    return UomRuntimeState(
      isRunning: isRunning ?? this.isRunning,
      lastOrderId: lastOrderId ?? this.lastOrderId,
      successCount: successCount ?? this.successCount,
      failedCount: failedCount ?? this.failedCount,
      consecutiveFailures: consecutiveFailures ?? this.consecutiveFailures,
      queueDepth: queueDepth ?? this.queueDepth,
      lastError: lastError ?? this.lastError,
      lastResponseCode: lastResponseCode ?? this.lastResponseCode,
      lastSentAtMs: lastSentAtMs ?? this.lastSentAtMs,
      lastFlightTimestampMs:
          lastFlightTimestampMs ?? this.lastFlightTimestampMs,
      averageSendIntervalMs:
          averageSendIntervalMs ?? this.averageSendIntervalMs,
      unknownValueRatio: unknownValueRatio ?? this.unknownValueRatio,
      maxRealtimeLagMs: maxRealtimeLagMs ?? this.maxRealtimeLagMs,
      lastPacketHex: lastPacketHex ?? this.lastPacketHex,
      lastSignHex: lastSignHex ?? this.lastSignHex,
      lastReportPath: lastReportPath ?? this.lastReportPath,
    );
  }
}
