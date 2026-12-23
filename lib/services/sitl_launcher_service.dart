import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'connection_service.dart';
import '../protocol/mavlink_command_builder.dart';
import '../utils/mission_sim_vehicle_model.dart';
import 'sitl_fly_ready_params.dart';
import 'sitl_frame_params.dart';
import 'sitl_vehicle_profile.dart';
import 'storage_service.dart';
import '../utils/app_text.dart';

/// SITL 启动位置（`--home lat,lng,alt,yaw`）。
class SitlHomeLocation {
  const SitlHomeLocation({
    required this.latitude,
    required this.longitude,
    this.altitudeM = 0,
    this.yawDeg = 0,
  });

  final double latitude;
  final double longitude;
  final double altitudeM;
  final double yawDeg;

  bool get isValid =>
      latitude.abs() <= 90 &&
      longitude.abs() <= 180 &&
      !(latitude.abs() < 1e-9 && longitude.abs() < 1e-9);

  String toSitlArg() =>
      '${latitude.toStringAsFixed(7)},${longitude.toStringAsFixed(7)},'
      '${altitudeM.toStringAsFixed(1)},${yawDeg.toStringAsFixed(1)}';

  /// 优先使用调用方传入；否则读取任务规划保存的 HOME（用户家/上次规划点）。
  static Future<SitlHomeLocation?> resolve({
    double? latitude,
    double? longitude,
    double? altitudeM,
  }) async {
    if (latitude != null &&
        longitude != null &&
        latitude.abs() <= 90 &&
        longitude.abs() <= 180 &&
        !(latitude.abs() < 1e-9 && longitude.abs() < 1e-9)) {
      return SitlHomeLocation(
        latitude: latitude,
        longitude: longitude,
        altitudeM: altitudeM ?? 0,
      );
    }
    final storage = StorageService();
    await storage.init();
    final saved = storage.loadMissionPlanningHome();
    if (saved.$1 != null && saved.$2 != null) {
      return SitlHomeLocation(
        latitude: saved.$1!,
        longitude: saved.$2!,
        altitudeM: saved.$3 ?? 0,
      );
    }
    return null;
  }
}

enum _SitlLaunchKind {
  devTreeSimVehicle,
  missionPlannerBinary,
}

class _SitlLaunchPlan {
  const _SitlLaunchPlan({
    required this.kind,
    required this.workingDirectory,
    required this.executable,
    required this.args,
    this.pythonArgsPrefix = const [],
  });

  final _SitlLaunchKind kind;
  final String workingDirectory;
  final String executable;
  final List<String> args;
  final List<String> pythonArgsPrefix;
}

/// 通过 [sim_vehicle.py] 或 Mission Planner 预编译 SITL 二进制启动仿真，UDP 输出 MAVLink。
class SitlLauncherService extends ChangeNotifier {
  SitlLauncherService._();
  static final SitlLauncherService instance = SitlLauncherService._();

  static const int defaultUdpPort = 14550;
  static const int defaultSitlTcpPort = 5760;

  Process? _process;
  bool _starting = false;
  String? _lastError;
  String? _lastLaunchLine;
  _SitlLaunchKind? _lastLaunchKind;
  SitlVehicleProfile? _lastLaunchedVehicle;
  String? _lastSitlRoot;

  bool get isRunning => _process != null;
  bool get isStarting => _starting;
  String? get lastError => _lastError;
  String? get lastLaunchLine => _lastLaunchLine;

  static bool get supportsLocalLaunch =>
      !kIsWeb &&
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// Mission Planner 首次仿真后下载的 SITL 目录（含 ArduCopter.exe 等）。
  static String? missionPlannerSitlDirectory() {
    if (!Platform.isWindows) return null;
    final home = Platform.environment['USERPROFILE']?.trim();
    if (home == null || home.isEmpty) return null;
    return '$home${Platform.pathSeparator}Documents'
        '${Platform.pathSeparator}Mission Planner'
        '${Platform.pathSeparator}sitl';
  }

