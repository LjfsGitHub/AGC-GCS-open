import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/inav/inav_sitl_models.dart';

/// SITL 页的状态（对应官方 `tabs/sitl.js`）。
///
/// **能力边界（重要，不要假装）**：官方 `SITLProcess.spawn()` 通过 Electron
/// 主进程拉起随配置器分发的 `inav_SITL.exe`（`js/sitl.js:104-190`）。
/// 我方是独立 Flutter 应用，仓库里既没有 SITL 引擎二进制，也没有跨进程托管，
/// 因此这里**不做进程托管**，改为：
/// 1. 完整保存配置；
/// 2. 按官方同样的参数规则拼出可直接执行的命令行（`--path/--sim/--useimu/
///    --simip/--simport/--chanmap` 与串口一组），供用户在终端启动。
/// 这样按钮不是死控件，也不会谎报"已在应用内启动"。
class InavSitlProvider extends ChangeNotifier {
  static const _kProfiles = 'inav_sitl_profiles';
  static const _kLast = 'inav_sitl_last_profile';

  /// 内置 3 个标准档案 + 用户档案。
  List<InavSitlProfile> _profiles = List.of(inavSitlStdProfiles);
  int _selectedIndex = 0;
  bool _loaded = false;
  String? _error;

  final List<String> _log = <String>[];

  List<InavSitlProfile> get profiles => List.unmodifiable(_profiles);
  int get selectedIndex => _selectedIndex;
  bool get isLoaded => _loaded;
  String? get error => _error;
  List<String> get log => List.unmodifiable(_log);

  InavSitlProfile get current {
    final raw = _profiles[_selectedIndex.clamp(0, _profiles.length - 1)];
    // 官方 `updateSim()`（`tabs/sitl.js:424-443`）每次切档案/切模拟器都会用
    // 固定端口覆盖 port。放在 getter 里归一，读的地方就都拿到同一个值。
    return raw.withSimPortFixed();
  }

  InavSitlSimulator get currentSimulator {
    final name = current.sim;
    return inavSitlSimulators.firstWhere(
      (s) => s.name == name,
      orElse: () => inavSitlSimulators.first,
    );
  }

  InavSitlSerialProtocol? get currentProtocol {
    for (final p in inavSitlSerialProtocols) {
      if (p.name == current.serialProtocol) return p;
    }
    return null;
  }

  /// 官方协议下拉里的 `manual`（`tabs/sitl.js:390` 的
  /// `<option value="manual">Manual</option>`）：此时波特率/停止位/校验位由用户填，
  /// 其余预设则是「选预设 → 三个框禁用并回填预设值」（`:319-342`）。
  bool get isManualSerial => current.serialProtocol == 'manual';

