import 'package:flutter/foundation.dart';

import '../providers/msp_provider.dart';
import '../services/connection_service.dart';
import '../services/msp/msp_codes.dart';
import '../utils/app_text.dart';

enum CapabilityVisibility { supported, readOnly, hidden }

class CapabilityState {
  final CapabilityVisibility visibility;
  final String reason;

  const CapabilityState(this.visibility, this.reason);

  bool get isSupported => visibility == CapabilityVisibility.supported;
  bool get isReadOnly => visibility == CapabilityVisibility.readOnly;
  bool get isHidden => visibility == CapabilityVisibility.hidden;
}

/// INAV 能力协商：根据固件版本范围 + MSP 命令探测（probe）决定菜单项可用性。
class InavCapabilitiesProvider with ChangeNotifier {
  /// 已验证范围的 major 下限（含），当前为 9.x 及以上（开区间，含 10.x/11.x）。
  ///
  /// 不要写死上界：`major >= 9 && major < 10` 会把 10.x 一律判为兼容模式只读，
  /// 但 10.x 的 API 版本仍是 2.6、任务命令也没变。固件大版本升级时，
  /// 新版本默认按「已验证」放行，功能差异交给 probe + 页内兜底处理。
  static const int verifiedVersionMin = 9;

  final MspProvider _msp;
  final ConnectionService _cs;

  bool _isLoading = false;
  String? _error;

  final Map<String, CapabilityState> _capabilities = {};

  InavCapabilitiesProvider(
      {required MspProvider mspProvider, ConnectionService? connectionService})
      : _msp = mspProvider,
        _cs = connectionService ?? ConnectionService();

  bool get isLoading => _isLoading;
  String? get error => _error;

  CapabilityState stateOf(String id) =>
      _capabilities[id] ??
      const CapabilityState(CapabilityVisibility.supported, '');

  Map<String, CapabilityState> get all => Map.unmodifiable(_capabilities);

  /// 判断固件版本是否在已验证范围内（供 UI 与文档一致）。
  static bool isInVerifiedRange(String? fcVersion) {
    if (fcVersion == null || fcVersion.isEmpty) return false;
    final p = fcVersion.split('.');
    final major = int.tryParse(p.isNotEmpty ? p[0] : '') ?? 0;
    return major >= verifiedVersionMin;
  }

  bool _isInVerifiedRange(String? fcVersion) => isInVerifiedRange(fcVersion);