  /// 开发/安装包内置 SITL（优先选用 default_params 最完整的目录）。
  static String? bundledSitlDirectory() {
    final candidates = <String>[
      ..._devToolsSitlCandidates(),
      if (Platform.isWindows)
        for (final envKey in ['ProgramFiles', 'ProgramFiles(x86)'])
          if (Platform.environment[envKey]?.trim().isNotEmpty ?? false)
            '${Platform.environment[envKey]!.trim()}'
            '${Platform.pathSeparator}AGC${Platform.pathSeparator}sitl',
    ];

    String? best;
    var bestScore = -1;
    for (final path in candidates) {
      if (!_directoryHasSitlBinary(path)) continue;
      final score = _sitlDirectoryScore(path);
      if (score > bestScore) {
        bestScore = score;
        best = path;
      }
    }
    return best;
  }

  static List<String> _devToolsSitlCandidates() {
    final sep = Platform.pathSeparator;
    final out = <String>[];
    final envRoot = Platform.environment['AGC_SITL_ROOT']?.trim();
    if (envRoot != null && envRoot.isNotEmpty) {
      out.add(envRoot);
    }
    out.add('${Directory.current.path}${sep}tools${sep}sitl');
    try {
      var dir = File(Platform.resolvedExecutable).parent;
      for (var depth = 0; depth < 10; depth++) {
        out.add('${dir.path}${sep}tools${sep}sitl');
        final parent = dir.parent;
        if (parent.path == dir.path) break;
        dir = parent;
      }
    } catch (_) {}
    return out;
  }

  static int _sitlDirectoryScore(String root) {
    final parms = Directory(
      '$root${Platform.pathSeparator}default_params',
    );
    if (!parms.existsSync()) return 0;
    return parms
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.parm'))
        .length;
  }

  static bool _directoryHasSitlBinary(String root) {
    for (final name in [
      'ArduCopter.exe',
      'ArduCopter.elf',
      'ArduPlane.exe',
      'ArduPlane.elf',
    ]) {
      if (File('$root${Platform.pathSeparator}$name').existsSync()) {
        return true;
      }
    }
    return false;
  }

  Future<Map<String, dynamic>> loadSettings() async {
    final storage = StorageService();
    await storage.init();
    return storage.loadSitlLauncherSettings();
  }

  Future<void> saveSettings({
    String? ardupilotRoot,
    SitlVehicleProfile? profile,
    int? udpPort,
  }) async {
    final storage = StorageService();
    await storage.saveSitlLauncherSettings(
      ardupilotRoot: ardupilotRoot,
      profile: profile?.id,
      udpPort: udpPort,
    );
  }

