import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../utils/usb_port_priority.dart';

/// USB 板卡类型（对齐 QGC USBBoardInfo boardClass）。
enum UsbBoardClass {
  pixhawk,
  sikRadio,
  rtkGps,
  openPilot,
  unknown,
}

/// 识别结果。
class UsbBoardMatch {
  const UsbBoardMatch({
    required this.boardClass,
    required this.boardName,
    required this.baudRate,
  });

  final UsbBoardClass boardClass;
  final String boardName;
  final int baudRate;

  bool get isAutoConnectable =>
      boardClass == UsbBoardClass.pixhawk ||
      boardClass == UsbBoardClass.sikRadio;
}

class _BoardInfoEntry {
  _BoardInfoEntry({
    required this.vendorId,
    required this.productId,
    required this.boardClass,
    required this.name,
  });

  final int vendorId;
  final int productId;
  final UsbBoardClass boardClass;
  final String name;
}

class _FallbackEntry {
  _FallbackEntry({
    required this.pattern,
    required this.boardClass,
    this.androidOnly = false,
  });

  final RegExp pattern;
  final UsbBoardClass boardClass;
  final bool androidOnly;
}

/// 基于 QGC USBBoardInfo.json 的 USB 飞控/数传识别器。
class UsbBoardDetector {
  UsbBoardDetector._();
  static final UsbBoardDetector instance = UsbBoardDetector._();

  static const int _pixhawkBaud = 115200;
  static const int _sikRadioBaud = 57600;

  final List<_BoardInfoEntry> _boardInfo = [];
  final List<_FallbackEntry> _descriptionFallback = [];
  final List<_FallbackEntry> _manufacturerFallback = [];
  bool _loaded = false;

