import 'dart:async';
import 'dart:math' as math;

import '../../providers/telemetry_provider.dart';
import 'uom_client.dart';
import 'uom_config.dart';
import 'uom_packet_encoder.dart';
import 'uom_quality_metrics.dart';
import 'uom_retry_queue.dart';
import 'uom_rid_mapper.dart';
import 'uom_runtime_state.dart';
import 'uom_sm3_signer.dart';
import '../../utils/app_text.dart';

typedef UomRuntimeCallback = void Function(UomRuntimeState state);

class UomReportScheduler {
  UomReportScheduler({
    required TelemetryProvider telemetryProvider,
    required UomClient client,
    required UomRidMapper mapper,
    required UomPacketEncoder encoder,
    required UomSm3Signer signer,
    required UomRetryQueue queue,
  })  : _telemetryProvider = telemetryProvider,
        _client = client,
        _mapper = mapper,
        _encoder = encoder,
        _signer = signer,
        _queue = queue;

  final TelemetryProvider _telemetryProvider;
  final UomClient _client;
  final UomRidMapper _mapper;
  final UomPacketEncoder _encoder;
  final UomSm3Signer _signer;
  final UomRetryQueue _queue;
  final UomQualityMetrics _metrics = UomQualityMetrics();

  Timer? _timer;
  bool _inFlight = false;
  bool _wasArmed = false;
  String _currentOrderId = '';
  UomRuntimeState _state = UomRuntimeState.initial();
  UomRuntimeCallback? _onState;

  UomRuntimeState get state => _state;

  bool get isRunning => _timer != null;

  Future<void> start(UomConfig config, UomRuntimeCallback onState) async {
    _onState = onState;
    await _queue.ensureLoaded();
    _state = _state.copyWith(isRunning: true, queueDepth: _queue.length);
    _emit();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick(config));
    unawaited(_tick(config));
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _state = _state.copyWith(isRunning: false, queueDepth: _queue.length);
    _emit();
  }

  Future<void> _tick(UomConfig config) async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      await _sendFromQueueOnce(config);
      await _sendRealtimeOnce(config);
      _state = _state.copyWith(queueDepth: _queue.length);
      _emit();
    } finally {
      _inFlight = false;
    }
  }

  Future<void> _sendFromQueueOnce(UomConfig config) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final pending = await _queue.takeDue(now);
    if (pending == null) return;
    final sign = _signer.hmacHex(
      appKey: config.appKey,
      requestBodyHexStringNoSpace: pending.bodyHex,
    );
    final response = await _client.send(
      UomSendRequest(
        config: config,
        orderId: pending.orderId,
        sign: sign,
        bodyBytes: _hexToBytes(pending.bodyHex),
        flightTimestampMs: pending.flightTimestampMs,
        height: pending.height,
      ),
    );
    if (response.ok) {
      _onSuccess(
        code: response.code,
        orderId: pending.orderId,
        flightTimestampMs: pending.flightTimestampMs,
        unknownRatio: pending.unknownRatio,
        packetHex: pending.bodyHex,
        signHex: sign,
      );
    } else {
      await _queue.requeue(pending, now);
      _onFailure(code: response.code, message: AppText.tr('补发失败:${response.message}', 'Resend failed: ${response.message}'));
    }
  }

  Future<void> _sendRealtimeOnce(UomConfig config) async {
    final telemetry = _telemetryProvider.getUomTelemetrySnapshot();
    final armed = telemetry.isArmed;
    if (armed && !_wasArmed) {
      _currentOrderId = _newOrderId(DateTime.now());
    } else if (!armed && _wasArmed) {
      _currentOrderId = '';
    }
    _wasArmed = armed;
    final orderId =
        _currentOrderId.isEmpty ? _newOrderId(DateTime.now()) : _currentOrderId;

    final mapped = _mapper.build(telemetry, config);
    final body = _encoder.encode(items: mapped.items);
    final bodyHex = _encoder.toHexNoSpace(body, upperCase: true);
    final sign = _signer.hmacHex(
      appKey: config.appKey,
      requestBodyHexStringNoSpace: bodyHex,
    );
    final height = telemetry.relativeAltitudeM.isFinite
        ? telemetry.relativeAltitudeM.round()
        : config.defaultHeightMeters;

    final now = DateTime.now().millisecondsSinceEpoch;
    final response = await _client.send(
      UomSendRequest(
        config: config,
        orderId: orderId,
        sign: sign,
        bodyBytes: body,
        flightTimestampMs: mapped.flightTimestampMs,
        height: math.max(0, height),
      ),
    );
    if (response.ok) {
      _onSuccess(
        code: response.code,
        orderId: orderId,
        flightTimestampMs: mapped.flightTimestampMs,
        unknownRatio: mapped.unknownRatio,
        packetHex: bodyHex,
        signHex: sign,
      );
    } else {
      await _queue.enqueue(
        UomPendingRecord(
          bodyHex: bodyHex,
          orderId: orderId,
          flightTimestampMs: mapped.flightTimestampMs,
          height: math.max(0, height),
          source: config.source,
          createdAtMs: now,
          retryCount: 0,
          nextRetryAtMs: now + 1000,
          unknownRatio: mapped.unknownRatio,
        ),
      );
      _onFailure(code: response.code, message: response.message);
    }
  }

  void _onSuccess({
    required int code,
    required String orderId,
    required int flightTimestampMs,
    required double unknownRatio,
    required String packetHex,
    required String signHex,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _metrics.onPacketAttempt(
      nowMs: now,
      flightTimestampMs: flightTimestampMs,
      unknownRatio: unknownRatio,
    );
    _state = _state.copyWith(
      successCount: _state.successCount + 1,
      consecutiveFailures: 0,
      lastError: '',
      lastResponseCode: code,
      lastOrderId: orderId,
      lastSentAtMs: now,
      lastFlightTimestampMs: flightTimestampMs,
      averageSendIntervalMs: _metrics.averageIntervalMs(),
      unknownValueRatio: _metrics.lastUnknownRatio(),
      maxRealtimeLagMs: _metrics.maxRealtimeLagMs(),
      lastPacketHex: packetHex,
      lastSignHex: signHex,
    );
  }

  void _onFailure({required int code, required String message}) {
    _state = _state.copyWith(
      failedCount: _state.failedCount + 1,
      consecutiveFailures: _state.consecutiveFailures + 1,
      lastError: message,
      lastResponseCode: code,
    );
  }

  void _emit() {
    _onState?.call(_state);
  }

  String _newOrderId(DateTime now) {
    final date = '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}';
    const alphabet =
        'ABCDEFGHJKLMNPQRSTUVWXYZ23456789abcdefghijkmnopqrstuvwxyz';
    final random = DateTime.now().microsecondsSinceEpoch;
    final codes = List<int>.generate(8,
        (int i) => alphabet.codeUnitAt((random >> (i * 3)) % alphabet.length));
    return '$date-${String.fromCharCodes(codes)}';
  }

  List<int> _hexToBytes(String hex) {
    final cleaned = hex.trim().replaceAll(' ', '');
    final out = <int>[];
    for (int i = 0; i + 1 < cleaned.length; i += 2) {
      out.add(int.parse(cleaned.substring(i, i + 2), radix: 16));
    }
    return out;
  }
}