  /// 启动 SITL；成功返回 true（进程已 spawn，尚未保证已收到 HEARTBEAT）。
  Future<bool> start({
    String? ardupilotRootOverride,
    SitlVehicleProfile? profile,
    int? udpPort,
    SitlHomeLocation? home,
  }) async {
    if (!supportsLocalLaunch) {
      _lastError = 'Local SITL launch is only supported on desktop.';
      notifyListeners();
      return false;
    }
    if (_starting || isRunning) {
      if (profile != null) {
        _lastLaunchedVehicle = SitlVehicleProfile.resolve(profile.id);
      }
      return isRunning;
    }

    _starting = true;
    _lastError = null;
    notifyListeners();

    try {
      final settings = await loadSettings();
      final profileName = profile?.id ??
          (settings['profile'] as String? ??
              SitlVehicleProfile.defaultProfile.id);
      final vehicle = SitlVehicleProfile.resolveForUi(profileName);
      if (vehicle.external) {
        _lastError = AppText.ui('该机型需要 Gazebo/AirSim 等外部仿真，本机无法直接启动。');
        return false;
      }
      _lastLaunchedVehicle = vehicle;
      final port = udpPort ?? (settings['udpPort'] as int? ?? defaultUdpPort);

      if (Platform.isWindows) {
        await _killWindowsSitlBinaries();
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }

      final resolvedHome = home ?? await SitlHomeLocation.resolve();

      final plan = await _resolveLaunchPlan(
        userPath: ardupilotRootOverride ?? (settings['ardupilotRoot'] as String? ?? ''),
        vehicle: vehicle,
        udpPort: port,
        home: resolvedHome,
      );
      if (plan == null) {
        return false;
      }

      _lastLaunchKind = plan.kind;
      _lastSitlRoot = plan.workingDirectory;
      _lastLaunchLine =
          '${plan.executable} ${[...plan.pythonArgsPrefix, ...plan.args].join(' ')}  (cwd: ${plan.workingDirectory})';

      if (plan.kind == _SitlLaunchKind.devTreeSimVehicle) {
        _process = await Process.start(
          plan.executable,
          [...plan.pythonArgsPrefix, ...plan.args],
          workingDirectory: plan.workingDirectory,
          mode: ProcessStartMode.normal,
        );
      } else {
        _process = await Process.start(
          plan.executable,
          plan.args,
          workingDirectory: plan.workingDirectory,
          mode: ProcessStartMode.normal,
        );
      }

      unawaited(_process!.stdout.drain());
      unawaited(_process!.stderr.drain());

      _process!.exitCode.then((code) {
        if (_process != null) {
          _process = null;
          if (code != 0 && _lastError == null) {
            _lastError = '${AppText.ui('SITL 进程已退出 (code=')}${code}${')'}';
          }
          notifyListeners();
        }
      });

      await saveSettings(
        ardupilotRoot: plan.workingDirectory,
        profile: vehicle,
        udpPort: port,
      );

      return true;
    } catch (e) {
      _lastError = e.toString();
      _process = null;
      return false;
    } finally {
      _starting = false;
      notifyListeners();
    }
  }

  /// 启动 SITL 前断开现有 MAVLink，避免与真机/多路数据混用。
  Future<void> disconnectForSitl(ConnectionService connectionService) async {
    await connectionService.disconnectAllSecondaryTcp();
    if (connectionService.isConnected) {
      await connectionService.disconnect(silently: true);
    }
  }

  /// 启动 SITL 并连接 MAVLink（Mission Planner 二进制走 TCP 5760，源码树同样走 TCP）。
  Future<bool> startAndConnect(
    ConnectionService connectionService, {
    String? ardupilotRootOverride,
    SitlVehicleProfile? profile,
    int? udpPort,
    SitlHomeLocation? home,
  }) async {
    await disconnectForSitl(connectionService);

    if (profile != null) {
      _lastLaunchedVehicle = SitlVehicleProfile.resolve(profile.id);
    }

    if (!isRunning) {
      final started = await start(
        ardupilotRootOverride: ardupilotRootOverride,
        profile: profile,
        udpPort: udpPort,
        home: home,
      );
      if (!started) return false;

      final waitSeconds = _lastLaunchKind == _SitlLaunchKind.missionPlannerBinary
          ? 4
          : 8;
      await Future<void>.delayed(Duration(seconds: waitSeconds));
    }

    final connected = await _connectMavlink(connectionService);
    if (connected && _lastLaunchedVehicle != null) {
      await _applySitlFlyReadyParams(
        connectionService,
        _lastLaunchedVehicle!,
      );
    }
    return connected;
  }

