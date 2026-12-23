import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../protocol/mavlink_payload_decoder.dart';
import '../utils/mavlink_message_catalog.dart';

const int kInspectorPlotBufferMax = 3000;

class InspectorPlotPoint {
  final double xMs;
  final double y;
  const InspectorPlotPoint(this.xMs, this.y);
}

class InspectorFieldState {
  InspectorFieldState({
    required this.name,
    required this.type,
    required this.displayValue,
  });

  final String name;
  final String type;
  String displayValue;
  bool plot1 = false;
  bool plot2 = false;
  final ListQueue<InspectorPlotPoint> plot1Data = ListQueue();
  final ListQueue<InspectorPlotPoint> plot2Data = ListQueue();

  void addPlotSample(double timestampMs, double? numericValue, {required bool chart1}) {
    if (numericValue == null) return;
    final q = chart1 ? plot1Data : plot2Data;
    q.addLast(InspectorPlotPoint(timestampMs, numericValue));
    while (q.length > kInspectorPlotBufferMax) {
      q.removeFirst();
    }
  }

  double? parseNumeric() {
    return double.tryParse(displayValue);
  }
}

class InspectorMessageState {
  InspectorMessageState({
    required this.messageId,
    required this.name,
  });

  final int messageId;
  final String name;
  int count = 0;
  int lastCount = 0;
  double actualRateHz = 0;
  bool selected = false;
  List<InspectorFieldState> fields = [];
  int? targetRateHz; // null = default

  void updateFreq() {
    final delta = count - lastCount;
    actualRateHz = 0.2 * actualRateHz + 0.8 * delta;
    lastCount = count;
  }

  bool get needsFieldDecode =>
      selected || fields.any((f) => f.plot1 || f.plot2);
}

class InspectorComponentState {
  InspectorComponentState(this.componentId);
  final int componentId;
  final Map<int, InspectorMessageState> messages = {};

  InspectorMessageState messageFor(int messageId, String name) {
    return messages.putIfAbsent(
      messageId,
      () => InspectorMessageState(messageId: messageId, name: name),
    );
  }
}

class InspectorSystemState {
  InspectorSystemState(this.systemId);
  final int systemId;
  final Map<int, InspectorComponentState> components = {};

  InspectorComponentState componentFor(int componentId) {
    return components.putIfAbsent(
      componentId,
      () => InspectorComponentState(componentId),
    );
  }
}

/// MAVLink Inspector 旁路监听与字段解码。
class MavlinkInspectorService extends ChangeNotifier {
  bool _enabled = false;
  Timer? _freqTimer;
  final Map<int, InspectorSystemState> _systems = {};
  int? _activeSystemId;
  int? _activeComponentId;
  int? _selectedMessageId;
  int _chart1TimeWindowSec = 10;
  int _chart2TimeWindowSec = 10;

  bool get enabled => _enabled;
  List<InspectorSystemState> get systems =>
      _systems.values.toList()..sort((a, b) => a.systemId.compareTo(b.systemId));

  InspectorSystemState? get activeSystem =>
      _activeSystemId != null ? _systems[_activeSystemId] : null;

  InspectorComponentState? get activeComponent {
    final sys = activeSystem;
    if (sys == null || _activeComponentId == null) return null;
    return sys.components[_activeComponentId];
  }

  InspectorMessageState? get selectedMessage {
    final comp = activeComponent;
    if (comp == null || _selectedMessageId == null) return null;
    return comp.messages[_selectedMessageId];
  }

  int get chart1TimeWindowSec => _chart1TimeWindowSec;
  int get chart2TimeWindowSec => _chart2TimeWindowSec;

  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    if (value) {
      _freqTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        for (final sys in _systems.values) {
          for (final comp in sys.components.values) {
            for (final msg in comp.messages.values) {
              msg.updateFreq();
            }
          }
        }
        notifyListeners();
      });
    } else {
      _freqTimer?.cancel();
      _freqTimer = null;
    }
    notifyListeners();
  }

  void reset() {
    _systems.clear();
    _activeSystemId = null;
    _activeComponentId = null;
    _selectedMessageId = null;
    notifyListeners();
  }

  void setActiveSystem(int systemId) {
    _activeSystemId = systemId;
    final sys = _systems[systemId];
    if (sys != null && sys.components.isNotEmpty) {
      _activeComponentId ??= sys.components.keys.first;
    }
    notifyListeners();
  }

  void setActiveComponent(int componentId) {
    _activeComponentId = componentId;
    notifyListeners();
  }

  void selectMessage(int messageId) {
    _selectedMessageId = messageId;
    final msg = selectedMessage;
    if (msg != null) {
      for (final m in activeComponent!.messages.values) {
        m.selected = m.messageId == messageId;
      }
      _refreshFields(msg);
    }
    notifyListeners();
  }

  void setTargetRateHz(int? rateHz) {
    final msg = selectedMessage;
    if (msg == null) return;
    msg.targetRateHz = rateHz;
    notifyListeners();
  }

  void setChartTimeWindow({required int chartIndex, required int seconds}) {
    if (chartIndex == 1) {
      _chart1TimeWindowSec = seconds;
    } else {
      _chart2TimeWindowSec = seconds;
    }
    notifyListeners();
  }

  void togglePlot(int fieldIndex, {required bool chart1}) {
    final msg = selectedMessage;
    if (msg == null || fieldIndex < 0 || fieldIndex >= msg.fields.length) return;
    final f = msg.fields[fieldIndex];
    if (chart1) {
      f.plot1 = !f.plot1;
    } else {
      f.plot2 = !f.plot2;
    }
    notifyListeners();
  }

  void onMessage({
    required int systemId,
    required int componentId,
    required int messageId,
    required Uint8List payload,
    required double timestampMs,
  }) {
    if (!_enabled) return;
    if (componentId == 190 || componentId == 0) return; // GCS

    final name = MavlinkMessageCatalog.commonName(messageId);
    final sys = _systems.putIfAbsent(systemId, () => InspectorSystemState(systemId));
    _activeSystemId ??= systemId;
    final comp = sys.componentFor(componentId);
    _activeComponentId ??= componentId;
    final msg = comp.messageFor(messageId, name);
    msg.count++;

    if (msg.needsFieldDecode) {
      _decodeInto(msg, payload, timestampMs);
    }

    if (_selectedMessageId == messageId &&
        _activeSystemId == systemId &&
        _activeComponentId == componentId) {
      // keep UI fresh for selected message
      notifyListeners();
    }
  }

  void _refreshFields(InspectorMessageState msg) {
    msg.fields = msg.fields; // trigger decode on next packet
  }

  void _decodeInto(InspectorMessageState msg, Uint8List payload, double timestampMs) {
    final decoded = MavlinkPayloadDecoder.decode(msg.messageId, payload);
    if (msg.fields.length != decoded.length) {
      msg.fields = decoded
          .map((d) => InspectorFieldState(
                name: d.name,
                type: d.type,
                displayValue: d.displayValue,
              ))
          .toList();
    } else {
      for (var i = 0; i < decoded.length; i++) {
        msg.fields[i].displayValue = decoded[i].displayValue;
      }
    }
    for (final f in msg.fields) {
      final n = f.parseNumeric();
      if (f.plot1) f.addPlotSample(timestampMs, n, chart1: true);
      if (f.plot2) f.addPlotSample(timestampMs, n, chart1: false);
    }
  }

  @override
  void dispose() {
    _freqTimer?.cancel();
    super.dispose();
  }
}
