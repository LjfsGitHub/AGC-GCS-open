import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../services/connection_service.dart';
import '../services/msp/msp_client.dart';
import '../services/msp/msp_setting_info_cache.dart';
import '../protocol/msp/msp_frame.dart';

/// INAV/MSP 连接与基础信息状态（用于 UI 顶部状态区）
class MspProvider with ChangeNotifier {
  final ConnectionService _connectionService;
  final MspClient _client;

  bool _isLoading = false;
  String? _error;

  // 基础信息（参考 INAV Configurator MSPHelper.js）
  int? _mspProtocolVersion;
  String? _apiVersion; // e.g. "1.47.0"
  String? _fcVariant; // "INAV"
  String? _fcVersion; // e.g. "9.0.0"
  String? _buildInfo; // "YYYY-MM-DD HH:MM:SS"
  String? _boardId; // 4 chars
  int? _boardVersion;
  String? _target; // optional

  MspProvider({ConnectionService? connectionService, MspClient? client})
      : _connectionService = connectionService ?? ConnectionService(),
        _client = client ??
            (connectionService ?? ConnectionService()).sharedMspClient;

  bool get isLoading => _isLoading;
  String? get error => _error;

  bool get isConnected => _connectionService.isConnected;
  ProtocolType get protocol => _connectionService.detectedProtocol;

  int? get mspProtocolVersion => _mspProtocolVersion;
  String? get apiVersion => _apiVersion;
  String? get fcVariant => _fcVariant;
  String? get fcVersion => _fcVersion;
  String? get buildInfo => _buildInfo;
  String? get boardId => _boardId;
  int? get boardVersion => _boardVersion;
  String? get target => _target;

  MspClient get client => _client;
  ConnectionService get connectionService => _connectionService;

  /// setting 元信息缓存的作用域名，与官方 `settingsCache.getSetingKey()` 同构：
  /// `target_flightControllerVersion_buildInfo`。
  ///
  /// 三者都可能为空（老固件不回答 BOARD_INFO / BUILD_INFO），此时用已知字段拼，
  /// 拼不出东西就返回 null —— 缓存退化为「仅本次连接有效」。
  String? get settingCacheScope {
    final parts = <String>[
      (_target ?? _fcVariant ?? '').trim(),
      (_fcVersion ?? '').trim(),
      (_buildInfo ?? '').trim(),
    ].where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return null;
    return parts.join('_');
  }

  /// 是否有一次「重启后重连」正在进行（页面可据此显示重连中）。
  bool get isReconnectingAfterReboot => _rebootReconnectInProgress;
  bool _rebootReconnectInProgress = false;

  /// Align with INAV Configurator: after reboot, auto reconnect to the last
  /// connection settings (USB/TCP/UDP) without waiting for the 30s monitor timeout.
  ///
  /// 与官方 `serial_backend.js` 的 `reinitializeConnection` 同构：
  /// 1. 发出 `MSP_SET_REBOOT` 后飞控会先掉串口，**立刻**开始按几百毫秒的间隔
  ///    重试打开，而不是等连接监控的「N 秒没数据」兜底（USB+MSP 的兜底阈值
  ///    是 180s，等于永远等不到）；
  /// 2. 「串口打开成功」不算连上 —— 刚重新枚举出来的 COM 口有几秒钟不回答
  ///    任何 MSP，必须真的收到 `MSP_API_VERSION` 回包才算数，否则关掉重试；
  /// 3. 连上后再补一次确认（飞控可能刚好在重连瞬间又重启），最后重读
  ///    版本/身份，让能力协商和关于页不至于停在旧值。
  Future<void> reconnectAfterReboot() async {
    if (_rebootReconnectInProgress) return;
    _rebootReconnectInProgress = true;
    // 重连（尤其是刷完固件后）必须清空飞控身份缓存：否则 refreshBasicInfo 的
    // `!force && _fcVersion != null` 早退会让界面一直显示旧版本，能力协商/关于页
    // 的版本判定也随之失真（例如从 9.x 刷到 10.x 仍按旧版本走）。
    clearFcIdentity();
    notifyListeners();
    try {
      for (var round = 0; round < 3; round++) {
        final connected = await _connectionService.reconnectFromSavedSettings(
          // 第一轮等 700ms 就够：INAV 收到重启命令后几十毫秒内 USB CDC 就掉了。
          initialDelay: round == 0
              ? const Duration(milliseconds: 700)
              : const Duration(milliseconds: 500),
          maxAttempts: round == 0 ? 12 : 6,
          retryDelay: const Duration(milliseconds: 500),
        );
        if (!connected) continue;
        if (!await _linkAnswersMsp()) {
          // 口开了但飞控还没活：关掉重来，别把「已连接」的假象留给界面。
          try {
            await _connectionService.disconnect(silently: true);
          } catch (_) {}
          continue;
        }
        await refreshBasicInfo(force: true);
        // 判活只看链路本身：refreshBasicInfo 在「另一个刷新正在进行」时会
        // 直接早退（`if (_isLoading) return`），不能拿版本字段判死一条好链路。
        if (!_connectionService.isConnected) continue;
        // 最后再确认一次：刚好在「飞控重启中但旧会话还活着」的窗口里连上时，
        // 上一次探活会通过，几百毫秒后链路就死了。这里补一次，避免留下死链。
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (!_connectionService.isConnected || !await _linkAnswersMsp()) {
          try {
            await _connectionService.disconnect(silently: true);
          } catch (_) {}
          continue;
        }
        return;
      }
    } catch (_) {
      // 重连失败不往上抛：EEPROM 已经写完，重启本身是成功的，UI 只提示即可。
    } finally {
      _rebootReconnectInProgress = false;
      notifyListeners();
    }
  }