  Future<bool> _connectMavlink(ConnectionService connectionService) async {
    if (!isRunning) {
      _lastError = AppText.ui('SITL 进程未运行');
      notifyListeners();
      return false;
    }

    final storage = StorageService();
    // MP 预编译二进制与 sim_vehicle --no-mavproxy 均在 TCP 5760 输出 MAVLink；
    // 勿与 SITL 争抢 UDP 14550（udp: 模式会占用该端口导致 GCS bind 失败）。
    await storage.saveTcpSettings('127.0.0.1', defaultSitlTcpPort);
    await storage.saveConnectionType(ConnectionType.tcp.index);

    final ok = await connectionService.connectTcp(
      '127.0.0.1',
      defaultSitlTcpPort,
    );
    if (!ok) {
      _lastError =
          '${AppText.ui('MAVLink 连接 127.0.0.1:')}${defaultSitlTcpPort}${AppText.ui(' 失败。')}' +
          AppText.ui('若 SITL 已在运行，请先点「停止 SITL」后重试。');
      notifyListeners();
    }
    return ok;
  }

  Future<void> stop() async {
    final proc = _process;
    _process = null;
    _lastLaunchKind = null;
    _lastLaunchedVehicle = null;
    _lastSitlRoot = null;
    if (proc != null) {
      try {
        proc.kill(ProcessSignal.sigterm);
      } catch (_) {}
      if (Platform.isWindows) {
        await _killWindowsSitlBinaries();
      }
    }
    _lastError = null;
    notifyListeners();
  }

  Future<void> _killWindowsSitlBinaries() async {
    for (final name in [
      'arducopter.exe',
      'arduplane.exe',
      'ardurover.exe',
      'ArduCopter.exe',
      'ArduPlane.exe',
      'ArduRover.exe',
      'ArduHeli.exe',
      'arduheli.exe',
      'ardusub.exe',
      'ArduSub.exe',
    ]) {
      try {
        await Process.run('taskkill', ['/F', '/IM', name],
            runInShell: true);
      } catch (_) {}
    }
  }

  Future<_SitlLaunchPlan?> _resolveLaunchPlan({
    required String userPath,
    required SitlVehicleProfile vehicle,
    required int udpPort,
    SitlHomeLocation? home,
  }) async {
    final normalizedPath = _normalizeUserPath(userPath.trim());
    final candidates = <String>[
      if (normalizedPath.isNotEmpty) normalizedPath,
      ...await _defaultRootCandidates(),
    ];

    for (final root in candidates) {
      final devPlan = await _tryDevTreePlan(root, vehicle, udpPort, home);
      if (devPlan != null) return devPlan;

      final mpPlan =
          await _tryMissionPlannerBinaryPlan(root, vehicle, udpPort, home);
      if (mpPlan != null) return mpPlan;
    }

    final mpAuto = missionPlannerSitlDirectory();
    if (mpAuto != null && !candidates.contains(mpAuto)) {
      final mpPlan =
          await _tryMissionPlannerBinaryPlan(mpAuto, vehicle, udpPort, home);
      if (mpPlan != null) return mpPlan;
    }

    _lastError = _buildNotFoundMessage(userPath.trim());
    return null;
  }

  String _buildNotFoundMessage(String userPath) {
    final mpSitl = missionPlannerSitlDirectory();
    final mpHint = mpSitl != null
        ? AppText.ui('\n若已安装 Mission Planner：先在 MP 中运行一次「仿真」以下载 SITL，') +
            '${AppText.ui('或留空路径由本程序自动使用\n')}${mpSitl}'
        : '';
    if (userPath.isNotEmpty &&
        userPath.toLowerCase().contains('mission planner') &&
        !userPath.toLowerCase().contains(r'documents\mission planner')) {
      return AppText.ui('Mission Planner 安装目录不含 SITL 文件。') +
          AppText.ui('请留空路径（自动检测）或填写：') +
          '${mpSitl ?? r'%USERPROFILE%\Documents\Mission Planner\sitl'}' +
          '${AppText.ui('\n也可 clone ArduPilot 到 D:\\ardupilot。')}${mpHint}';
    }
    return AppText.ui('未找到可用的 SITL 环境（ArduPilot 源码目录、AGC 驱动包 SITL 组件或 Mission Planner SITL）。') +
        AppText.ui('请安装 AGC 驱动包并勾选 SITL 组件、留空自动检测、填写 D:\\ardupilot，') +
        '${AppText.ui('或先在 Mission Planner 中运行一次仿真。')}${mpHint}';
  }

