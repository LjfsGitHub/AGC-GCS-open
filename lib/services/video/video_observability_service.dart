import 'dart:async';

import 'package:flutter/foundation.dart';

class VideoEvent {
  const VideoEvent({
    required this.name,
    required this.timestamp,
    this.payload = const <String, dynamic>{},
  });

  final String name;
  final DateTime timestamp;
  final Map<String, dynamic> payload;
}

/// Unified video observability sink used by all backends.
class VideoObservabilityService {
  VideoObservabilityService._();
  static final VideoObservabilityService _instance =
      VideoObservabilityService._();
  factory VideoObservabilityService() => _instance;

  final _events = StreamController<VideoEvent>.broadcast();
  final ValueNotifier<int> reconnectSuccessCount = ValueNotifier<int>(0);
  final ValueNotifier<int> reconnectFailureCount = ValueNotifier<int>(0);

  Stream<VideoEvent> get events => _events.stream;

  void emit(String name,
      {Map<String, dynamic> payload = const <String, dynamic>{}}) {
    final event =
        VideoEvent(name: name, timestamp: DateTime.now(), payload: payload);
    if (kDebugMode) {
      debugPrint('📹 [VideoObs] $name payload=$payload');
    }
    _events.add(event);
  }

  void markReconnectSuccess({required String backend}) {
    reconnectSuccessCount.value += 1;
    emit('reconnect_success', payload: {'backend': backend});
  }

  void markReconnectFailure({required String backend, String? reason}) {
    reconnectFailureCount.value += 1;
    emit('reconnect_failure', payload: {'backend': backend, 'reason': reason});
  }
}
