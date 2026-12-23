import 'package:flutter/foundation.dart';

/// Small state holder for video playback orchestration.
///
/// The current video widget still owns the platform backends. This controller
/// provides a narrow state-machine boundary so backend selection/reconnect logic
/// can move out of the widget incrementally.
class VideoSessionController extends ChangeNotifier {
  bool _enabled = false;
  bool _starting = false;
  bool _playing = false;
  String? _sourceType;
  String? _lastError;

  bool get enabled => _enabled;
  bool get starting => _starting;
  bool get playing => _playing;
  String? get sourceType => _sourceType;
  String? get lastError => _lastError;
  bool get active => _enabled && (_starting || _playing);

  void markStarting({required String? sourceType}) {
    _enabled = true;
    _starting = true;
    _playing = false;
    _sourceType = sourceType;
    _lastError = null;
    notifyListeners();
  }

  void markPlaying({required String? sourceType}) {
    _enabled = true;
    _starting = false;
    _playing = true;
    _sourceType = sourceType;
    _lastError = null;
    notifyListeners();
  }

  void markStopped() {
    _enabled = false;
    _starting = false;
    _playing = false;
    notifyListeners();
  }

  void markError(Object error) {
    _starting = false;
    _playing = false;
    _lastError = error.toString();
    notifyListeners();
  }
}