  String _normalizeUserPath(String path) {
    if (path.isEmpty) return path;
    final lower = path.replaceAll('/', '\\').toLowerCase();
    if (lower.contains('mission planner') &&
        !lower.endsWith(r'\sitl') &&
        !lower.contains(r'\documents\mission planner\sitl')) {
      return missionPlannerSitlDirectory() ?? path;
    }
    return path;
  }

  Future<List<String>> _defaultRootCandidates() async {
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        '';
    final bundled = bundledSitlDirectory();
    final mpSitl = missionPlannerSitlDirectory();
    return <String>[
      if (bundled != null) bundled,
      if (mpSitl != null) mpSitl,
      if (Platform.isWindows) ...[
        r'D:\ardupilot',
        r'C:\ardupilot',
        if (home.isNotEmpty) '$home\\ardupilot',
      ] else ...[
        if (home.isNotEmpty) '$home/ardupilot',
        '/opt/ardupilot',
      ],
    ];
  }

  List<String> _sitlHomeAndTerrainArgs(
    String root,
    SitlVehicleProfile vehicle,
    SitlHomeLocation? home,
  ) {
    final args = <String>[];
    if (home != null && home.isValid) {
      args.addAll(['--home', home.toSitlArg()]);
    }
    for (final rel in vehicle.defaultParams) {
      final localPath = _sitlParmLocalPath(rel);
      if (_ensureSitlParmAtRoot(root, localPath)) {
        args.addAll(['--defaults', _sitlParmArgPath(rel)]);
      } else if (kDebugMode) {
        debugPrint('⚠️ [SITL] 缺少默认参数文件: $localPath (${vehicle.id})');
      }
    }
    final overrideParm = _writeSitlOverrideParm(root, vehicle);
    if (overrideParm != null) {
      args.addAll(['--defaults', overrideParm]);
    }
    return args;
  }

  /// 本地文件系统路径（Windows 反斜杠）。
  String _sitlParmLocalPath(String rel) =>
      rel.replaceAll('/', Platform.pathSeparator);

  /// SITL 命令行 `--defaults` 使用正斜杠（Cygwin/MP 约定）。
  String _sitlParmArgPath(String rel) => rel.replaceAll('\\', '/');

  /// 优先使用 bundled `tools/sitl`，并预置该机架全部 .parm。
  String _prepareLaunchRoot(String preferredRoot, SitlVehicleProfile vehicle) {
    final bundled = bundledSitlDirectory();
    var root = preferredRoot;
    if (bundled != null && _directoryHasSitlBinary(bundled)) {
      root = bundled;
    }
    for (final rel in vehicle.defaultParams) {
      _ensureSitlParmAtRoot(root, _sitlParmLocalPath(rel));
    }
    _wipeSitlEeprom(root);
    _writeSitlOverrideParm(root, vehicle);
    return root;
  }

  /// 清除 SITL 持久化参数，避免错误 Q_FRAME 等写入 eeprom 后反复导致翻滚。
  void _wipeSitlEeprom(String root) {
    final eeprom = File('$root${Platform.pathSeparator}eeprom.bin');
    try {
      if (eeprom.existsSync()) {
        eeprom.deleteSync();
        if (kDebugMode) {
          debugPrint('🧹 [SITL] 已删除 eeprom.bin（重置为 --defaults）');
        }
      }
    } catch (e) {
      debugPrint('⚠️ [SITL] 无法删除 eeprom.bin: $e');
    }
  }

  Future<void> _applySitlFlyReadyParams(
    ConnectionService connectionService,
    SitlVehicleProfile vehicle, {
    String? sitlRoot,
  }) async {
    if (!connectionService.isConnected) return;

    // 等待 PARAM 列表/心跳就绪
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!connectionService.isConnected) return;