  /// 实际下发用的串口参数。预设走预设表，`manual` 走档案里手填的三个值
  /// （官方 `serialOptions` 分支，`tabs/sitl.js:219-238`）。
  ({int baudRate, String stopBits, String parity}) get effectiveSerialSettings {
    if (isManualSerial) {
      return (
        baudRate: current.baudRate ?? 115200,
        stopBits: current.stopBits ?? 'One',
        parity: current.parity ?? 'None',
      );
    }
    final proto = currentProtocol;
    return (
      baudRate: proto?.baudRate ?? current.baudRate ?? 115200,
      stopBits: proto?.stopBits ?? current.stopBits ?? 'One',
      parity: proto?.parity ?? current.parity ?? 'None',
    );
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kProfiles);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw);
        if (list is List) {
          final user = <InavSitlProfile>[];
          for (final e in list) {
            if (e is Map<String, dynamic>) {
              user.add(InavSitlProfile.fromJson(e));
            } else if (e is Map) {
              user.add(InavSitlProfile.fromJson(Map<String, dynamic>.from(e)));
            }
          }
          _profiles = [...inavSitlStdProfiles, ...user];
        }
      }
      final last = prefs.getString(_kLast);
      if (last != null) {
        final idx = _profiles.indexWhere((p) => p.name == last);
        if (idx >= 0) _selectedIndex = idx;
      }
    } catch (_) {
      // 测试/受限环境：保留内置档案。
    }
    _loaded = true;
    _appendLog('已载入 ${_profiles.length} 个 SITL 档案');
    notifyListeners();
  }

  void selectProfile(int index) {
    if (index < 0 || index >= _profiles.length) return;
    _selectedIndex = index;
    _appendLog('切换到档案 ${_profiles[index].name}');
    _persistLast();
    notifyListeners();
  }

  /// 官方 `sitlProfileNew`：**固定模板**新建（不是复制当前档案），
  /// 见 `inavSitlNewProfileTemplate` 与 `tabs/sitl.js:271-288`。
  ///
  /// 官方重名会弹 `sitlProfileExists` 并中止（`sitl.js:266`），此处同样拒绝重名。
  bool newProfile(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    if (_profiles.any((p) => p.name == trimmed)) {
      _error = '档案名已存在';
      notifyListeners();
      return false;
    }
    final p = inavSitlNewProfileTemplate(
      name: trimmed,
      serialPort: current.serialPort,
    );
    _profiles = [..._profiles, p];
    _selectedIndex = _profiles.length - 1;
    _error = null;
    _appendLog('新建档案 $trimmed');
    _persistProfiles();
    _persistLast();
    notifyListeners();
    return true;
  }

  /// 官方 `sitlProfileSave`：标准档案不可覆盖（官方也只对用户档案写 store）。
  bool saveCurrent() {
    if (current.isStdProfile) {
      _error = '内置档案不可覆盖，请先「新建」';
      notifyListeners();
      return false;
    }
    _appendLog('已保存档案 ${current.name}');
    _error = null;
    _persistProfiles();
    notifyListeners();
    return true;
  }

  bool deleteCurrent() {
    if (current.isStdProfile) {
      _error = '内置档案不可删除';
      notifyListeners();
      return false;
    }
    final name = current.name;
    _profiles = [..._profiles]..removeAt(_selectedIndex);
    _selectedIndex = 0;
    _appendLog('已删除档案 $name');
    _error = null;
    _persistProfiles();
    _persistLast();
    notifyListeners();
    return true;
  }

  /// 统一更新入口：所有控件都走这里，保证"改了就存盘"。
  void update(InavSitlProfile p) {
    _profiles = [..._profiles];
    _profiles[_selectedIndex] = p;
    notifyListeners();
  }

  void setSimulator(String name) {
    final sim = inavSitlSimulators.firstWhere((s) => s.name == name,
        orElse: () => inavSitlSimulators.first);
    // 官方切模拟器只重建表格行数，`mapping` 数组原样保留（`sitl.js:424-443`
    // 调 `renderChanMapTable()`，不从档案重读）。所以这里也**不截断**，
    // 只在不够长时补 0 —— 换回宽模拟器不会丢已配好的通道。
    final map = List<int>.of(current.channelMap);
    while (map.length < sim.inputChannels) {
      map.add(0);
    }
    update(current.copyWith(
      sim: sim.name,
      port: sim.isPortFixed ? sim.port : current.port,
      channelMap: map,
    ));
  }

  void setChannel(int inputIndex, int inavChannel) {
    if (inputIndex < 0) return;
    final map = List<int>.of(current.channelMap);
    while (map.length <= inputIndex) {
      map.add(0);
    }
    // 官方 `getInavChannels()` 给到 28（12 个 Motor + 16 个 Servo），
    // 原来夹在 16 会把 Servo 5..16 全部吞掉。
    map[inputIndex] = inavChannel.clamp(0, inavSitlMaxInavChannel);
    update(current.copyWith(channelMap: map));
  }

  void setSerialProtocol(String name) {
    if (name == 'manual') {
      // 官方 `manual`：三个框变成可编辑，档案里的值原样保留（`sitl.js:334-339`）。
      final eff = effectiveSerialSettings;
      update(current.copyWith(
        serialProtocol: 'manual',
        baudRate: current.baudRate ?? eff.baudRate,
        stopBits: current.stopBits ?? eff.stopBits,
        parity: current.parity ?? eff.parity,
      ));
      _appendLog('串口协议：手动（${current.baudRate} ${current.stopBits} ${current.parity}）');
      return;
    }
    final proto = inavSitlSerialProtocols.firstWhere((p) => p.name == name,
        orElse: () => inavSitlSerialProtocols.first);
    update(current.copyWith(
      serialProtocol: proto.name,
      baudRate: proto.baudRate,
      stopBits: proto.stopBits,
      parity: proto.parity,
    ));
    _appendLog('串口预设 $name：${proto.baudRate} ${proto.stopBits} ${proto.parity}');
  }

  /// 按官方 `SITLProcess.start()` 的参数顺序生成命令行
  /// （`js/sitl.js:129-181`）。
  String buildCommandLine() {
    final p = current;
    final sim = currentSimulator;
    final args = <String>['--path=${p.eepromFileName}'];
    if (p.simEnabled) {
      args.add('--sim=${p.sim}');
      if (p.useImu) args.add('--useimu');
      if (p.ip.isNotEmpty) args.add('--simip=${p.ip}');
      if (p.port > 0) args.add('--simport=${p.port}');
      // 官方只遍历 `currentSim.inputChannels`（`tabs/sitl.js:207`），
      // 多余映射不写进命令行。
      final chan = inavSitlChannelMapArg(
          p.channelMap.take(sim.inputChannels).toList(growable: false));
      if (chan.isNotEmpty) args.add('--chanmap=$chan');
    }
    // 官方只在「勾了串口接收机 **且** 真的选了串口」时才拼这一组参数
    // （`tabs/sitl.js:220`：`serialReceiverEnable_e.is(':checked') &&
    // !!serialPorts_e.val()`），否则 `serialOptions` 为 null。
    // 原来无条件拼，会生成 `--serialport=`（空值），SITL 会去开一个空路径。
    if (p.useSerialReceiver && p.serialPort.isNotEmpty) {
      final eff = effectiveSerialSettings;
      args.add('--serialport=${p.serialPort}');
      args.add('--baudrate=${eff.baudRate}');
      args.add('--stopbits=${eff.stopBits}');
      args.add('--parity=${eff.parity}');
      // 官方只有 `Flight Controller Proxy` 走 `--fcproxy` 且**不带** `--serialuart`；
      // 其余（含 manual）都带 `--serialuart`（`js/sitl.js:163-180`）。
      if (p.serialProtocol == 'Flight Controller Proxy') {
        args.add('--fcproxy');
      } else {
        args.add('--serialuart=${p.serialUart}');
      }
    }
    final exe = defaultTargetPlatform == TargetPlatform.windows
        ? 'inav_SITL.exe'
        : 'inav_SITL';
    return '$exe ${args.join(' ')}';
  }

  /// 生成启动命令并写入日志（不托管进程）。
  String start() {
    final cmd = buildCommandLine();
    _appendLog('生成启动命令：$cmd');
    notifyListeners();
    return cmd;
  }

  void stop() {
    _appendLog('本应用不托管 SITL 进程；如需停止，请回到启动它的终端按 Ctrl+C');
    notifyListeners();
  }

  void appendLog(String line) {
    _appendLog(line);
    notifyListeners();
  }

  void clearLog() {
    _log.clear();
    notifyListeners();
  }

  void _appendLog(String line) {
    final t = DateTime.now();
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    final ss = t.second.toString().padLeft(2, '0');
    _log.add('[$hh:$mm:$ss] $line');
    if (_log.length > 300) _log.removeRange(0, _log.length - 300);
  }

  Future<void> _persistProfiles() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final user = _profiles.where((p) => !p.isStdProfile).map((p) => p.toJson()).toList();
      await prefs.setString(_kProfiles, jsonEncode(user));
    } catch (_) {}
  }

  Future<void> _persistLast() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLast, current.name);
    } catch (_) {}
  }
}
