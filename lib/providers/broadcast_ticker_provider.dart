import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/broadcast_message.dart';
import '../services/broadcast_ticker_service.dart';

class BroadcastTickerProvider with ChangeNotifier, WidgetsBindingObserver {
  BroadcastTickerProvider() {
    WidgetsBinding.instance.addObserver(this);
  }

  static const _dismissedKey = 'broadcast_ticker_dismissed_v3';
  static const _pollInterval = Duration(minutes: 4);
  static const _cycleInterval = Duration(seconds: 5);

  final BroadcastTickerService _service = BroadcastTickerService();

  List<BroadcastMessage> _messages = const [];
  Map<int, String> _dismissedSignatures = {};
  bool _loading = false;
  String? _error;
  Timer? _pollTimer;
  Timer? _cycleTimer;
  bool _started = false;
  int _cycleIndex = 0;

  List<BroadcastMessage> get visibleMessages =>
      _messages.where((m) => !_isDismissed(m)).toList(growable: false);

  BroadcastMessage? get currentMessage {
    final visible = visibleMessages;
    if (visible.isEmpty) return null;
    if (_cycleIndex >= visible.length) {
      _cycleIndex = 0;
    }
    return visible[_cycleIndex];
  }

  int get cycleIndex => _cycleIndex;
  int get visibleCount => visibleMessages.length;

  bool get hasVisibleMessages => visibleMessages.isNotEmpty;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> start() async {
    final firstStart = !_started;
    _started = true;
    await _loadDismissedSignatures();
    await refresh(silent: true).timeout(const Duration(seconds: 8));
    if (firstStart) {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(_pollInterval, (_) {
        unawaited(refresh(silent: true));
      });
    }
  }

  Future<void> refresh({bool silent = false}) async {
    if (_loading) return;
    if (!silent) {
      _loading = true;
      _error = null;
      notifyListeners();
    }
    try {
      final next = await _service.fetchActiveMessages();
      _messages = next;
      _error = null;
      _pruneDismissedSignatures();
      _syncCycleIndex();
      _restartCycleTimer();
    } catch (e) {
      _error = e.toString();
      debugPrint('BroadcastTickerProvider.refresh: $e');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> dismissCurrent() async {
    final current = currentMessage;
    if (current == null) return;
    _dismissedSignatures[current.id] = _signatureFor(current);
    await _saveDismissedSignatures();
    _syncCycleIndex();
    _restartCycleTimer();
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refresh(silent: true));
    }
  }

  bool _isDismissed(BroadcastMessage message) {
    return _dismissedSignatures[message.id] == _signatureFor(message);
  }

  String _signatureFor(BroadcastMessage message) {
    final updated = message.updatedAt?.trim();
    if (updated != null && updated.isNotEmpty) {
      return updated;
    }
    return 'id:${message.id}:${message.content}';
  }

  void _syncCycleIndex() {
    final count = visibleMessages.length;
    if (count == 0) {
      _cycleIndex = 0;
      return;
    }
    if (_cycleIndex >= count) {
      _cycleIndex = 0;
    }
  }

  void _restartCycleTimer() {
    _cycleTimer?.cancel();
    final count = visibleMessages.length;
    if (count <= 1) return;
    _cycleTimer = Timer.periodic(_cycleInterval, (_) {
      final visible = visibleMessages;
      if (visible.length <= 1) {
        _cycleTimer?.cancel();
        _cycleIndex = 0;
        return;
      }
      _cycleIndex = (_cycleIndex + 1) % visible.length;
      notifyListeners();
    });
  }

  Future<void> _loadDismissedSignatures() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_dismissedKey);
      if (raw == null || raw.isEmpty) {
        _dismissedSignatures = {};
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        _dismissedSignatures = {};
        return;
      }
      _dismissedSignatures = decoded.map(
        (key, value) => MapEntry(int.parse(key.toString()), value.toString()),
      );
    } catch (e) {
      debugPrint('BroadcastTickerProvider._loadDismissedSignatures: $e');
      _dismissedSignatures = {};
    }
  }

  Future<void> _saveDismissedSignatures() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        _dismissedSignatures.map(
          (key, value) => MapEntry(key.toString(), value),
        ),
      );
      await prefs.setString(_dismissedKey, encoded);
    } catch (e) {
      debugPrint('BroadcastTickerProvider._saveDismissedSignatures: $e');
    }
  }

  void _pruneDismissedSignatures() {
    final activeIds = _messages.map((m) => m.id).toSet();
    final pruned = Map<int, String>.fromEntries(
      _dismissedSignatures.entries.where((e) => activeIds.contains(e.key)),
    );
    if (pruned.length != _dismissedSignatures.length) {
      _dismissedSignatures = pruned;
      unawaited(_saveDismissedSignatures());
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _cycleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
