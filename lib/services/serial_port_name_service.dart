import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'mavlink_ftp_service.dart';

/// 串口 Port 名称服务（对齐 Mission Planner [ConfigSerial.cs]）。
///
/// 1. 通过 MAVLink FTP 读取飞控 `@SYS/uarts.txt`（SERIALn -> 板载口名）
/// 2. 板载口名可为 UART2 / TELEM1 等，**不必与 SERIAL 编号相同**（MP 同理）
/// 3. 仅在尚未读到映射时临时显示 UARTn；读到后立即替换为真实口名
/// 4. 读取 [BRD_SERn_RTSCTS] 追加 RTS/CTS 后缀
class SerialPortNameService extends ChangeNotifier {
  static final SerialPortNameService _instance =
      SerialPortNameService._internal();
  factory SerialPortNameService() => _instance;
  SerialPortNameService._internal();

  /// 从飞控 uarts.txt 解析：{1: "UART2", 2: "UART3", ...}
  final Map<int, String> _uartNamesFromFC = {};

  bool _hasTriedReadFromFC = false;
  bool _isLoading = false;
  Future<bool>? _loadInFlight;
  int? _lastTargetSystemId;
  int? _lastTargetComponentId;

  bool get hasUartNamesFromFC => _uartNamesFromFC.isNotEmpty;
  bool get isLoading => _isLoading;
  Map<int, String> get uartNamesFromFC => Map.unmodifiable(_uartNamesFromFC);

  void resetForConnectionTarget(int targetSystemId, int targetComponentId) {
    if (_lastTargetSystemId == targetSystemId &&
        _lastTargetComponentId == targetComponentId) {
      return;
    }
    clearUartNamesFromFC();
    _lastTargetSystemId = targetSystemId;
    _lastTargetComponentId = targetComponentId;
  }

  void clearOnDisconnect() {
    clearUartNamesFromFC();
    _lastTargetSystemId = null;
    _lastTargetComponentId = null;
  }

  /// 从飞控读取 Port 名称（MAVLink FTP `@SYS/uarts.txt`）。
  /// 参考 Mission Planner: ConfigSerial.cs Activate()
  ///
  /// [ftpService] 必须使用 [TelemetryProvider] 持有的共享实例。
  Future<bool> loadPortNamesFromFC(
    MavlinkFtpService ftpService,
    int targetSystemId,
    int targetComponentId, {
    bool force = false,
  }) async {
    resetForConnectionTarget(targetSystemId, targetComponentId);

    if (!force && _uartNamesFromFC.isNotEmpty) {
      return true;
    }
    final inFlight = _loadInFlight;
    if (inFlight != null) {
      return inFlight;
    }
    // 已尝试且失败过：允许 force 或尚未成功时再次尝试
    if (!force && _hasTriedReadFromFC && _uartNamesFromFC.isEmpty) {
      // 首次失败后允许再试一次（例如 FTP 尚未就绪）
    }

    _isLoading = true;
    _hasTriedReadFromFC = true;
    final Future<bool> flight = _readUartsFile(
      ftpService,
      targetSystemId,
      targetComponentId,
    );
    _loadInFlight = flight;
    try {
      return await flight;
    } finally {
      if (identical(_loadInFlight, flight)) {
        _loadInFlight = null;
      }
    }
  }

  Future<bool> _readUartsFile(
    MavlinkFtpService ftpService,
    int targetSystemId,
    int targetComponentId,
  ) async {
    try {
      const filename = '@SYS/uarts.txt';
      debugPrint(
          '📥 [SerialPortNameService] 开始从飞控读取 $filename (sys=$targetSystemId comp=$targetComponentId)');

      final fileData = await ftpService.getFile(
        filename,
        onProgress: (message, progress) {
          debugPrint('📊 [SerialPortNameService] $message: $progress%');
        },
      );

      if (fileData == null || fileData.isEmpty) {
        debugPrint(
            '⚠️ [SerialPortNameService] 无法从飞控读取 uarts.txt（文件为空或不存在）');
        return false;
      }

      final content = utf8.decode(fileData, allowMalformed: true);
      debugPrint(
          '📄 [SerialPortNameService] uarts.txt 原文 (${fileData.length} bytes):\n$content');

      _parseUartsTxt(content);
      debugPrint(
          '✅ [SerialPortNameService] 成功解析 ${_uartNamesFromFC.length} 个 Port 名称: $_uartNamesFromFC');
      return _uartNamesFromFC.isNotEmpty;
    } catch (e, stackTrace) {
      debugPrint('❌ [SerialPortNameService] 从飞控读取 Port 名称失败: $e');
      debugPrint('堆栈: $stackTrace');
      // 失败允许后续重试
      _hasTriedReadFromFC = false;
      return false;
    } finally {
      _isLoading = false;
    }
  }

