import 'dart:convert';

import '../../services/storage_service.dart';
import 'uom_config.dart';

class UomPendingRecord {
  const UomPendingRecord({
    required this.bodyHex,
    required this.orderId,
    required this.flightTimestampMs,
    required this.height,
    required this.source,
    required this.createdAtMs,
    required this.retryCount,
    required this.nextRetryAtMs,
    required this.unknownRatio,
  });

  final String bodyHex;
  final String orderId;
  final int flightTimestampMs;
  final int height;
  final int source;
  final int createdAtMs;
  final int retryCount;
  final int nextRetryAtMs;
  final double unknownRatio;

  UomPendingRecord copyWith({
    int? retryCount,
    int? nextRetryAtMs,
  }) {
    return UomPendingRecord(
      bodyHex: bodyHex,
      orderId: orderId,
      flightTimestampMs: flightTimestampMs,
      height: height,
      source: source,
      createdAtMs: createdAtMs,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAtMs: nextRetryAtMs ?? this.nextRetryAtMs,
      unknownRatio: unknownRatio,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'bodyHex': bodyHex,
        'orderId': orderId,
        'flightTimestampMs': flightTimestampMs,
        'height': height,
        'source': source,
        'createdAtMs': createdAtMs,
        'retryCount': retryCount,
        'nextRetryAtMs': nextRetryAtMs,
        'unknownRatio': unknownRatio,
      };

  static UomPendingRecord fromJson(Map<String, dynamic> json) =>
      UomPendingRecord(
        bodyHex: '${json['bodyHex'] ?? ''}',
        orderId: '${json['orderId'] ?? ''}',
        flightTimestampMs:
            int.tryParse('${json['flightTimestampMs'] ?? 0}') ?? 0,
        height: int.tryParse('${json['height'] ?? 0}') ?? 0,
        source: int.tryParse('${json['source'] ?? UomConfig.sourceDirect}') ??
            UomConfig.sourceDirect,
        createdAtMs: int.tryParse('${json['createdAtMs'] ?? 0}') ?? 0,
        retryCount: int.tryParse('${json['retryCount'] ?? 0}') ?? 0,
        nextRetryAtMs: int.tryParse('${json['nextRetryAtMs'] ?? 0}') ?? 0,
        unknownRatio: double.tryParse('${json['unknownRatio'] ?? 0}') ?? 0,
      );
}

class UomRetryQueue {
  UomRetryQueue(this._storageService);

  static const String _storageKey = 'uom_retry_queue_v1';
  static const int _maxQueueSize = 4000;

  final StorageService _storageService;
  final List<UomPendingRecord> _records = <UomPendingRecord>[];
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final raw = _storageService.getString(_storageKey);
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        _records
          ..clear()
          ..addAll(
            list
                .whereType<Map<dynamic, dynamic>>()
                .map((Map<dynamic, dynamic> e) => UomPendingRecord.fromJson(
                      Map<String, dynamic>.from(e),
                    )),
          );
      } catch (_) {
        _records.clear();
      }
    }
    _loaded = true;
  }

  int get length => _records.length;

  Future<void> enqueue(UomPendingRecord record) async {
    await ensureLoaded();
    _records.add(record);
    _records.sort((a, b) => a.flightTimestampMs.compareTo(b.flightTimestampMs));
    if (_records.length > _maxQueueSize) {
      _records.removeRange(0, _records.length - _maxQueueSize);
    }
    await _persist();
  }

  Future<UomPendingRecord?> takeDue(int nowMs) async {
    await ensureLoaded();
    final idx =
        _records.indexWhere((UomPendingRecord e) => e.nextRetryAtMs <= nowMs);
    if (idx < 0) return null;
    final item = _records.removeAt(idx);
    await _persist();
    return item;
  }

  Future<void> requeue(UomPendingRecord failed, int nowMs) async {
    final retry = failed.retryCount + 1;
    final backoffSeconds = retry <= 1 ? 1 : (1 << (retry - 1)).clamp(1, 120);
    await enqueue(
      failed.copyWith(
        retryCount: retry,
        nextRetryAtMs: nowMs + backoffSeconds * 1000,
      ),
    );
  }

  Future<void> clear() async {
    await ensureLoaded();
    _records.clear();
    await _persist();
  }

  Future<void> _persist() async {
    final raw =
        jsonEncode(_records.map((UomPendingRecord e) => e.toJson()).toList());
    await _storageService.setString(_storageKey, raw);
  }
}