  Future<void> refresh() async {
    if (_isLoading) return;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (!_cs.isConnected || _cs.detectedProtocol != ProtocolType.msp) {
        throw Exception('当前未处于 MSP 连接，无法协商能力');
      }

      // 确保基础信息已拉取（用于版本范围判断）
      if (_msp.fcVersion == null) {
        await _msp.refreshBasicInfo();
      }

      final inRange = _isInVerifiedRange(_msp.fcVersion);
      final client = _msp.client..start();

      // 规则：范围外默认高风险模块只读，但仍以 probe 为准做降级
      CapabilityState ro(String reason) =>
          CapabilityState(CapabilityVisibility.readOnly, reason);
      CapabilityState ok(String reason) =>
          CapabilityState(CapabilityVisibility.supported, reason);

      /// 官方（`js/configurator_main.js:135-152`）只按连接状态放行 tab，
      /// 固件对某条命令回 unsupported 时页面照样能打开（见 `js/msp.js:226-235`
      /// 与 `js/msp/MSPHelper.js:109`）。因此探测失败只降级为「只读 + 页内提示」，
      /// 不再把整个页面封禁（旧实现会让 led_strip / mission_control 永远进不去）。
      CapabilityState cap(bool? supported, String reason) =>
          supported == false ? ro(reason) : ok('');
      /// 超时 / 队列繁忙返回 null（按支持处理）；只有固件明确回复不支持才返回 false。
      /// 不能让一次繁忙探测把页面永久封掉。
      Future<bool?> probeOrNull(int code, [int ms = 600]) =>
          client.probeOrNull(code, timeout: Duration(milliseconds: ms));

      bool? allOf(List<bool?> xs) => xs.any((e) => e == false)
          ? false
          : (xs.every((e) => e == true) ? true : null);
      bool? anyOf(List<bool?> xs) => xs.any((e) => e == true)
          ? true
          : (xs.every((e) => e == false) ? false : null);

      // setup：至少能读 status/analog
      final setupA = await probeOrNull(0x2000);
      final setupB = setupA == true ? null : await probeOrNull(101);
      final setupOk = anyOf([setupA, setupB]);
      _capabilities['setup'] = cap(setupOk, AppText.ui('固件不支持状态查询'));

      // calibration：MSP_CALIBRATION_DATA
      final calOk = await probeOrNull(14);
      _capabilities['calibration'] = cap(calOk, AppText.ui('固件不支持校准数据'));

      // 通用 settings：依赖 PG_LIST + SETTING_INFO + SETTING
      final hasPgList = await probeOrNull(MspCodes.msp2CommonPgList);
      final hasSettingInfo = await probeOrNull(MspCodes.msp2CommonSettingInfo);
      final hasSetting = await probeOrNull(MspCodes.mspv2Setting);
      _capabilities['search'] = cap(
          allOf([hasPgList, hasSettingInfo, hasSetting]),
          AppText.ui('固件不支持 Setting API'));

      // ports：serial config（固件支持即允许编辑，不做版本限制）
      final portsOk = await probeOrNull(MspCodes.msp2CfSerialConfig, 800);
      _capabilities['ports'] = cap(portsOk, AppText.ui('固件不支持Port配置'));

      // receiver：RC + RX_MAP + RX_CONFIG
      final rcOk = await probeOrNull(105);
      final rxMapOk = await probeOrNull(64);
      final rxCfgOk = await probeOrNull(44);
      _capabilities['receiver'] = cap(allOf([rcOk, rxMapOk, rxCfgOk]),
          AppText.ui('固件不支持接收机相关命令'));

      // modes：MODE_RANGES + BOXIDS
      final modeRangesOk = await probeOrNull(34);
      final boxIdsOk = await probeOrNull(119);
      _capabilities['auxiliary'] =
          cap(allOf([modeRangesOk, boxIdsOk]), AppText.ui('固件不支持模式配置'));

      // adjustments：MSP_ADJUSTMENT_RANGES
      final adjOk = await probeOrNull(52);
      _capabilities['adjustments'] =
          cap(adjOk, AppText.ui('固件不支持调整配置'));

      // failsafe：FAILSAFE_CONFIG（固件支持即允许编辑）
      final fsOk = await probeOrNull(75, 800);
      _capabilities['failsafe'] = cap(fsOk, AppText.ui('固件不支持失控配置'));

      // gps：features + serial ports + misc 相关（先以 portsOk 为门槛）
      _capabilities['gps'] = cap(portsOk, AppText.ui('需要Port配置能力'));

      // magnetometer：板级对齐 + 罗盘校准（依赖 setup/status）
      _capabilities['magnetometer'] =
          cap(setupOk, AppText.ui('需要状态/传感器能力'));

      // sensors：原始传感器数据/图表（依赖 SENSOR_STATUS 或 RAW_IMU 等）
      final sensorA = await probeOrNull(101, 500);
      final sensorB = sensorA == true ? null : await probeOrNull(102, 500);
      final sensorOk = anyOf([sensorA, sensorB]);
      _capabilities['sensors'] =
          cap(sensorOk, AppText.ui('固件不支持传感器状态'));

      // osd：OSD layouts/prefs（固件支持即允许编辑）
      final osdOk = await probeOrNull(0x2012, 800);
      _capabilities['osd'] = cap(osdOk, AppText.ui('固件不支持 OSD 命令'));

      // led：LED strip config ex（固件支持即允许编辑）
      final ledOk = await probeOrNull(0x2048, 800);
      _capabilities['led_strip'] = cap(ledOk,
          AppText.tr('固件不支持 LED strip 命令；页面仍可打开，写入可能无效',
              'Firmware does not support LED strip commands; page stays open, writes may fail'));

      // blackbox：summary/config（固件支持即允许编辑）
      final bbA = await probeOrNull(70, 800);
      final bbB = bbA == true ? null : await probeOrNull(0x201A, 800);
      final bbOk = anyOf([bbA, bbB]);
      _capabilities['onboard_logging'] =
          cap(bbOk, AppText.ui('固件不支持黑盒/存储命令'));

      // configuration：Setting API。8.0.1 等旧版固件 probe 可能失败，改为 MSP Connection successful即可进入，页面内会处理 API 不可用
      _capabilities['configuration'] = cap(anyOf([hasSetting, setupOk]),
          AppText.ui('需要 MSP 连接'));

      // programming：Logic Conditions + Programming PID（probe 任一支持即显示）
      //
      // 7.x/8.x 上**绝不能**发 0x2022：实测 INAV 7.1.2 收到空载荷的
      // MSP2_INAV_LOGIC_CONDITIONS 会因应答缓冲溢出直接死机（USB 还在但 MSP
      // 不再回包，只能断电恢复），随后整条链路卡死、页面全部「不支持」。
      // MspClient 里还有一层门禁兜底，这里先按版本跳过，省一次必死的往返。
      final fwMajor = int.tryParse((_msp.fcVersion ?? '').split('.').first) ?? 0;
      if (fwMajor >= 9) {
        final lcOk = await probeOrNull(MspCodes.msp2InavLogicConditions);
        final progPidOk = await probeOrNull(MspCodes.msp2InavProgrammingPid);
        _capabilities['programming'] = cap(anyOf([lcOk, progPidOk]),
            AppText.ui('固件不支持 Logic Conditions 或 Programming PID'));
      } else {
        _capabilities['programming'] =
            ro(AppText.tr('INAV 7/8 不支持编程框架（该探测会让固件死机，已跳过）',
                'INAV 7/8 has no programming framework (probe skipped: it hangs the FC)'));
      }

      // pid/mixer/outputs/advanced_tuning：先默认可见
      _capabilities['pid_tuning'] = ok('');
      _capabilities['mixer'] = ok('');
      _capabilities['outputs'] = ok('');
      _capabilities['advanced_tuning'] = ok('');
      // Mission：只用读命令探测。历史上这里还 probe 了写命令 209（MSP_SET_WP），
      // 但 209 要求 21 字节 payload，空载荷探测会收到 MSP_RESULT_ERROR（$M!），
      // 被误判为「固件不支持」→ 全版本 Mission 只读。写能力交给首次真实写入判定。
      final wpInfoOk = await probeOrNull(20, 800);
      final wpGetOk = await probeOrNull(118, 800);
      final missionOk = allOf([wpInfoOk, wpGetOk]);
      if (missionOk == false) {
        // 三条里任一明确不支持：只允许本地规划，飞控读写按钮置灰 + 页内横幅。
        // 官方 mission_control 在未连接时也照样能打开（index.html:233）。
        _capabilities['mission_control'] =
            ro(AppText.tr('固件不支持任务航点命令；可离线规划，飞控读写不可用',
                  'Firmware does not support waypoint commands; offline planning works, FC I/O is disabled'));
      } else {
        _capabilities['mission_control'] =
            inRange ? ok('') : ro(AppText.ui('兼容模式：默认只读'));
      }
      _capabilities['cli'] = ok('');
      _capabilities['help'] = ok('');
      // logging：GCS 侧日志（tabs/logging.html），先与 onboard_logging 共用能力或默认可见
      _capabilities['logging'] =
          cap(bbOk, AppText.ui('依赖存储/黑匣子能力'));
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
