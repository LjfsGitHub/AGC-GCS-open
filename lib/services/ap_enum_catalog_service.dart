import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 单个枚举项：英文来自 ArduPilot 源码，中文由构建期词典生成。
@immutable
class ApEnumOption {
  final int code;
  final String en;
  final String? zh;

  const ApEnumOption({required this.code, required this.en, this.zh});

  /// 中文优先，缺失时回退英文（不显示空）。
  String label({bool preferZh = true}) =>
      preferZh && zh != null && zh!.isNotEmpty ? zh! : en;

  @override
  String toString() => '$code:$en${zh == null ? '' : '/$zh'}';
}

/// ArduPilot 参数枚举目录：按机型区分，构建期已把中文算好。
///
/// 数据来源 `assets/ap_enum_catalog.json`（由 scripts/build_ap_enum_assets.py 生成）：
/// - 键 `_default` 表示 Plane/Copter/Rover 枚举一致
/// - 键为 `Plane`/`Copter`/`Rover` 表示该机型有独立枚举
/// - 值形如 `["RTL", "返航"]` 或 `["XXX"]`（无中文时）
class ApEnumCatalogService {
  ApEnumCatalogService._();

  static final ApEnumCatalogService instance = ApEnumCatalogService._();

  static const String _assetPath = 'assets/ap_enum_catalog.json';

  Map<String, Map<String, dynamic>> _params = const {};
  final Map<String, String> _enToZh = {};
  bool _loaded = false;
  Future<void>? _loading;

  bool get isLoaded => _loaded;

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      // 首帧前会 await 这个方法：资源读取卡住就会白屏。给个硬上限，
      // 超时按「未加载」降级（枚举回落到 parameter_metadata），不阻塞启动。
      final raw = await rootBundle
          .loadString(_assetPath)
          .timeout(const Duration(seconds: 5));
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final params = (decoded['params'] as Map<String, dynamic>? ?? const {});
      _params = params.map((k, v) => MapEntry(k, v as Map<String, dynamic>));
      _enToZh.clear();
      for (final entry in _params.values) {
        for (final veh in const ['_default', 'Plane', 'Copter', 'Rover']) {
          final values = entry[veh];
          if (values is! Map) continue;
          values.forEach((_, v) {
            if (v is List && v.length > 1 && v[1] is String) {
              _enToZh.putIfAbsent(v[0] as String, () => v[1] as String);
            }
          });
        }
      }
      _loaded = true;
      debugPrint('✅ [AP枚举] 已加载 ${_params.length} 个参数，中文标签 ${_enToZh.length} 条');
    } catch (e) {
      debugPrint('⚠️ [AP枚举] 加载失败: $e');
      _loaded = false;
    }
  }

  /// MAV_TYPE → catalog 机型键。与 parameter_metadata_service 的映射保持一致。
  static String? vehicleOf(int? mavType) {
    switch (mavType) {
      case 1:
        return 'Plane';
      case 2:
      case 3:
      case 4:
      case 13:
      case 14:
      case 15:
      case 29:
      case 30:
        return 'Copter';
      case 5:
      case 10:
      case 11:
        return 'Rover';
      default:
        return null;
    }
  }

  /// 该参数是否在固件 4.7+ 上改成了自由输入。
  bool isFreeInput(String param, {String? firmwareVersion}) {
    final entry = _params[param];
    if (entry == null) return false;
    if (entry['_code_type_4_7'] != 'range') return false;
    final ver = parseFirmwareVersion(firmwareVersion);
    if (ver == null) return false;
    return ver.$1 > 4 || (ver.$1 == 4 && ver.$2 >= 7);
  }

  /// 解析 "4.7.2" / "4.7.2 (abc)" / "ArduPlane V4.5.7" → (major, minor, patch)
  static (int, int, int)? parseFirmwareVersion(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final m = RegExp(r'(\d+)\.(\d+)(?:\.(\d+))?').firstMatch(raw);
    if (m == null) return null;
    return (
      int.tryParse(m.group(1)!) ?? 0,
      int.tryParse(m.group(2)!) ?? 0,
      int.tryParse(m.group(3) ?? '0') ?? 0,
    );
  }

  /// 取某机型下的枚举项。无该参数或无枚举时返回 null。
  ///
  /// [mavType] 为 null 时优先 `_default`，避免把某一机型的枚举当成通用值。
  List<ApEnumOption>? options(String param, {int? mavType}) {
    final entry = _params[param];
    if (entry == null) return null;
    final vehicle = vehicleOf(mavType);

    Map? values;
    if (vehicle != null && entry[vehicle] is Map) {
      values = entry[vehicle] as Map;
    } else if (entry['_default'] is Map) {
      values = entry['_default'] as Map;
    } else if (vehicle == null) {
      // 无机型信息且各机型不一致时，不猜
      return null;
    } else {
      return null;
    }

    final list = <ApEnumOption>[];
    values.forEach((k, v) {
      final code = int.tryParse('$k');
      if (code == null) return;
      if (v is List && v.isNotEmpty) {
        list.add(ApEnumOption(
          code: code,
          en: '${v[0]}',
          zh: v.length > 1 && v[1] is String ? v[1] as String : null,
        ));
      }
    });
    if (list.isEmpty) return null;
    list.sort((a, b) => a.code.compareTo(b.code));
    return list;
  }

  /// 由英文标签反查中文。用于「全部参数」页：metadata 已按机型给出正确英文，
  /// 这里只做语言转换，不参与枚举决策。
  String? zhOf(String en) {
    final direct = _enToZh[en];
    if (direct != null) return direct;
    return _enToZh[en.trim()];
  }

  /// 中文优先的标签；无中文时返回英文。
  String labelOf(String en, {bool preferZh = true}) {
    if (!preferZh) return en;
    return zhOf(en) ?? en;
  }

  /// 该参数在 catalog 里是否存在。
  bool hasParam(String param) => _params.containsKey(param);
}