  /// 解析 uarts.txt，逻辑与 MP ConfigSerial.cs 一致。
  ///
  /// 实际格式（UART 编号常与 SERIAL 不一致）：
  /// `SERIAL1 UART2 TX*= 581 RX*= 0 ...`
  /// MP：`s[0]=SERIAL1`, `s[1]=UART2`
  /// 测试与诊断用：直接喂入 `@SYS/uarts.txt` 文本。
  void applyUartsTxt(String content) => _parseUartsTxt(content);

  void _parseUartsTxt(String content) {
    _uartNamesFromFC.clear();
    for (final rawLine in content.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      // MP 用 Split(' ')；空白拆分更稳妥（多空格/制表符）
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length < 2) continue;

      final serialKey = parts[0];
      // MP：s[0].Substring(0, 6) == "SERIAL"（区分大小写）；飞控一般大写
      if (serialKey.length < 7 ||
          serialKey.substring(0, 6).toUpperCase() != 'SERIAL') {
        continue;
      }

      final portNum = int.tryParse(serialKey.substring(6));
      if (portNum == null || portNum <= 0) continue;

      final uartName = _extractHardwarePortToken(parts);
      if (uartName == null) continue;

      _uartNamesFromFC[portNum] = uartName;
      debugPrint(
          '✅ [SerialPortNameService] 解析 Port: SERIAL$portNum -> $uartName');
    }
    notifyListeners();
  }

  String? _extractHardwarePortToken(List<String> parts) {
    if (parts.length < 2) return null;
    // 新固件有时把口名放在行尾括号里：`... connected (GPS1)`。
    final last = parts.last.trim();
    if (last.startsWith('(') && last.endsWith(')') && last.length > 2) {
      final inner = last.substring(1, last.length - 1).trim();
      if (inner.isNotEmpty && !_isUartStatToken(inner)) return inner;
    }
    for (var i = 1; i < parts.length; i++) {
      final candidate = parts[i].trim();
      if (candidate.isEmpty || _isUartStatToken(candidate)) continue;
      if (candidate.startsWith('(')) continue;
      return candidate;
    }
    return null;
  }

  bool _isUartStatToken(String token) {
    final upper = token.toUpperCase();
    return upper.startsWith('TX') ||
        upper.startsWith('RX') ||
        upper == '=' ||
        upper.startsWith('FLOW') ||
        upper.startsWith('FE=') ||
        upper.startsWith('OE=') ||
        upper.startsWith('NE=') ||
        upper == 'CONNECTED' ||
        upper.startsWith('NOT');
  }

  void setUartNamesFromFC(Map<int, String> names) {
    _uartNamesFromFC
      ..clear()
      ..addAll(names);
    _hasTriedReadFromFC = true;
    notifyListeners();
  }

  void clearUartNamesFromFC() {
    _uartNamesFromFC.clear();
    _hasTriedReadFromFC = false;
    _isLoading = false;
    notifyListeners();
  }

  /// 飞控硬件端口名：优先 uarts.txt 真实映射；未读到前临时 UARTn。
  String getHardwarePortName(int portNum, Map<String, dynamic> parameters) {
    var uartName = _uartNamesFromFC[portNum]?.trim() ?? '';
    if (uartName.isEmpty) {
      // 临时占位；FTP 成功后 ListenableBuilder 会刷新为真实 UART2/UART3…
      uartName = 'UART$portNum';
    }

    final ctsValue = _readIntParam(parameters, 'BRD_SER${portNum}_RTSCTS');
    if (ctsValue == 1) {
      uartName = '$uartName (RTS/CTS)';
    } else if (ctsValue == 2) {
      uartName = '$uartName (RTS/CTS Auto)';
    }

    return uartName.trim();
  }

  String getPortName(
    int portNum,
    Map<String, dynamic> parameters, {
    int autopilotType = 3,
  }) {
    return getHardwarePortName(portNum, parameters);
  }

  Map<int, String> getAllPortNames(
    Map<String, dynamic> parameters, {
    int maxPorts = 8,
    int autopilotType = 3,
  }) {
    final Map<int, String> result = {};
    for (int i = 1; i <= maxPorts; i++) {
      result[i] = getHardwarePortName(i, parameters);
    }
    return result;
  }

  int? _readIntParam(Map<String, dynamic> parameters, String name) {
    try {
      final key = parameters.keys.firstWhere(
        (k) => k.toString().toUpperCase() == name.toUpperCase(),
      );
      final value = parameters[key];
      if (value == null) return null;
      return (value as num).toInt();
    } catch (_) {
      return null;
    }
  }
}