    const targetSystem = 1;
    const targetComponent = 1;
    final params = SitlFlyReadyParams.forVehicleProfile(
      vehicle,
      sitlRoot: sitlRoot ?? _lastSitlRoot,
    );
    final entries = SitlFlyReadyParams.orderedEntries(params);

    if (kDebugMode) {
      debugPrint('🔧 [SITL] 写入 ${entries.length} 个仿真飞参...');
    }

    for (final entry in entries) {
      try {
        await MavlinkCommandBuilder.setParam(
          connectionService,
          targetSystem,
          targetComponent,
          entry.key,
          entry.value,
          9,
        );
      } catch (e) {
        debugPrint('⚠️ [SITL] 参数 ${entry.key} 写入失败: $e');
      }
      await Future<void>.delayed(const Duration(milliseconds: 35));
    }

    // SITL 传感器已理想化：不做加速度计校准、不写 eeprom（避免污染持久化参数）。

    final defaultMode =
        SitlFlyReadyParams.defaultFlightMode(vehicle.simVehicleKind);
    if (defaultMode != null) {
      try {
        await MavlinkCommandBuilder.sendSetModeCommand(
          connectionService,
          targetSystem,
          targetComponent,
          defaultMode,
        );
        if (kDebugMode) {
          debugPrint('🛫 [SITL] 已切换默认模式 customMode=$defaultMode');
        }
      } catch (e) {
        debugPrint('⚠️ [SITL] 切换默认飞行模式失败: $e');
      }
    }

