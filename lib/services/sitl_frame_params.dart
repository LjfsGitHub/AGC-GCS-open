import 'dart:io';

import '../utils/mission_sim_vehicle_model.dart';
import 'sitl_vehicle_profile.dart';

/// 从 SITL 机架名 / default_params 链解析 `FRAME_CLASS` 与 `FRAME_TYPE`。
///
/// Mission Planner 精简 SITL 常缺 `copter-hexa.parm` 等；`-M` 启动后 `FRAME_CLASS`
/// 可能为 0，需在 `agc_sitl_overrides.parm` 与 MAVLink 飞参中补写。
class SitlFrameParams {
  SitlFrameParams._();

  static const int defaultClass = 1;
  static const int defaultType = 0;

  /// ArduPilot `-M` 机架名 → (FRAME_CLASS, FRAME_TYPE)。
  static const Map<String, (int, int)> frameFallback = {
    '+': (1, 0),
    'quad': (1, 0),
    'wide': (1, 2),
    'H': (1, 3),
    'vtail': (1, 4),
    'atail': (1, 5),
    'X': (1, 1),
    'bfx': (1, 12),
    'djix': (1, 13),
    'cwx': (1, 14),
    'hexa': (2, 0),
    'hexax': (2, 1),
    'hexa-cwx': (2, 14),
    'hexa-dji': (2, 13),
    'octa': (3, 0),
    'octax': (3, 1),
    'octa-cwx': (3, 14),
    'octa-dji': (3, 13),
    'octa-quad': (4, 0),
    'octa-quad-x': (4, 1),
    'octa-quad-cwx': (4, 14),
    'octa-quad-cor': (4, 20),
    'octa-quad-cw-cor': (4, 21),
    'deca': (14, 0),
    'deca-cwx': (14, 14),
    'tri': (7, 0),
    'y6': (5, 0),
    'y6b': (5, 10),
    'y6f': (5, 11),
    'dodeca-hexa': (12, 0),
    'dotriaconta_octaquad_x': (15, 0),
    'hexadeca-octa': (15, 0),
    'hexadeca-octa-cwx': (15, 14),
    'singlecopter': (8, 0),
    'coaxcopter': (9, 0),
    'IrisRos': (1, 1),
    'gazebo-iris': (1, 1),
    'airsim-copter': (1, 1),
    'scrimmage-copter': (1, 1),
    'Callisto': (4, 0),
    'quad-can': (1, 0),
    'copter-PPP': (1, 0),
    'freestyle': (1, 1),
  };

  static (int, int)? fallbackForFrame(String frame) {
    final direct = frameFallback[frame];
    if (direct != null) return direct;
    final lower = frame.toLowerCase();
    for (final entry in frameFallback.entries) {
      if (entry.key.toLowerCase() == lower) return entry.value;
    }
    return null;
  }

  static Map<String, double>? frameParamMapForProfile(
    SitlVehicleProfile profile, {
    String? sitlRoot,
  }) {
    final resolved = resolveForVehicle(profile, sitlRoot: sitlRoot);
    if (resolved == null) return null;
    return {
      'FRAME_CLASS': resolved.$1.toDouble(),
      'FRAME_TYPE': resolved.$2.toDouble(),
    };
  }

  static (int, int)? resolveForVehicle(
    SitlVehicleProfile profile, {
    String? sitlRoot,
  }) {
    if (profile.simVehicleKind != MissionSimVehicleKind.multirotor) {
      return null;
    }

    (int, int)? merged;
    if (sitlRoot != null && sitlRoot.isNotEmpty) {
      merged = mergeFromParmFiles(sitlRoot, profile.defaultParams);
      if (merged != null &&
          merged.$1 > 0 &&
          _allDefaultParamsExist(sitlRoot, profile.defaultParams)) {
        return merged;
      }
    }

    return fallbackForFrame(profile.frame) ?? merged;
  }

  static bool _allDefaultParamsExist(String root, List<String> relPaths) {
    if (relPaths.isEmpty) return false;
    final sep = Platform.pathSeparator;
    for (final rel in relPaths) {
      final path = '$root$sep${rel.replaceAll('/', sep)}';
      if (!File(path).existsSync()) return false;
    }
    return true;
  }

  /// 按 ArduPilot `--defaults` 顺序合并 `FRAME_CLASS` / `FRAME_TYPE`。
  static (int, int)? mergeFromParmFiles(String root, List<String> relPaths) {
    if (relPaths.isEmpty) return null;

    var frameClass = defaultClass;
    var frameType = defaultType;
    var anyRead = false;
    final sep = Platform.pathSeparator;

    for (final rel in relPaths) {
      final file = File('$root$sep${rel.replaceAll('/', sep)}');
      if (!file.existsSync()) continue;
      anyRead = true;
      for (final line in file.readAsLinesSync()) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length < 2) continue;
        final key = parts[0];
        final value = double.tryParse(parts[1]);
        if (value == null) continue;
        switch (key) {
          case 'FRAME_CLASS':
            frameClass = value.round();
          case 'FRAME_TYPE':
            frameType = value.round();
        }
      }
    }

    if (!anyRead) return null;
    return (frameClass, frameType);
  }
}