  static const List<String> _nameHeuristicKeywords = [
    'ardupilot',
    'aet',
    'pixhawk',
    'chibios',
    'cube',
    'holybro',
    'cuav',
    'mro',
    'fmuv',
    'px4',
  ];

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    await load();
  }

  Future<void> load() async {
    if (_loaded) return;
    try {
      final raw = await rootBundle.loadString('assets/usb_board_info.json');
      final json = jsonDecode(raw) as Map<String, dynamic>;

      for (final item in (json['boardInfo'] as List<dynamic>? ?? [])) {
        if (item is! Map) continue;
        final boardClass = _parseBoardClass(item['boardClass']?.toString());
        if (boardClass == UsbBoardClass.unknown) continue;
        _boardInfo.add(
          _BoardInfoEntry(
            vendorId: _asInt(item['vendorID']),
            productId: _asInt(item['productID']),
            boardClass: boardClass,
            name: item['name']?.toString() ?? 'Unknown',
          ),
        );
      }

      for (final item
          in (json['boardDescriptionFallback'] as List<dynamic>? ?? [])) {
        if (item is! Map) continue;
        final regExp = item['regExp']?.toString();
        if (regExp == null || regExp.isEmpty) continue;
        _descriptionFallback.add(
          _FallbackEntry(
            pattern: RegExp(regExp, caseSensitive: false),
            boardClass: _parseBoardClass(item['boardClass']?.toString()),
            androidOnly: item['androidOnly'] == true,
          ),
        );
      }

      for (final item
          in (json['boardManufacturerFallback'] as List<dynamic>? ?? [])) {
        if (item is! Map) continue;
        final regExp = item['regExp']?.toString();
        if (regExp == null || regExp.isEmpty) continue;
        _manufacturerFallback.add(
          _FallbackEntry(
            pattern: RegExp(regExp, caseSensitive: false),
            boardClass: _parseBoardClass(item['boardClass']?.toString()),
          ),
        );
      }

      _loaded = true;
    } catch (e, st) {
      debugPrint('⚠️ [UsbBoardDetector] 加载 usb_board_info.json 失败: $e\n$st');
    }
  }

  /// 设备唯一键（用于等待列表 / 复合口去重）。
  String devicePortKey(Map<String, dynamic> device) {
    final name = _deviceName(device);
    if (name.isNotEmpty) return name;
    final vid = _deviceVid(device);
    final pid = _devicePid(device);
    final serial = device['serialNumber']?.toString() ?? '';
    return 'vid_${vid}_pid_${pid}_sn_$serial';
  }

  /// 复合 USB 设备去重键（同 VID+PID+序列号）。
  String compositeKey(Map<String, dynamic> device) {
    final vid = _deviceVid(device);
    final pid = _devicePid(device);
    final serial = device['serialNumber']?.toString() ?? '';
    return '${vid}_${pid}_$serial';
  }

  bool isBootloader(Map<String, dynamic> device) {
    final desc = _jointText(device);
    // QGC: description 含 "BL" 表示 bootloader
    if (RegExp(r'\bBL\b', caseSensitive: false).hasMatch(desc)) {
      return true;
    }
    final name = device['name']?.toString() ?? '';
    if (RegExp(r'\bBL\b', caseSensitive: false).hasMatch(name)) {
      return true;
    }
    return false;
  }

  bool isBluetoothPort(Map<String, dynamic> device) {
    final type = device['type']?.toString() ?? '';
    if (type == '蓝牙') return true;
    final desc = _jointText(device).toLowerCase();
    return desc.contains('bluetooth') ||
        desc.contains('蓝牙') ||
        desc.contains('bt ') ||
        desc.contains('bt-');
  }

  UsbBoardMatch? matchDevice(
    Map<String, dynamic> device, {
    bool allowSikRadio = true,
    bool allowPixhawk = true,
  }) {
    if (!_loaded) return null;
    if (isBluetoothPort(device)) return null;

    final vid = _deviceVid(device);
    final pid = _devicePid(device);

    if (vid > 0) {
      for (final entry in _boardInfo) {
        if (entry.vendorId != vid) continue;
        if (entry.productId != 0 && entry.productId != pid) continue;
        final match = _toMatch(entry.boardClass, entry.name);
        if (match == null) continue;
        if (!_allowed(match.boardClass,
            allowPixhawk: allowPixhawk, allowSikRadio: allowSikRadio)) {
          continue;
        }
        return match;
      }
    }

    final description = device['description']?.toString() ?? '';
    for (final fb in _descriptionFallback) {
      if (fb.androidOnly && !Platform.isAndroid) continue;
      if (description.isNotEmpty && fb.pattern.hasMatch(description)) {
        final match = _toMatch(fb.boardClass, description);
        if (match != null &&
            _allowed(match.boardClass,
                allowPixhawk: allowPixhawk, allowSikRadio: allowSikRadio)) {
          return match;
        }
      }
    }

    final manufacturer = device['manufacturer']?.toString() ?? '';
    for (final fb in _manufacturerFallback) {
      if (manufacturer.isNotEmpty && fb.pattern.hasMatch(manufacturer)) {
        final match = _toMatch(fb.boardClass, manufacturer);
        if (match != null &&
            _allowed(match.boardClass,
                allowPixhawk: allowPixhawk, allowSikRadio: allowSikRadio)) {
          return match;
        }
      }
    }

    final joint = _jointText(device).toLowerCase();
    for (final kw in _nameHeuristicKeywords) {
      if (joint.contains(kw)) {
        return UsbBoardMatch(
          boardClass: UsbBoardClass.pixhawk,
          boardName: device['description']?.toString().trim().isNotEmpty == true
              ? device['description'].toString().trim()
              : 'Heuristic match',
          baudRate: _pixhawkBaud,
        );
      }
    }

    // 这里**不**做 VID 兜底：单个设备的匹配保持严格，否则「一台机器上插了
    // 一块 STM32 开发板」也会被当成飞控。兜底放在
    // [findFirstPixhawkDevice] 末尾，且要求「整机只有一个候选串口」。
    return null;
  }

  /// 在设备列表中找第一个可自动连接的飞控（Pixhawk 类）。
  Future<({Map<String, dynamic> device, UsbBoardMatch match})?>
      findFirstPixhawkDevice(
    List<Map<String, dynamic>> devices, {
    bool allowSikRadio = false,
  }) async {
    await ensureLoaded();
    final seenComposite = <String>{};
    for (final device in devices) {
      if (isBluetoothPort(device)) continue;
      if (isBootloader(device)) continue;
      final ck = compositeKey(device);
      if (ck != '0_0_' && !seenComposite.add(ck)) continue;
      final match = matchDevice(
        device,
        allowPixhawk: true,
        allowSikRadio: allowSikRadio,
      );
      if (match == null || !match.isAutoConnectable) continue;
      if (!allowSikRadio && match.boardClass == UsbBoardClass.sikRadio) {
        continue;
      }
      if (match.boardClass == UsbBoardClass.pixhawk ||
          (allowSikRadio && match.boardClass == UsbBoardClass.sikRadio)) {
        return (device: device, match: match);
      }
    }

    // 兜底：板厂刷了自家固件、USB iProduct 只写「USB 串行设备」时，
    // usb_board_info.json 完全匹配不到，自动连接永远不触发。
    //
    // 但这里必须**保守**：只有「整台机器上就这一个疑似飞控的串口」才认，
    // 否则插着 STM32 开发板 + 一块飞控时会把开发板当成飞机连上。
    // 判据用 UsbPortPriority 的白名单 VID（STM32 / pid.codes / 3DR /
    // Holybro / Hex），RP2040、NXP 与 UART 桥一律排除。
    Map<String, dynamic>? soleCandidate;
    var candidateCount = 0;
    for (final device in devices) {
      if (isBluetoothPort(device)) continue;
      if (isBootloader(device)) continue;
      if (!UsbPortPriority.isLikelyFlightControllerCdc(device)) continue;
      candidateCount++;
      soleCandidate = device;
      if (candidateCount > 1) break;
    }
    if (candidateCount == 1 && soleCandidate != null) {
      final desc = soleCandidate['description']?.toString().trim() ?? '';
      return (
        device: soleCandidate,
        match: UsbBoardMatch(
          boardClass: UsbBoardClass.pixhawk,
          boardName: desc.isNotEmpty ? desc : 'USB CDC flight controller',
          baudRate: _pixhawkBaud,
        ),
      );
    }
    return null;
  }

  String connectDeviceName(Map<String, dynamic> device) {
    final name = _deviceName(device);
    return name;
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _deviceVid(Map<String, dynamic> device) =>
      _asInt(device['vendorId'] ?? device['vendorID']);

  int _devicePid(Map<String, dynamic> device) =>
      _asInt(device['productId'] ?? device['productID']);

  String _deviceName(Map<String, dynamic> device) {
    final name = device['name']?.toString() ?? '';
    if (name.isNotEmpty) return name;
    return device['deviceName']?.toString() ?? '';
  }

  String _jointText(Map<String, dynamic> device) {
    final parts = <String>[
      device['name']?.toString() ?? '',
      device['deviceName']?.toString() ?? '',
      device['description']?.toString() ?? '',
      device['manufacturer']?.toString() ?? '',
      device['productName']?.toString() ?? '',
    ];
    return parts.where((e) => e.isNotEmpty).join(' ');
  }

  UsbBoardClass _parseBoardClass(String? raw) {
    switch (raw) {
      case 'Pixhawk':
        return UsbBoardClass.pixhawk;
      case 'SiK Radio':
        return UsbBoardClass.sikRadio;
      case 'RTK GPS':
        return UsbBoardClass.rtkGps;
      case 'OpenPilot':
        return UsbBoardClass.openPilot;
      default:
        return UsbBoardClass.unknown;
    }
  }

  UsbBoardMatch? _toMatch(UsbBoardClass boardClass, String name) {
    switch (boardClass) {
      case UsbBoardClass.pixhawk:
        return UsbBoardMatch(
          boardClass: boardClass,
          boardName: name,
          baudRate: _pixhawkBaud,
        );
      case UsbBoardClass.sikRadio:
        return UsbBoardMatch(
          boardClass: boardClass,
          boardName: name,
          baudRate: _sikRadioBaud,
        );
      case UsbBoardClass.rtkGps:
      case UsbBoardClass.openPilot:
      case UsbBoardClass.unknown:
        return null;
    }
  }

  bool _allowed(
    UsbBoardClass boardClass, {
    required bool allowPixhawk,
    required bool allowSikRadio,
  }) {
    switch (boardClass) {
      case UsbBoardClass.pixhawk:
        return allowPixhawk;
      case UsbBoardClass.sikRadio:
        return allowSikRadio;
      default:
        return false;
    }
  }
}