    await _releaseSitlRcOverrideOnConnect(connectionService);
  }

  /// SITL 连接后释放可能残留的 GCS RC 覆盖，避免 AUTO 垂起任务被锁死油门。
  Future<void> _releaseSitlRcOverrideOnConnect(
    ConnectionService connectionService,
  ) async {
    if (!connectionService.isConnected) return;
    try {
      final storage = StorageService();
      await storage.init();
      if (storage.getBool('virtual_joystick_direct_control', false)) {
        await storage.setBool('virtual_joystick_direct_control', false);
        if (kDebugMode) {
          debugPrint('🕹️ [SITL] 已关闭残留的虚拟摇杆直连设置');
        }
      }
    } catch (e) {
      debugPrint('⚠️ [SITL] 重置虚拟摇杆直连设置失败: $e');
    }
    const targetSystem = 1;
    const targetComponent = 1;
    final release = List<int>.filled(18, 65535);
    try {
      for (var i = 0; i < 3; i++) {
        await MavlinkCommandBuilder.sendRcChannelsOverride(
          connectionService,
          targetSystem,
          targetComponent,
          release,
        );
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
      if (kDebugMode) {
        debugPrint('🕹️ [SITL] 已释放 RC_CHANNELS_OVERRIDE（全通道 65535）');
      }
    } catch (e) {
      debugPrint('⚠️ [SITL] 释放 RC 覆盖失败: $e');
    }
  }

  /// 确保参数文件存在于 [root]；若仅在 bundled/MP 目录则复制到 [root]。
  bool _ensureSitlParmAtRoot(String root, String localPath) {
    final sep = Platform.pathSeparator;
    final dest = File('$root$sep$localPath');
    if (dest.existsSync() && dest.lengthSync() > 0) return true;

    final source = _resolveSitlParmFile(root, localPath);
    if (source == null) return false;
    if (source.path == dest.path) return true;

    try {
      dest.parent.createSync(recursive: true);
      source.copySync(dest.path);
      return true;
    } catch (e) {
      debugPrint('⚠️ [SITL] 无法复制参数 $localPath -> $root: $e');
      return false;
    }
  }

  File? _resolveSitlParmFile(String root, String localPath) {
    final sep = Platform.pathSeparator;
    final inRoot = File('$root$sep$localPath');
    if (inRoot.existsSync()) return inRoot;

    final bundled = bundledSitlDirectory();
    if (bundled != null && bundled != root) {
      final inBundle = File('$bundled$sep$localPath');
      if (inBundle.existsSync()) return inBundle;
    }

    final mpSitl = missionPlannerSitlDirectory();
    if (mpSitl != null && mpSitl != root && mpSitl != bundled) {
      final inMp = File('$mpSitl$sep$localPath');
      if (inMp.existsSync()) return inMp;
    }
    return null;
  }

  String? _writeSitlOverrideParm(String root, SitlVehicleProfile vehicle) {
    try {
      final path = '$root${Platform.pathSeparator}agc_sitl_overrides.parm';
      final lines = <String>[
        'TERRAIN_ENABLE\t0',
        'ARMING_CHECK\t0',
        'ARMING_SKIPCHK\t-1',
        'BRD_SAFETYENABLE\t0',
        'RTL_AUTOLAND\t3',
        'INS_GYR_CAL\t0',
        'INS_ACCOFFS_X\t0.001',
        'INS_ACCOFFS_Y\t0.001',
        'INS_ACCOFFS_Z\t0.001',
        'INS_ACCSCAL_X\t1.001',
        'INS_ACCSCAL_Y\t1.001',
        'INS_ACCSCAL_Z\t1.001',
        'INS_ACC2OFFS_X\t0.001',
        'INS_ACC2OFFS_Y\t0.001',
        'INS_ACC2OFFS_Z\t0.001',
        'INS_ACC2SCAL_X\t1.001',
        'INS_ACC2SCAL_Y\t1.001',
        'INS_ACC2SCAL_Z\t1.001',
        'INS_ACC3OFFS_X\t0.001',
        'INS_ACC3OFFS_Y\t0.001',
        'INS_ACC3OFFS_Z\t0.001',
        'INS_ACC3SCAL_X\t1.001',
        'INS_ACC3SCAL_Y\t1.001',
        'INS_ACC3SCAL_Z\t1.001',
        'RC3_MIN\t1000',
        'RC3_MAX\t2000',
        'RC3_TRIM\t1500',
        'RC_OVERRIDE_TIME\t3',
        'RC_OPTIONS\t0',
        'BATT_MONITOR\t4',
        'SIM_BATT_VOLTAGE\t12.6',
        'FS_THR_ENABLE\t0',
        'THR_FAILSAFE\t0',
        'FS_GCS_ENABL\t0',
        'SIM_WIND_SPD\t0',
        'SIM_WIND_TURB\t0',
      ];

      switch (vehicle.simVehicleKind) {
        case MissionSimVehicleKind.vtolFixedWing:
          if (SitlFlyReadyParams.isStandardQuadplaneFrame(vehicle.frame)) {
            lines.addAll([
              'Q_ENABLE\t1',
              'Q_TRIM_PITCH\t0',
              'Q_TRIM_ROLL\t0',
              'ARSPD_USE\t0',
              'Q_TKOFF_ALT\t20',
              'TKOFF_ALT\t20',
              'SIM_WIND_SPD\t0',
            ]);
          } else {
            lines.addAll([
              'Q_TRIM_PITCH\t0',
              'Q_TRIM_ROLL\t0',
              'SIM_WIND_SPD\t0',
            ]);
          }
        case MissionSimVehicleKind.fixedWing:
          lines.add('AIRSPEED_MIN\t10');
        case MissionSimVehicleKind.helicopter:
          lines.addAll([
            'H_COL_MAX\t1740',
            'H_COL_MIN\t1460',
            'H_COL_ANG_MAX\t12',
            'H_COL_ANG_MIN\t-2',
            'H_RSC_MODE\t2',
            'H_RSC_SETPOINT\t66',
            'RC8_TRIM\t1000',
          ]);
        default:
          break;
      }

      final frameParams = SitlFrameParams.resolveForVehicle(
        vehicle,
        sitlRoot: root,
      );
      if (frameParams != null) {
        lines.addAll([
          'FRAME_CLASS\t${frameParams.$1}',
          'FRAME_TYPE\t${frameParams.$2}',
        ]);
      }

      File(path).writeAsStringSync('${lines.join('\n')}\n');
      return 'agc_sitl_overrides.parm';
    } catch (e) {
      debugPrint('⚠️ [SITL] 无法写入 agc_sitl_overrides.parm: $e');
      return null;
    }
  }

  Future<_SitlLaunchPlan?> _tryDevTreePlan(
    String root,
    SitlVehicleProfile vehicle,
    int udpPort,
    SitlHomeLocation? home,
  ) async {
    final dir = Directory(root);
    if (!dir.existsSync()) return null;

    final simScript = File('$root${Platform.pathSeparator}Tools'
        '${Platform.pathSeparator}autotest'
        '${Platform.pathSeparator}sim_vehicle.py');
    if (!simScript.existsSync()) return null;

    final python = await _resolvePythonExecutable();
    if (python == null) {
      _lastError = AppText.ui('未找到 Python（请安装 Python 3.8+ 并加入 PATH）。');
      return null;
    }

    return _SitlLaunchPlan(
      kind: _SitlLaunchKind.devTreeSimVehicle,
      workingDirectory: root,
      executable: python.executable,
      pythonArgsPrefix: python.argsPrefix,
      args: [
        simScript.path,
        '-v',
        vehicle.vehicle,
        '-f',
        vehicle.launchFrame,
        '-w',
        '--no-mavproxy',
        if (home != null && home.isValid) ...['-O', home.toSitlArg()],
      ],
    );
  }

  Future<_SitlLaunchPlan?> _tryMissionPlannerBinaryPlan(
    String root,
    SitlVehicleProfile vehicle,
    int udpPort,
    SitlHomeLocation? home,
  ) async {
    if (!Platform.isWindows) return null;

    final dir = Directory(root);
    if (!dir.existsSync()) return null;

    final binaryName = vehicle.windowsBinary;
    final binary = _resolveVehicleBinary(root, binaryName);
    if (binary == null) return null;

    final launchRoot = _prepareLaunchRoot(root, vehicle);

    return _SitlLaunchPlan(
      kind: _SitlLaunchKind.missionPlannerBinary,
      workingDirectory: launchRoot,
      executable: binary.path,
      args: [
        '-w',
        '-M',
        vehicle.launchFrame,
        ..._sitlHomeAndTerrainArgs(launchRoot, vehicle, home),
      ],
    );
  }

  File? _resolveVehicleBinary(String root, String windowsBinaryName) {
    final exe = File('$root${Platform.pathSeparator}$windowsBinaryName');
    if (exe.existsSync()) return exe;
    final elfName = windowsBinaryName.replaceAll('.exe', '.elf');
    final elf = File('$root${Platform.pathSeparator}$elfName');
    if (elf.existsSync()) return elf;
    return null;
  }

  Future<_PythonLaunch?> _resolvePythonExecutable() async {
    final candidates = Platform.isWindows
        ? [
            _PythonLaunch('py', ['-3']),
            _PythonLaunch('python', const []),
            _PythonLaunch('python3', const []),
          ]
        : [
            _PythonLaunch('python3', const []),
            _PythonLaunch('python', const []),
          ];

    for (final c in candidates) {
      try {
        final result = await Process.run(
          c.executable,
          [...c.argsPrefix, '--version'],
          runInShell: Platform.isWindows,
        );
        if (result.exitCode == 0) return c;
      } catch (_) {}
    }
    return null;
  }
}

class _PythonLaunch {
  const _PythonLaunch(this.executable, this.argsPrefix);
  final String executable;
  final List<String> argsPrefix;
}