  /// 主动探活：发一次 `MSP_API_VERSION`，有合法回包才算链路真的活着。
  ///
  /// MAVLink 飞控（心跳已被确认）不适用，直接认为活着，别把好链路判死。
  Future<bool> _linkAnswersMsp() async {
    if (!_connectionService.isConnected) return false;
    if (_connectionService.mavlinkHeartbeatConfirmed) return true;
    try {
      return await _connectionService.probeMspProtocol();
    } catch (_) {
      return false;
    }
  }

  /// 清空飞控身份/版本相关缓存，使下次 refreshBasicInfo 重新从飞控读取。
  void clearFcIdentity() {
    _fcVariant = null;
    _fcVersion = null;
    _apiVersion = null;
    _target = null;
    _boardId = null;
    _boardVersion = null;
    _buildInfo = null;
    _client.firmwareMajor = null;
    MspSettingInfoCache.clear();
  }

  Future<void> refreshBasicInfo({bool force = false}) async {
    if (_isLoading) return;
    if (!force && _fcVersion != null && _fcVariant != null) return;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (!_connectionService.isConnected) {
        throw const MspException('未连接，无法读取 MSP 信息');
      }
      if (_connectionService.detectedProtocol != ProtocolType.msp) {
        throw const MspException('当前连接协议不是 MSP');
      }

      _client.start();

      Future<MspResponse> reqBasic(int code, {Duration? timeout}) async {
        final t = timeout ?? const Duration(milliseconds: 1200);
        try {
          return await _client.request(
            code: code,
            version: MspProtocolVersion.v1,
            timeout: t,
            retries: 2,
          );
        } catch (_) {
          return await _client.request(
            code: code,
            version: MspProtocolVersion.v2,
            timeout: t,
            retries: 2,
          );
        }
      }

      // MSP_API_VERSION (1)
      final apiResp = await reqBasic(1);
      _parseApiVersion(apiResp.payload);

      // MSP_FC_VARIANT (2)
      final variantResp = await reqBasic(2);
      _fcVariant = ascii
          .decode(variantResp.payload.take(4).toList(), allowInvalid: true)
          .trim();

      // MSP_FC_VERSION (3)
      final fcVerResp = await reqBasic(3);
      _fcVersion = _parseXyz3(fcVerResp.payload);
      // 供 MspClient 做「老固件危险命令」门禁（7.x/8.x 的 0x2022 会打死飞控）。
      _client.firmwareMajor =
          int.tryParse(_fcVersion!.split('.').first);

      // MSP_BOARD_INFO (4)
      final boardResp = await reqBasic(4, timeout: const Duration(milliseconds: 1500));
      _parseBoardInfo(boardResp.payload);

      // MSP_BUILD_INFO (5)
      final buildResp = await reqBasic(5, timeout: const Duration(milliseconds: 1500));
      _buildInfo = _parseBuildInfo(buildResp.payload);

      // 固件身份已齐全：切到对应的 setting 元信息缓存作用域。
      // 官方 settingsCache.js 的 key 前缀就是 target + 版本 + 构建号。
      await MspSettingInfoCache.configureScope(settingCacheScope);
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _parseApiVersion(Uint8List payload) {
    if (payload.length < 3) return;
    // [0]=mspProtocolVersion, [1]=apiMajor, [2]=apiMinor
    _mspProtocolVersion = payload[0];
    final major = payload[1];
    final minor = payload[2];
    _apiVersion = '$major.$minor.0';
  }

  String _parseXyz3(Uint8List payload) {
    if (payload.length < 3) return '0.0.0';
    return '${payload[0]}.${payload[1]}.${payload[2]}';
  }

  void _parseBoardInfo(Uint8List payload) {
    if (payload.length < 6) return;
    _boardId = ascii.decode(payload.sublist(0, 4), allowInvalid: true).trim();
    final bd = ByteData.sublistView(payload);
    _boardVersion = bd.getUint16(4, Endian.little);

    // INAV 在 >4.1.0 时附加更多字段（osdUsed/compat/targetName），这里先做弱解析
    if (_fcVersion != null && _compareSemver(_fcVersion!, '4.1.0') > 0) {
      var offset = 6;
      if (payload.length >= offset + 3) {
        // osdUsed, commCompatability
        offset += 2;
        final targetLen = payload[offset];
        offset += 1;
        if (payload.length >= offset + targetLen) {
          _target = ascii
              .decode(payload.sublist(offset, offset + targetLen),
                  allowInvalid: true)
              .trim();
        }
      }
    }
  }

  String _parseBuildInfo(Uint8List payload) {
    // date(11) + time(8) with a space in between in INAV helper display
    // MSP payload 一般是 ASCII，长度不足时直接按可见字符拼接
    final s = ascii.decode(payload, allowInvalid: true);
    return s.trim();
  }

  int _compareSemver(String a, String b) {
    List<int> parse(String v) {
      final parts = v.split('.');
      int p(int i) => (i < parts.length) ? int.tryParse(parts[i]) ?? 0 : 0;
      return [p(0), p(1), p(2)];
    }

    final va = parse(a);
    final vb = parse(b);
    for (var i = 0; i < 3; i++) {
      if (va[i] != vb[i]) return va[i] < vb[i] ? -1 : 1;
    }
    return 0;
  }
}
