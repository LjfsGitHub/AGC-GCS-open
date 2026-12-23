import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:xml/xml.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import '../config/app_version.dart';
import '../firmware/firmware_plugin_registry.dart';
import '../protocol/mavlink_command_builder.dart';
import 'crash_log_service.dart';
import '../utils/app_text.dart';

/// 参数元数据（完全按照MP的XML格式）
class ParameterMetadata {
  // 基本描述信息（支持多语言）
  final String? displayName; // DisplayName字段
  final String? description; // Description字段（完整描述）
  final String? shortDesc; // 向后兼容，使用displayName
  final String? longDesc; // 向后兼容，使用description

  // 数值范围
  final String? unit; // Units字段
  final double? min; // Range字段的最小值
  final double? max; // Range字段的最大值
  final double? defaultValue;

  // 枚举值和位掩码
  final Map<int, String>? enumValues; // Values字段解析
  final List<BitmaskOption>? bitmaskOptions; // Bitmask字段解析

  // MP XML特有字段
  final String? group; // Group字段（参数分组）
  final String? path; // Path字段（源码路径）
  final String? user; // User字段（用户级别：Standard/Advanced）
  final bool rebootRequired; // RebootRequired字段
  final String? copyValuesFrom; // CopyValuesFrom字段（如果存在，需要从源参数复制枚举值）

  ParameterMetadata({
    this.displayName,
    this.description,
    String? shortDesc,
    String? longDesc,
    this.unit,
    this.min,
    this.max,
    this.defaultValue,
    this.enumValues,
    this.bitmaskOptions,
    this.group,
    this.path,
    this.user,
    this.rebootRequired = false,
    this.copyValuesFrom,
  })  : shortDesc = shortDesc ?? displayName,
        longDesc = longDesc ?? description;

  /// 磁盘缓存用的紧凑序列化（短键 + 省略空值，16774 个参数约 3~4 MB）。
  /// 字段名保持与构造参数一一对应，新增字段时必须同时改 [_kDiskCacheVersion]。
  Map<String, dynamic> toCacheJson() {
    final m = <String, dynamic>{};
    if (displayName != null) m['d'] = displayName;
    if (description != null) m['s'] = description;
    if (unit != null) m['u'] = unit;
    if (min != null) m['n'] = min;
    if (max != null) m['x'] = max;
    if (defaultValue != null) m['v'] = defaultValue;
    if (enumValues != null && enumValues!.isNotEmpty) {
      m['e'] = {for (final e in enumValues!.entries) '${e.key}': e.value};
    }
    if (bitmaskOptions != null && bitmaskOptions!.isNotEmpty) {
      m['b'] = [
        for (final o in bitmaskOptions!) [o.bit, o.description],
      ];
    }
    if (group != null) m['g'] = group;
    if (path != null) m['p'] = path;
    if (user != null) m['r'] = user;
    if (rebootRequired) m['q'] = 1;
    if (copyValuesFrom != null) m['c'] = copyValuesFrom;
    return m;
  }

  factory ParameterMetadata.fromCacheJson(Map<String, dynamic> m) {
    final enumRaw = m['e'];
    final bitmaskRaw = m['b'];
    return ParameterMetadata(
      displayName: m['d'] as String?,
      description: m['s'] as String?,
      unit: m['u'] as String?,
      min: (m['n'] as num?)?.toDouble(),
      max: (m['x'] as num?)?.toDouble(),
      defaultValue: (m['v'] as num?)?.toDouble(),
      enumValues: enumRaw is Map
          ? {
              for (final e in enumRaw.entries)
                if (int.tryParse('${e.key}') != null)
                  int.parse('${e.key}'): '${e.value}',
            }
          : null,
      bitmaskOptions: bitmaskRaw is List
          ? [
              for (final o in bitmaskRaw)
                if (o is List && o.length >= 2 && o[0] is int)
                  BitmaskOption(bit: o[0] as int, description: '${o[1]}'),
            ]
          : null,
      group: m['g'] as String?,
      path: m['p'] as String?,
      user: m['r'] as String?,
      rebootRequired: m['q'] == 1,
      copyValuesFrom: m['c'] as String?,
    );
  }
}

/// 位掩码选项
class BitmaskOption {
  final int bit; // 位位置（0-based）
  final String description; // 该位的说明

  BitmaskOption({
    required this.bit,
    required this.description,
  });
}

/// 参数 XML 解析器
/// 支持两种XML格式：
/// 1. MP格式：<Params><ArduCopter2>...</ArduCopter2><ArduPlane>...</ArduPlane></Params>
/// 2. 标准格式：<parameters><parameter>...</parameter></parameters>
class ParameterXmlParser {
  static ParameterXmlParser? _instance;
  static ParameterXmlParser get instance {
    _instance ??= ParameterXmlParser._();
    return _instance!;
  }

  ParameterXmlParser._();

  // MP格式：按固件类型组织的参数元数据
  // 外层Key：vehicleType（如"ArduCopter2"、"ArduPlane"、"ArduRover"）
  // 内层Key：参数名称（如"GPS_TYPE"）
  // Value：ParameterMetadata对象
  Map<String, Map<String, ParameterMetadata>> _mpMetadataCache = {};

  /// PX4 ParameterFactMetaData.xml（与 MP/AP 缓存并行，不互相覆盖）
  Map<String, ParameterMetadata> _px4MetadataCache = {};

  // 标准格式：向后兼容的扁平结构
  Map<String, ParameterMetadata> _metadataCache = {};

  bool _isLoaded = false;
  bool _isMpFormat = false; // 标记是否使用MP格式

  // 调试模式开关（控制详细日志输出）
  static bool _debugMode = false; // 默认关闭，避免过多日志
  static void setDebugMode(bool enabled) => _debugMode = enabled;
  static bool get debugMode => _debugMode;

  /// 仅用于测试/诊断：强制按手机端（单机型）路径解析。
  /// `Platform.isAndroid` 是编译期常量，单元测试无法伪造，留这个注入口
  /// 才能在桌面复现「手机端只加载一份 pdef」的行为做回归。
  static bool? debugForceMobileProfile;

  static bool get _isMobileProfile =>
      debugForceMobileProfile ?? (Platform.isAndroid || Platform.isIOS);

  /// 首次因「机型未确认」而推迟加载的时间点。
  ///
  /// 自定义固件可能上报 MAV_TYPE/AUTOPILOT 组合不在白名单里（例如机型
  /// 上报 0 或厂商私有值），此时 `_mobileMetadataTarget()` 永远是 null。
  /// 早期实现只是无限 defer，结果手机端所有带枚举/位掩码的参数一直显示
  /// 成普通数字输入框。这里改成「等一小段时间仍判不出机型就按 AET 主力
  /// 机型 ArduCopter 兜底」，避免整页没有选项。
  DateTime? _firstDeferAt;

  /// 机型无法确认时等待多久改用 ArduCopter 兜底。测试里可置 0 立即触发。
  static Duration deferFallbackAfter = const Duration(seconds: 5);

  // 内部调试打印方法（仅在调试模式开启时输出）
  void _debugLog(String message) {
    if (_debugMode) {
      debugPrint(message);
    }
  }

  /// 从 assets 加载并解析 XML 文件
  /// 优先级：1. apm.pdef.xml（官方最新） 2. MP格式XML 3. 标准格式XML
  /// 扩展：支持从下载的缓存文件加载
  // ---- 元数据磁盘缓存 ----
  //
  // 背景：首次进入飞控设置时，`XmlDocument.parse` 已经放进 isolate，但紧随其后的
  // 16774 个参数遍历（建 ParameterMetadata 对象）仍在主线程，实测 3.3~4.7 秒
  // （crash.log 的 fc_metadata_load_start/done 对，params=16774）。
  // 这里把遍历结果落盘，下次启动直接还原：JSON 解码在 isolate，主线程只做
  // 对象重建（约几十毫秒）。
  static const int _kDiskCacheVersion = 1;
  static const String _kDiskCacheName = 'param_metadata_cache.json';

  Future<File?> _diskCacheFile() async {
    try {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return File('${dir.path}/$_kDiskCacheName');
    } catch (_) {
      return null;
    }
  }

  Future<bool> _restoreFromDiskCache() async {
    final sw = Stopwatch()..start();
    try {
      final f = await _diskCacheFile();
      if (f == null || !await f.exists()) return false;
      final raw = await f.readAsString();
      if (raw.length < 64) return false;
      final decoded = await compute(jsonDecode, raw);
      if (decoded is! Map) return false;
      final head = Map<String, dynamic>.from(decoded);
      if (head['v'] != _kDiskCacheVersion) {
        debugPrint('🗑️ [参数XML解析] 磁盘缓存版本不匹配，重新解析');
        return false;
      }
      // 缓存文件在 AppData 里，跨版本安装不会被清掉；pdef 资源是随版本更新的，
      // 所以必须用应用版本做键，否则升级后仍会读到旧参数定义。
      if ('${head['app']}' != AppVersion.version) {
        debugPrint('🗑️ [参数XML解析] 应用版本已变化，重新解析元数据');
        return false;
      }
      final mpRaw = head['mp'];
      if (mpRaw is! Map || mpRaw.isEmpty) return false;

      final mp = <String, Map<String, ParameterMetadata>>{};
      for (final vehicleEntry in mpRaw.entries) {
        final params = vehicleEntry.value;
        if (params is! Map) continue;
        final inner = <String, ParameterMetadata>{};
        for (final p in params.entries) {
          final meta = p.value;
          if (meta is Map) {
            inner['${p.key}'] =
                ParameterMetadata.fromCacheJson(Map<String, dynamic>.from(meta));
          }
        }
        if (inner.isNotEmpty) mp['${vehicleEntry.key}'] = inner;
      }
      if (mp.isEmpty) return false;

      final px4 = <String, ParameterMetadata>{};
      final px4Raw = head['px4'];
      if (px4Raw is Map) {
        for (final p in px4Raw.entries) {
          final meta = p.value;
          if (meta is Map) {
            px4['${p.key}'] =
                ParameterMetadata.fromCacheJson(Map<String, dynamic>.from(meta));
          }
        }
      }

      _mpMetadataCache = mp;
      _px4MetadataCache = px4;
      _isMpFormat = true;
      _isLoaded = true;
      _processCopyValuesFrom();
      final total = mp.values.fold<int>(0, (a, m) => a + m.length);
      CrashLogService.instance.recordEvent(
        'fc_metadata_cache_hit',
        'ms=${sw.elapsedMilliseconds} mp=$total px4=${px4.length} '
            'bytes=${raw.length}',
      );
      return true;
    } catch (e) {
      debugPrint('⚠️ [参数XML解析] 磁盘缓存读取失败，回退 XML 解析: $e');
      return false;
    }
  }

  Future<void> _persistToDiskCache() async {
    try {
      if (_mpMetadataCache.isEmpty) return;
      final f = await _diskCacheFile();
      if (f == null) return;
      final sw = Stopwatch()..start();
      final payload = <String, dynamic>{
        'v': _kDiskCacheVersion,
        'app': AppVersion.version,
        'ts': DateTime.now().toIso8601String(),
        'mp': {
          for (final v in _mpMetadataCache.entries)
            v.key: {
              for (final p in v.value.entries) p.key: p.value.toCacheJson(),
            },
        },
        'px4': {
          for (final p in _px4MetadataCache.entries)
            p.key: p.value.toCacheJson(),
        },
      };
      // 编码放到 isolate：3~4 MB JSON 在主线程编码会有明显掉帧。
      final encoded = await compute(jsonEncode, payload);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(encoded, flush: true);
      if (await f.exists()) await f.delete();
      await tmp.rename(f.path);
      CrashLogService.instance.recordEvent(
        'fc_metadata_cache_saved',
        'ms=${sw.elapsedMilliseconds} bytes=${encoded.length}',
      );
    } catch (e) {
      debugPrint('⚠️ [参数XML解析] 磁盘缓存写入失败: $e');
    }
  }

  Future<void> loadMetadata({List<String>? cachedFilePaths}) async {
    if (_isLoaded) {
      return;
    }

    // 磁盘缓存优先：命中时把 4 秒的 XML 遍历降成几百毫秒的 JSON 还原。
    // 手机端不走（低内存机不能常驻全部固件的元数据，见下方 LMK 注释）。
    if (!_isMobileProfile &&
        (cachedFilePaths == null || cachedFilePaths.isEmpty) &&
        await _restoreFromDiskCache()) {
      return;
    }

    // 如果提供了缓存文件路径，优先从缓存加载
    if (cachedFilePaths != null && cachedFilePaths.isNotEmpty) {
      try {
        for (final filePath in cachedFilePaths) {
          final file = File(filePath);
          if (await file.exists()) {
            final fileName = path.basename(filePath);
            debugPrint('📂 [参数XML解析] 从缓存文件加载: $fileName');

            // 判断文件类型
            if (fileName.endsWith('.xml')) {
              // XML格式（ArduPilot）
              final xmlString = await file.readAsString();
              await _parseXmlString(xmlString, fileName: fileName);
            } else if (fileName.endsWith('.json')) {
              // JSON格式（PX4）
              final jsonString = await file.readAsString();
              await _parsePX4JsonString(jsonString, fileName: fileName);
            }
          }
        }

        if (_mpMetadataCache.isNotEmpty) {
          _isMpFormat = true;

          // 如果缓存文件不完整（常见：bitmask/枚举缺项），用内置 pdef/backup 作为“补丁源”补齐缺失项
          // 只补齐已存在参数的缺失字段，避免无谓扩大参数集
          await _enhanceFromBundledPdef(addMissingParams: false);
          await _loadMpFormatBackup(onlyEnhanceExisting: true);
          _normalizeEnumsAndBitmasksAcrossVehicles();

          // 在所有参数解析完成后，处理CopyValuesFrom
          _processCopyValuesFrom();

          // 验证关键参数的解析结果
          _validateCriticalParameters();

          _isLoaded = true;
          final totalParams = _mpMetadataCache.values
              .fold<int>(0, (sum, params) => sum + params.length);

          // 输出总体统计
          int totalParamsWithEnum = 0;
          int totalEnumValues = 0;
          int totalParamsWithBitmask = 0;
          int totalParamsWithCopyValuesFrom = 0;

          for (final vehicleParams in _mpMetadataCache.values) {
            for (final meta in vehicleParams.values) {
              if (meta.enumValues != null && meta.enumValues!.isNotEmpty) {
                totalParamsWithEnum++;
                totalEnumValues += meta.enumValues!.length;
              }
              if (meta.bitmaskOptions != null &&
                  meta.bitmaskOptions!.isNotEmpty) {
                totalParamsWithBitmask++;
              }
              if (meta.copyValuesFrom != null &&
                  meta.copyValuesFrom!.isNotEmpty) {
                totalParamsWithCopyValuesFrom++;
              }
            }
          }

          debugPrint(
              '✅ [参数XML解析] 从缓存文件加载完成，共解析 $totalParams 个参数（${_mpMetadataCache.keys.length} 个固件类型）');
          debugPrint(
              '   📊 总体统计: $totalParamsWithEnum 个参数有枚举值（共 $totalEnumValues 个枚举项），$totalParamsWithBitmask 个参数有位掩码，$totalParamsWithCopyValuesFrom 个参数有CopyValuesFrom');
          return;
        }
      } catch (e) {
        debugPrint('⚠️ [参数XML解析] 从缓存文件加载失败，回退到assets: $e');
      }
    }

    // 手机端只加载当前固件/机型的元数据。完整加载会连续解析 3 份 pdef、
    // 4 MB MP backup 和 PX4 XML，并同时常驻全部对象；低内存 Android 会被
    // LMK 直接杀进程（Dart 无法捕获），表现为进入飞控设置数秒后闪退。
    final isMobile = _isMobileProfile;
    var mobileTarget = _mobileMetadataTarget();
    if (isMobile && mobileTarget == null) {
      // 机型信息迟迟确认不了（自定义 mavType / autopilot 未上报）时不能让
      // 元数据永远不加载：先记下首次推迟时间，超过阈值按 ArduCopter 兜底。
      _firstDeferAt ??= DateTime.now();
      if (DateTime.now().difference(_firstDeferAt!) >= deferFallbackAfter) {
        mobileTarget = 'ArduCopter2';
        CrashLogService.instance.recordEvent(
          'fc_metadata_fallback_copter',
          'autopilot=${FirmwarePluginRegistry.autopilotType} '
              'mavType=${FirmwarePluginRegistry.mavType}',
        );
        debugPrint(
            '⚠️ [参数XML解析] 机型未确认超时，按 ArduCopter 兜底加载元数据');
      }
    }
    CrashLogService.instance.recordEvent(
      'fc_metadata_load_start',
      'target=${mobileTarget ?? 'all'}',
    );

    if (isMobile && mobileTarget == null) {
      // 固件尚未由 HEARTBEAT 确认时不冒险全量解析。后续页面再次请求元数据时
      // 会重试；各设置控件在此期间使用自身后备范围/枚举。
      CrashLogService.instance.recordEvent(
        'fc_metadata_load_deferred',
        'autopilot=${FirmwarePluginRegistry.autopilotType} '
            'mavType=${FirmwarePluginRegistry.mavType}',
      );
      return;
    }

    if (mobileTarget == 'PX4') {
      _isMpFormat = true;
      _mpMetadataCache = {};
      await _loadPx4FactMetadata();
      _isLoaded = hasUsableCache;
      if (_isLoaded) {
        _firstDeferAt = null;
      }
      CrashLogService.instance.recordEvent(
        'fc_metadata_load_done',
        'target=PX4 params=${_px4MetadataCache.length}',
      );
      return;
    }

    // 优先尝试加载 apm.pdef.xml 文件（官方最新参数元数据）
    try {
      var pdefVehicleMap = <String, String>{
        'ArduCopter': 'ArduCopter2', // apm.pdef.xml中的名称 -> MP格式的vehicleType
        'ArduPlane': 'ArduPlane',
        'Rover': 'ArduRover',
      };
      if (mobileTarget != null) {
        pdefVehicleMap = Map<String, String>.fromEntries(
          pdefVehicleMap.entries.where((e) => e.value == mobileTarget),
        );
      }

      _isMpFormat = true;
      _mpMetadataCache = {};
      bool hasPdefFiles = false;

      // 尝试加载所有可用的 apm.pdef.xml 文件
      for (final entry in pdefVehicleMap.entries) {
        final pdefName = entry.key; // 如 "ArduCopter"
        final vehicleType = entry.value; // 如 "ArduCopter2"
        final pdefPath = 'assets/apm_pdef/apm.pdef_$pdefName.xml';

        try {
          final String pdefXmlString = await rootBundle.loadString(pdefPath);
          final pdefDocument = XmlDocument.parse(pdefXmlString);

          // 检查是否是 pdef 格式（包含<paramfile><vehicles><parameters>）
          final paramfileElement =
              pdefDocument.findElements('paramfile').firstOrNull;
          if (paramfileElement != null) {
            final vehiclesElement =
                paramfileElement.findElements('vehicles').firstOrNull;
            if (vehiclesElement != null) {
              // 合并 vehicles 下**所有** <parameters> 分组（如 ArduPlane + QWIK_ + PUP_；ArduCopter + ADSB_ + AHRS_ …）。
              // 旧逻辑只加载 name==pdefName 的主分组，导致子分组内参数（如 QWIK_ENABLE）永远进不了缓存。
              final vehicleMetadata = <String, ParameterMetadata>{};
              // 官方 pdef 把参数分成两处：<vehicles><parameters> 只有车型自身的
              // 一小撮参（ArduCopter 仅约 101 条），绝大多数参数（SERVO_*、
              // GPS_*、OSD_* 等共享库）在顶层的 <libraries><parameters> 下。
              // 只读 vehicles 会漏掉 98% 的参数：桌面端还能靠 4 MB 的
              // ParameterMetaDataBackup.xml 补齐，手机端为省内存跳过了 backup，
              // 结果带位掩码/枚举的参数（如 SERVO_BLH_MASK）在手机上一直显示
              // 成普通数字输入框。
              final parametersBlocks =
                  _pdefParameterGroups(paramfileElement);
              int totalParamElements = 0;
              int rc5OptionCount = 0;
              int rc1OptionCount = 0;

              for (final parametersElement in parametersBlocks) {
                final paramElements = parametersElement.findElements('param');
                totalParamElements += paramElements.length;

                for (final paramElement in paramElements) {
                  final paramNameAttr = paramElement.getAttribute('name');
                  if (paramNameAttr == null || paramNameAttr.isEmpty) continue;

                  // 提取参数名（可能包含前缀，如 "ArduCopter:SERVO1_FUNCTION"）
                  String paramName = paramNameAttr;
                  if (paramName.contains(':')) {
                    paramName = paramName.split(':').last; // 去掉前缀
                  }

                  if (paramName == 'RC5_OPTION') {
                    rc5OptionCount++;
                    print('✅ [参数XML解析] 找到 RC5_OPTION 参数');
                  }
                  if (paramName == 'RC1_OPTION') {
                    rc1OptionCount++;
                    print('✅ [参数XML解析] 找到 RC1_OPTION 参数');
                  }

                  final metadata = _parsePdefParameter(paramElement);
                  if (metadata != null) {
                    // vehicles 分组在前，同名参数保留车型自身的定义
                    vehicleMetadata.putIfAbsent(paramName, () => metadata);

                    if (paramName == 'RC5_OPTION' ||
                        paramName == 'RC1_OPTION') {
                      final enumCount = metadata.enumValues?.length ?? 0;
                      final hasValuesTag =
                          paramElement.findElements('values').isNotEmpty;
                      print('🔍 [参数XML解析] $vehicleType.$paramName - 解析完成');
                      print('   - 是否有<values>标签: $hasValuesTag');
                      print('   - 枚举值数量: $enumCount');
                      if (enumCount > 0) {
                        final sampleEntries = metadata.enumValues!.entries
                            .take(5)
                            .map((e) => '${e.key}:${e.value}')
                            .join(', ');
                        print('   - 示例枚举值: $sampleEntries...');
                      } else {
                        print('   ⚠️ [参数XML解析] $vehicleType.$paramName 枚举值为空！');
                        final valuesElement =
                            paramElement.findElements('values').firstOrNull;
                        if (valuesElement != null) {
                          final valueElements =
                              valuesElement.findElements('value');
                          print(
                              '   - <values>标签存在，包含 ${valueElements.length} 个<value>子元素');
                          if (valueElements.isNotEmpty) {
                            final firstValue = valueElements.first;
                            final codeAttr = firstValue.getAttribute('code');
                            final valueText = firstValue.innerText.trim();
                            print(
                                '   - 第一个<value>元素: code="$codeAttr", text="$valueText"');
                          }
                        } else {
                          print('   - <values>标签不存在');
                        }
                      }
                    }
                  } else {
                    if (paramName == 'RC5_OPTION' ||
                        paramName == 'RC1_OPTION') {
                      print('❌ [参数XML解析] $vehicleType.$paramName 解析返回 null');
                    }
                  }
                }
              }

              print(
                '🔍 [参数XML解析] $vehicleType：${parametersBlocks.length} 个 <parameters> 分组，共 $totalParamElements 个 <param> 节点，合并后 ${vehicleMetadata.length} 条元数据',
              );

              if (rc5OptionCount == 0) {
                print('⚠️ [参数XML解析] $vehicleType 中未找到 RC5_OPTION 参数');
              }
              if (rc1OptionCount == 0) {
                print('⚠️ [参数XML解析] $vehicleType 中未找到 RC1_OPTION 参数');
              }

              if (vehicleMetadata.isNotEmpty) {
                _mpMetadataCache[vehicleType] = vehicleMetadata;
                hasPdefFiles = true;

                // 统计信息
                int paramsWithEnum = 0;
                int paramsWithBitmask = 0;
                int totalEnumValues = 0;
                for (final meta in vehicleMetadata.values) {
                  if (meta.enumValues != null && meta.enumValues!.isNotEmpty) {
                    paramsWithEnum++;
                    totalEnumValues += meta.enumValues!.length;
                  }
                  if (meta.bitmaskOptions != null &&
                      meta.bitmaskOptions!.isNotEmpty) {
                    paramsWithBitmask++;
                  }
                }

                print(
                    '✅ [参数XML解析] 从 apm.pdef.xml 加载固件类型 $vehicleType，共 ${vehicleMetadata.length} 个参数');
                print(
                    '   📊 统计: ${paramsWithEnum} 个参数有枚举值（共 $totalEnumValues 个枚举项），${paramsWithBitmask} 个参数有位掩码');
              }
            }
          }
        } catch (e) {
          // 该固件类型的 pdef 文件不存在或加载失败，继续尝试下一个
          print('⚠️ [参数XML解析] 无法加载 $pdefPath: $e');
        }
      }

      if (hasPdefFiles) {
        // 调试：检查SERVO1_FUNCTION是否在所有固件类型中都正确解析
        for (final vehicleType in _mpMetadataCache.keys) {
          final vehicleParams = _mpMetadataCache[vehicleType]!;
          if (vehicleParams.containsKey('SERVO1_FUNCTION')) {
            final servoMetadata = vehicleParams['SERVO1_FUNCTION']!;
            print(
                '🔍 [XML解析] $vehicleType.SERVO1_FUNCTION - 枚举值数量: ${servoMetadata.enumValues?.length ?? 0}');
            if (servoMetadata.enumValues != null &&
                servoMetadata.enumValues!.isNotEmpty) {
              final sampleEntries = servoMetadata.enumValues!.entries
                  .take(3)
                  .map((e) => '${e.key}:${e.value}')
                  .join(', ');
              print('   📋 示例: $sampleEntries...');
            }
          }
        }

        // 检查关键参数是否缺失（特别是RCx_OPTION）
        final missingCriticalParams = _checkForMissingCriticalParameters();

        // 如果缺少关键参数，尝试从ParameterMetaDataBackup.xml加载作为后备
        if (missingCriticalParams.isNotEmpty && mobileTarget == null) {
          print(
              '⚠️ [参数XML解析] 检测到缺少关键参数，尝试从ParameterMetaDataBackup.xml加载作为后备...');
          print('   缺少的参数: ${missingCriticalParams.join(", ")}');

          try {
            await _loadMpFormatBackup();

            // 再次检查关键参数，确认后备加载是否成功
            final stillMissing = _checkForMissingCriticalParameters();
            if (stillMissing.isEmpty) {
              print('✅ [参数XML解析] 后备加载成功，所有关键参数已补充');
            } else {
              print('⚠️ [参数XML解析] 后备加载后仍缺少参数: ${stillMissing.join(", ")}');
            }

            // 调试：检查RC1_OPTION和RC5_OPTION是否现在可用
            for (final vehicleType in _mpMetadataCache.keys) {
              final vehicleParams = _mpMetadataCache[vehicleType]!;
              for (final paramName in ['RC1_OPTION', 'RC5_OPTION']) {
                if (vehicleParams.containsKey(paramName)) {
                  final metadata = vehicleParams[paramName]!;
                  print(
                      '🔍 [参数XML解析] 后备加载后 $vehicleType.$paramName - 枚举值数量: ${metadata.enumValues?.length ?? 0}, CopyValuesFrom: ${metadata.copyValuesFrom ?? "无"}');
                }
              }
            }
          } catch (e) {
            print('⚠️ [参数XML解析] 从ParameterMetaDataBackup.xml加载后备参数失败: $e');
          }
        }

        // 桌面端保留全量补齐。手机端避免再次解析 4 MB backup；官方 pdef
        // 已包含当前机型主要枚举，UI 对少数缺项另有后备定义。
        if (mobileTarget == null) {
          await _loadMpFormatBackup(onlyEnhanceExisting: true);
          _normalizeEnumsAndBitmasksAcrossVehicles();
        }

        // 在所有参数解析完成后，处理CopyValuesFrom
        _processCopyValuesFrom();

        // 验证关键参数的解析结果
        _validateCriticalParameters();

        _isLoaded = true;
        final totalParams = _mpMetadataCache.values
            .fold<int>(0, (sum, params) => sum + params.length);

        // 输出总体统计
        int totalParamsWithEnum = 0;
        int totalEnumValues = 0;
        int totalParamsWithBitmask = 0;
        int totalParamsWithCopyValuesFrom = 0;

        for (final vehicleParams in _mpMetadataCache.values) {
          for (final meta in vehicleParams.values) {
            if (meta.enumValues != null && meta.enumValues!.isNotEmpty) {
              totalParamsWithEnum++;
              totalEnumValues += meta.enumValues!.length;
            }
            if (meta.bitmaskOptions != null &&
                meta.bitmaskOptions!.isNotEmpty) {
              totalParamsWithBitmask++;
            }
            if (meta.copyValuesFrom != null &&
                meta.copyValuesFrom!.isNotEmpty) {
              totalParamsWithCopyValuesFrom++;
            }
          }
        }

        print(
            '✅ [参数XML解析] apm.pdef.xml 格式加载完成，共解析 $totalParams 个参数（${_mpMetadataCache.keys.length} 个固件类型）');
        print(
            '   📊 总体统计: $totalParamsWithEnum 个参数有枚举值（共 $totalEnumValues 个枚举项），$totalParamsWithBitmask 个参数有位掩码，$totalParamsWithCopyValuesFrom 个参数有CopyValuesFrom');
        if (mobileTarget == null) {
          await _loadPx4FactMetadata();
        }
        _firstDeferAt = null;
        CrashLogService.instance.recordEvent(
          'fc_metadata_load_done',
          'target=${mobileTarget ?? 'all'} params=$totalParams',
        );
        // 桌面端把解析结果落盘：下次启动直接还原，不再跑 4 秒遍历。
        // 延迟 3 秒再做，避免和首帧/首屏抢主线程；编码在 isolate 里进行。
        if (!_isMobileProfile) {
          unawaited(Future<void>.delayed(
            const Duration(seconds: 3),
            _persistToDiskCache,
          ));
        }
        return;
      }
    } catch (e) {
      print('⚠️ [参数XML解析] apm.pdef.xml 格式加载失败，尝试MP格式: $e');
    }

    // 次优：尝试加载MP格式的XML
    try {
      final String mpXmlString =
          await rootBundle.loadString('assets/ParameterMetaDataBackup.xml');
      final mpDocument = XmlDocument.parse(mpXmlString);

      // 检查是否是MP格式（包含<Params>根节点）
      final paramsElement = mpDocument.findElements('Params').firstOrNull;
      if (paramsElement != null) {
        _isMpFormat = true;
        _mpMetadataCache = {};

        // 遍历所有固件类型节点（ArduCopter2、ArduPlane、ArduRover等）
        final vehicleTypeElements = paramsElement.children
            .whereType<XmlElement>()
            .where((e) => e.localName.isNotEmpty);

        for (final vehicleTypeElement in vehicleTypeElements) {
          final vehicleType = vehicleTypeElement.localName;
          final vehicleMetadata = <String, ParameterMetadata>{};

          // 遍历该固件类型下的所有参数节点
          final paramElements = vehicleTypeElement.children
              .whereType<XmlElement>()
              .where((e) => e.localName.isNotEmpty);

          for (final paramElement in paramElements) {
            final paramName = paramElement.localName;
            if (paramName.isEmpty) continue;

            // 解析MP格式的参数元数据
            final metadata = _parseMpParameter(paramElement);
            if (metadata != null) {
              vehicleMetadata[paramName] = metadata;

              // 调试：检查RC5_OPTION的解析结果
              if (paramName == 'RC5_OPTION' || paramName == 'RC1_OPTION') {
                debugPrint(
                    '🔍 [MP解析] $vehicleType.$paramName - 解析完成，枚举值数量: ${metadata.enumValues?.length ?? 0}, CopyValuesFrom: ${metadata.copyValuesFrom ?? "无"}');
              }
            }
          }

          if (vehicleMetadata.isNotEmpty) {
            _mpMetadataCache[vehicleType] = vehicleMetadata;

            // 统计信息
            int paramsWithEnum = 0;
            int paramsWithBitmask = 0;
            int paramsWithCopyValuesFrom = 0;
            int totalEnumValues = 0;
            for (final meta in vehicleMetadata.values) {
              if (meta.enumValues != null && meta.enumValues!.isNotEmpty) {
                paramsWithEnum++;
                totalEnumValues += meta.enumValues!.length;
              }
              if (meta.bitmaskOptions != null &&
                  meta.bitmaskOptions!.isNotEmpty) {
                paramsWithBitmask++;
              }
              if (meta.copyValuesFrom != null &&
                  meta.copyValuesFrom!.isNotEmpty) {
                paramsWithCopyValuesFrom++;
              }
            }

            print(
                '✅ [参数XML解析] 加载固件类型 $vehicleType，共 ${vehicleMetadata.length} 个参数');
            print(
                '   📊 统计: ${paramsWithEnum} 个参数有枚举值（共 $totalEnumValues 个枚举项），${paramsWithBitmask} 个参数有位掩码，${paramsWithCopyValuesFrom} 个参数有CopyValuesFrom');
          }
        }

        // 调试：检查SERVO1_FUNCTION是否在所有固件类型中都正确解析
        for (final vehicleType in _mpMetadataCache.keys) {
          final vehicleParams = _mpMetadataCache[vehicleType]!;
          if (vehicleParams.containsKey('SERVO1_FUNCTION')) {
            final servoMetadata = vehicleParams['SERVO1_FUNCTION']!;
            print(
                '🔍 [XML解析] $vehicleType.SERVO1_FUNCTION - 枚举值数量: ${servoMetadata.enumValues?.length ?? 0}');
            if (servoMetadata.enumValues != null &&
                servoMetadata.enumValues!.isNotEmpty) {
              final sampleEntries = servoMetadata.enumValues!.entries
                  .take(3)
                  .map((e) => '${e.key}:${e.value}')
                  .join(', ');
              print('   📋 示例: $sampleEntries...');
            }
          }
        }

        // 在所有参数解析完成后，处理CopyValuesFrom
        _processCopyValuesFrom();

        // 验证关键参数的解析结果
        _validateCriticalParameters();

        _isLoaded = true;
        final totalParams = _mpMetadataCache.values
            .fold<int>(0, (sum, params) => sum + params.length);

        // 输出总体统计
        int totalParamsWithEnum = 0;
        int totalEnumValues = 0;
        int totalParamsWithBitmask = 0;
        int totalParamsWithCopyValuesFrom = 0;

        for (final vehicleParams in _mpMetadataCache.values) {
          for (final meta in vehicleParams.values) {
            if (meta.enumValues != null && meta.enumValues!.isNotEmpty) {
              totalParamsWithEnum++;
              totalEnumValues += meta.enumValues!.length;
            }
            if (meta.bitmaskOptions != null &&
                meta.bitmaskOptions!.isNotEmpty) {
              totalParamsWithBitmask++;
            }
            if (meta.copyValuesFrom != null &&
                meta.copyValuesFrom!.isNotEmpty) {
              totalParamsWithCopyValuesFrom++;
            }
          }
        }

        print(
            '✅ [参数XML解析] MP格式加载完成，共解析 $totalParams 个参数（${_mpMetadataCache.keys.length} 个固件类型）');
        print(
            '   📊 总体统计: $totalParamsWithEnum 个参数有枚举值（共 $totalEnumValues 个枚举项），$totalParamsWithBitmask 个参数有位掩码，$totalParamsWithCopyValuesFrom 个参数有CopyValuesFrom');
        await _loadPx4FactMetadata();
        return;
      }
    } catch (e) {
      // MP格式加载失败，尝试标准格式
      print('⚠️ [参数XML解析] MP格式加载失败，尝试标准格式: $e');
    }

    // 加载标准格式的XML（向后兼容）
    try {
      final String xmlString =
          await rootBundle.loadString('assets/ParameterFactMetaData.xml');
      final document = XmlDocument.parse(xmlString);

      _isMpFormat = false;
      _metadataCache = {};

      // 查找所有 parameter 节点
      final parameters = document.findAllElements('parameter');

      for (final param in parameters) {
        final name = param.getAttribute('name');
        if (name == null || name.isEmpty) continue;

        // 解析参数元数据
        final metadata = _parseParameter(param);
        _metadataCache[name] = metadata;
      }

      // 标准格式不支持CopyValuesFrom，因为不是按固件类型组织的
      // 但如果有的话也可以处理（虽然不太可能）

      _isLoaded = true;
      print('✅ [参数XML解析] 标准格式加载完成，共解析 ${_metadataCache.length} 个参数');
      // 调试：打印前几个参数名称
      if (_metadataCache.isNotEmpty) {
        final sampleParams = _metadataCache.keys.take(5).toList();
        print('📋 [参数XML解析] 示例参数: $sampleParams');
      }
    } catch (e, stackTrace) {
      print('❌ [参数XML解析] 标准格式加载失败: $e');
      print('堆栈: $stackTrace');
      _isLoaded = true; // 即使失败也标记为已加载，避免重复尝试
    }
  }

  /// 手机端元数据目标。桌面端返回 null，维持全固件缓存。
  ///
  /// 进入飞控设置前已经收到 HEARTBEAT 时 registry 会包含可靠的
  /// MAV_AUTOPILOT/MAV_TYPE；未知机型时返回 null，避免错误裁剪。
  String? _mobileMetadataTarget() {
    if (!_isMobileProfile) return null;
    if (FirmwarePluginRegistry.autopilotType ==
        MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      return 'PX4';
    }
    if (FirmwarePluginRegistry.autopilotType !=
        MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA) {
      return null;
    }
    switch (FirmwarePluginRegistry.mavType) {
      case 1:
      case 19:
      case 20:
      case 21:
      case 22:
      case 23:
      case 24:
      case 25:
        return 'ArduPlane';
      case 5:
      case 10:
      case 11:
        return 'ArduRover';
      case 2:
      case 3:
      case 4:
      case 13:
      case 14:
      case 15:
        return 'ArduCopter2';
      default:
        return null;
    }
  }

  /// 处理CopyValuesFrom：对于有CopyValuesFrom但无枚举值的参数，从源参数复制枚举值
  /// 在所有参数解析完成后调用
  void _processCopyValuesFrom() {
    if (!_isMpFormat || _mpMetadataCache.isEmpty) {
      return; // 只处理MP格式
    }

    print('🔄 [CopyValuesFrom] 开始处理CopyValuesFrom引用...');
    int processedCount = 0;
    int successCount = 0;
    int failedCount = 0;
    final Set<String> circularRefs = {}; // 用于检测循环引用

    // 遍历所有固件类型
    for (final vehicleTypeEntry in _mpMetadataCache.entries) {
      final vehicleType = vehicleTypeEntry.key;
      final vehicleParams = vehicleTypeEntry.value;

      // 遍历该固件类型下的所有参数
      for (final paramEntry in vehicleParams.entries) {
        final paramName = paramEntry.key;
        final metadata = paramEntry.value;

        // 如果参数有CopyValuesFrom，从源参数复制/补齐枚举值
        if (metadata.copyValuesFrom != null) {
          processedCount++;
          final sourceParamName = metadata.copyValuesFrom!;

          // 检测循环引用
          final refKey = '$paramName->$sourceParamName';
          if (circularRefs.contains(refKey)) {
            print(
                '⚠️ [CopyValuesFrom] 检测到循环引用: $paramName -> $sourceParamName');
            failedCount++;
            continue;
          }
          circularRefs.add(refKey);

          // 尝试从当前固件类型中查找源参数
          ParameterMetadata? sourceMetadata = vehicleParams[sourceParamName];

          // 如果当前固件类型中没有，尝试从其他固件类型中查找
          if (sourceMetadata == null ||
              (sourceMetadata.enumValues == null ||
                  sourceMetadata.enumValues!.isEmpty)) {
            for (final otherVehicleParams in _mpMetadataCache.values) {
              if (otherVehicleParams.containsKey(sourceParamName)) {
                final otherSource = otherVehicleParams[sourceParamName]!;
                if (otherSource.enumValues != null &&
                    otherSource.enumValues!.isNotEmpty) {
                  sourceMetadata = otherSource;
                  _debugLog(
                      '📋 [CopyValuesFrom] $vehicleType.$paramName 从其他固件类型找到源参数 $sourceParamName');
                  break;
                }
              }
            }
          }

          // 如果找到了源参数且有枚举值，复制或补齐枚举值
          if (sourceMetadata != null &&
              sourceMetadata.enumValues != null &&
              sourceMetadata.enumValues!.isNotEmpty) {
            final sourceEnums = sourceMetadata.enumValues!;
            final currentEnums = metadata.enumValues;
            Map<int, String> mergedEnums;
            if (currentEnums == null || currentEnums.isEmpty) {
              mergedEnums = Map<int, String>.from(sourceEnums);
            } else {
              mergedEnums = Map<int, String>.from(currentEnums);
              for (final entry in sourceEnums.entries) {
                mergedEnums.putIfAbsent(entry.key, () => entry.value);
              }
            }

            final updatedMetadata = ParameterMetadata(
              displayName: metadata.displayName,
              description: metadata.description,
              unit: metadata.unit,
              min: metadata.min,
              max: metadata.max,
              defaultValue: metadata.defaultValue,
              enumValues: mergedEnums,
              bitmaskOptions: metadata.bitmaskOptions,
              group: metadata.group,
              path: metadata.path,
              user: metadata.user,
              rebootRequired: metadata.rebootRequired,
              copyValuesFrom: metadata.copyValuesFrom,
            );

            // 更新缓存
            vehicleParams[paramName] = updatedMetadata;
            successCount++;
            _debugLog(
                '✅ [CopyValuesFrom] $vehicleType.$paramName 从 $sourceParamName 合并了 ${mergedEnums.length} 个枚举值');
          } else {
            failedCount++;
            print(
                '⚠️ [CopyValuesFrom] $vehicleType.$paramName 无法从 $sourceParamName 复制枚举值（源参数不存在或无枚举值）');
          }

          circularRefs.remove(refKey); // 处理完成后移除，允许下次使用
        }
      }
    }

    print(
        '✅ [CopyValuesFrom] 处理完成: 总计 $processedCount 个参数，成功 $successCount 个，失败 $failedCount 个');
  }

  /// 验证关键参数的解析结果
  /// 对于RCx_OPTION、SERVOx_FUNCTION等关键参数，检查是否正确解析了枚举值
  /// 检查关键参数是否缺失（返回缺失的参数列表）
  /// 检查所有固件类型是否都有关键参数（如RC1_OPTION）
  List<String> _checkForMissingCriticalParameters() {
    if (!_isMpFormat || _mpMetadataCache.isEmpty) {
      return [];
    }

    // 定义关键参数列表（至少需要一个固件类型有这些参数）
    final criticalParams = [
      'RC1_OPTION',
      'RC5_OPTION',
      'SERVO1_FUNCTION',
    ];

    final missingParams = <String>[];

    // 检查每个关键参数是否至少在一个固件类型中存在
    for (final paramName in criticalParams) {
      bool foundInAnyVehicleType = false;
      for (final vehicleParams in _mpMetadataCache.values) {
        if (vehicleParams.containsKey(paramName)) {
          foundInAnyVehicleType = true;
          break;
        }
      }

      if (!foundInAnyVehicleType) {
        missingParams.add(paramName);
        print('⚠️ [参数检查] 关键参数 $paramName 在所有固件类型中都缺失');
      }
    }

    return missingParams;
  }

  /// 从ParameterMetaDataBackup.xml加载后备参数并合并到现有缓存中
  /// - 默认：缺失参数会被添加；已存在参数也会“补齐缺失的枚举/位掩码项”（不覆盖已有项）
  /// - [onlyEnhanceExisting] 为 true 时：只对已存在参数做补齐，不新增参数（用于缓存文件补丁）
  Future<void> _loadMpFormatBackup({bool onlyEnhanceExisting = false}) async {
    try {
      final String mpXmlString =
          await rootBundle.loadString('assets/ParameterMetaDataBackup.xml');
      final mpDocument = XmlDocument.parse(mpXmlString);

      // 检查是否是MP格式（包含<Params>根节点）
      final paramsElement = mpDocument.findElements('Params').firstOrNull;
      if (paramsElement == null) {
        print('⚠️ [参数后备] ParameterMetaDataBackup.xml 不是MP格式');
        return;
      }

      int addedCount = 0;
      int enhancedCount = 0;
      int skippedCount = 0;
      int enhancedEnumItems = 0;
      int enhancedBitmaskItems = 0;

      // 遍历所有固件类型节点（ArduCopter2、ArduPlane、ArduRover等）
      final vehicleTypeElements = paramsElement.children
          .whereType<XmlElement>()
          .where((e) => e.localName.isNotEmpty);

      for (final vehicleTypeElement in vehicleTypeElements) {
        final vehicleType = vehicleTypeElement.localName;

        // 如果该固件类型不存在，创建它；否则使用现有的
        if (!_mpMetadataCache.containsKey(vehicleType)) {
          _mpMetadataCache[vehicleType] = {};
        }

        final vehicleMetadata = _mpMetadataCache[vehicleType]!;

        // 遍历该固件类型下的所有参数节点
        final paramElements = vehicleTypeElement.children
            .whereType<XmlElement>()
            .where((e) => e.localName.isNotEmpty);

        for (final paramElement in paramElements) {
          final paramName = paramElement.localName;
          if (paramName.isEmpty) continue;

          // 解析MP格式的参数元数据（仅用于补丁/补齐，不应覆盖现有信息）
          final backupMeta = _parseMpParameter(paramElement);
          if (backupMeta == null) continue;

          final exists = vehicleMetadata.containsKey(paramName);
          if (!exists) {
            if (onlyEnhanceExisting) {
              skippedCount++;
              continue;
            }
            vehicleMetadata[paramName] = backupMeta;
            addedCount++;
            continue;
          }

          // 已存在：补齐缺失的枚举/位掩码项（不覆盖已有项）
          final current = vehicleMetadata[paramName]!;
          final beforeEnumLen = current.enumValues?.length ?? 0;
          final beforeBitmaskLen = current.bitmaskOptions?.length ?? 0;

          final merged = _mergeMetadataPreferBase(current, backupMeta);
          final afterEnumLen = merged.enumValues?.length ?? 0;
          final afterBitmaskLen = merged.bitmaskOptions?.length ?? 0;

          final enumDelta = afterEnumLen - beforeEnumLen;
          final bitmaskDelta = afterBitmaskLen - beforeBitmaskLen;

          if (enumDelta > 0 || bitmaskDelta > 0) {
            vehicleMetadata[paramName] = merged;
            enhancedCount++;
            if (enumDelta > 0) enhancedEnumItems += enumDelta;
            if (bitmaskDelta > 0) enhancedBitmaskItems += bitmaskDelta;
          } else {
            skippedCount++;
          }
        }
      }

      if (onlyEnhanceExisting) {
        print(
            '✅ [参数后备] 从ParameterMetaDataBackup.xml补齐完成: 补齐 $enhancedCount 个参数（+$enhancedEnumItems 枚举项，+$enhancedBitmaskItems 位掩码项），跳过 $skippedCount 个参数');
      } else {
        print(
            '✅ [参数后备] 从ParameterMetaDataBackup.xml合并完成: 添加 $addedCount 个参数；补齐 $enhancedCount 个参数（+$enhancedEnumItems 枚举项，+$enhancedBitmaskItems 位掩码项）；跳过 $skippedCount 个参数');
      }
    } catch (e) {
      // 后备 XML 损坏/截断时不应抛错：pdef 主数据源已加载成功，抛错会导致
      // 外层 catch 清空 _mpMetadataCache，全部参数选项 UI 整体失效。
      print('❌ [参数后备] 从ParameterMetaDataBackup.xml加载失败（已忽略，保留 pdef 缓存）: $e');
    }
  }

  /// 使用内置 apm.pdef_* 作为补丁源，补齐已加载缓存中的缺失枚举/位掩码项
  /// 默认不新增参数，避免无谓扩大参数集
  Future<void> _enhanceFromBundledPdef({required bool addMissingParams}) async {
    // 仅在 MP/pdef 结构下才有意义
    if (_mpMetadataCache.isEmpty) return;

    final pdefVehicleMap = {
      'ArduCopter': 'ArduCopter2',
      'ArduPlane': 'ArduPlane',
      'Rover': 'ArduRover',
    };

    int enhancedParams = 0;
    int enhancedEnumItems = 0;
    int enhancedBitmaskItems = 0;

    for (final entry in pdefVehicleMap.entries) {
      final pdefName = entry.key;
      final vehicleType = entry.value;
      final pdefPath = 'assets/apm_pdef/apm.pdef_$pdefName.xml';

      try {
        final String pdefXmlString = await rootBundle.loadString(pdefPath);
        final pdefDocument = XmlDocument.parse(pdefXmlString);
        final paramfileElement =
            pdefDocument.findElements('paramfile').firstOrNull;
        if (paramfileElement == null) continue;
        final vehiclesElement =
            paramfileElement.findElements('vehicles').firstOrNull;
        if (vehiclesElement == null) continue;

        if (!_mpMetadataCache.containsKey(vehicleType)) {
          _mpMetadataCache[vehicleType] = {};
        }
        final vehicleMetadata = _mpMetadataCache[vehicleType]!;

        // 与初次 pdef 加载一致：vehicles + libraries 下的所有 <parameters> 分组
        for (final parametersElement
            in _pdefParameterGroups(paramfileElement)) {
          for (final paramElement in parametersElement.findElements('param')) {
            final paramNameAttr = paramElement.getAttribute('name');
            if (paramNameAttr == null || paramNameAttr.isEmpty) continue;
            final paramName = paramNameAttr.contains(':')
                ? paramNameAttr.split(':').last
                : paramNameAttr;

            final pdefMeta = _parsePdefParameter(paramElement);
            if (pdefMeta == null) continue;

            final exists = vehicleMetadata.containsKey(paramName);
            if (!exists) {
              if (addMissingParams) {
                vehicleMetadata[paramName] = pdefMeta;
              }
              continue;
            }

            final current = vehicleMetadata[paramName]!;
            final beforeEnumLen = current.enumValues?.length ?? 0;
            final beforeBitmaskLen = current.bitmaskOptions?.length ?? 0;
            final merged = _mergeMetadataPreferBase(current, pdefMeta);
            final afterEnumLen = merged.enumValues?.length ?? 0;
            final afterBitmaskLen = merged.bitmaskOptions?.length ?? 0;
            final enumDelta = afterEnumLen - beforeEnumLen;
            final bitmaskDelta = afterBitmaskLen - beforeBitmaskLen;

            if (enumDelta > 0 || bitmaskDelta > 0) {
              vehicleMetadata[paramName] = merged;
              enhancedParams++;
              if (enumDelta > 0) enhancedEnumItems += enumDelta;
              if (bitmaskDelta > 0) enhancedBitmaskItems += bitmaskDelta;
            }
          }
        }
      } catch (_) {
        // pdef 文件缺失或解析失败时静默跳过
      }
    }

    if (enhancedParams > 0) {
      print(
          '✅ [参数补齐] 使用内置 apm.pdef 补齐完成: 补齐 $enhancedParams 个参数（+$enhancedEnumItems 枚举项，+$enhancedBitmaskItems 位掩码项）');
    }
  }

  /// 跨固件类型做“并集合并”，保证同名参数的枚举/位掩码选项不因来源差异而遗漏
  void _normalizeEnumsAndBitmasksAcrossVehicles() {
    if (!_isMpFormat || _mpMetadataCache.isEmpty) return;

    // paramName -> union enum/bitmask
    final unionEnum = <String, Map<int, String>>{};
    final unionBitmask = <String, Map<int, String>>{};

    for (final vehicleParams in _mpMetadataCache.values) {
      for (final entry in vehicleParams.entries) {
        final name = entry.key;
        final meta = entry.value;

        final enums = meta.enumValues;
        if (enums != null && enums.isNotEmpty) {
          unionEnum.putIfAbsent(name, () => <int, String>{});
          final m = unionEnum[name]!;
          for (final e in enums.entries) {
            m.putIfAbsent(e.key, () => e.value);
          }
        }

        final bits = meta.bitmaskOptions;
        if (bits != null && bits.isNotEmpty) {
          unionBitmask.putIfAbsent(name, () => <int, String>{});
          final m = unionBitmask[name]!;
          for (final b in bits) {
            m.putIfAbsent(b.bit, () => b.description);
          }
        }
      }
    }

    int enhancedParams = 0;
    int enhancedEnumItems = 0;
    int enhancedBitmaskItems = 0;

    for (final vehicleTypeEntry in _mpMetadataCache.entries) {
      final vehicleParams = vehicleTypeEntry.value;
      for (final paramEntry in vehicleParams.entries) {
        final name = paramEntry.key;
        final meta = paramEntry.value;

        final uEnum = unionEnum[name];
        final uBit = unionBitmask[name];
        if (uEnum == null && uBit == null) continue;

        final beforeEnumLen = meta.enumValues?.length ?? 0;
        final beforeBitmaskLen = meta.bitmaskOptions?.length ?? 0;

        ParameterMetadata merged = meta;
        if (uEnum != null && uEnum.isNotEmpty) {
          merged = _mergeMetadataPreferBase(
              merged, ParameterMetadata(enumValues: uEnum));
        }
        if (uBit != null && uBit.isNotEmpty) {
          final list = uBit.entries
              .map((e) => BitmaskOption(bit: e.key, description: e.value))
              .toList()
            ..sort((a, b) => a.bit.compareTo(b.bit));
          merged = _mergeMetadataPreferBase(
              merged, ParameterMetadata(bitmaskOptions: list));
        }

        final afterEnumLen = merged.enumValues?.length ?? 0;
        final afterBitmaskLen = merged.bitmaskOptions?.length ?? 0;
        final enumDelta = afterEnumLen - beforeEnumLen;
        final bitmaskDelta = afterBitmaskLen - beforeBitmaskLen;

        if (enumDelta > 0 || bitmaskDelta > 0) {
          vehicleParams[name] = merged;
          enhancedParams++;
          if (enumDelta > 0) enhancedEnumItems += enumDelta;
          if (bitmaskDelta > 0) enhancedBitmaskItems += bitmaskDelta;
        }
      }
    }

    if (enhancedParams > 0) {
      print(
          '✅ [参数归一化] 跨固件类型并集合并完成: 补齐 $enhancedParams 个参数（+$enhancedEnumItems 枚举项，+$enhancedBitmaskItems 位掩码项）');
    }
  }

  /// 合并元数据：以 base 为主，仅补齐缺失项（枚举/位掩码做并集，不覆盖 base 已有项）
  ParameterMetadata _mergeMetadataPreferBase(
      ParameterMetadata base, ParameterMetadata supplement) {
    Map<int, String>? mergedEnum;
    final baseEnum = base.enumValues;
    final supEnum = supplement.enumValues;
    if (baseEnum != null && baseEnum.isNotEmpty) {
      mergedEnum = Map<int, String>.from(baseEnum);
      if (supEnum != null && supEnum.isNotEmpty) {
        for (final e in supEnum.entries) {
          mergedEnum.putIfAbsent(e.key, () => e.value);
        }
      }
    } else if (supEnum != null && supEnum.isNotEmpty) {
      mergedEnum = Map<int, String>.from(supEnum);
    }

    List<BitmaskOption>? mergedBitmask;
    final baseBits = base.bitmaskOptions;
    final supBits = supplement.bitmaskOptions;
    if (baseBits != null && baseBits.isNotEmpty) {
      final map = <int, String>{};
      for (final b in baseBits) {
        map[b.bit] = b.description;
      }
      if (supBits != null && supBits.isNotEmpty) {
        for (final b in supBits) {
          map.putIfAbsent(b.bit, () => b.description);
        }
      }
      mergedBitmask = map.entries
          .map((e) => BitmaskOption(bit: e.key, description: e.value))
          .toList()
        ..sort((a, b) => a.bit.compareTo(b.bit));
    } else if (supBits != null && supBits.isNotEmpty) {
      mergedBitmask = supBits.toList()..sort((a, b) => a.bit.compareTo(b.bit));
    }

    // 其它字段保持 base 优先（仅在 base 为空时用 supplement 补齐）
    String? pickStr(String? a, String? b) =>
        (a != null && a.isNotEmpty) ? a : b;

    return ParameterMetadata(
      displayName: pickStr(base.displayName, supplement.displayName),
      description: pickStr(base.description, supplement.description),
      unit: pickStr(base.unit, supplement.unit),
      min: base.min ?? supplement.min,
      max: base.max ?? supplement.max,
      defaultValue: base.defaultValue ?? supplement.defaultValue,
      enumValues: mergedEnum,
      bitmaskOptions: mergedBitmask,
      group: pickStr(base.group, supplement.group),
      path: pickStr(base.path, supplement.path),
      user: pickStr(base.user, supplement.user),
      rebootRequired: base.rebootRequired || supplement.rebootRequired,
      copyValuesFrom: pickStr(base.copyValuesFrom, supplement.copyValuesFrom),
    );
  }

  void _validateCriticalParameters() {
    if (!_isMpFormat || _mpMetadataCache.isEmpty) {
      return; // 只验证MP格式
    }

    print('🔍 [参数验证] 开始验证关键参数的解析结果...');

    // 定义关键参数列表（需要枚举值的参数）
    final criticalParams = [
      'RC1_OPTION',
      'RC2_OPTION',
      'RC3_OPTION',
      'RC4_OPTION',
      'RC5_OPTION',
      'RC6_OPTION',
      'RC7_OPTION',
      'RC8_OPTION',
      'RC9_OPTION',
      'RC10_OPTION',
      'RC11_OPTION',
      'RC12_OPTION',
      'RC13_OPTION',
      'RC14_OPTION',
      'RC15_OPTION',
      'RC16_OPTION',
      'SERVO1_FUNCTION',
      'SERIAL1_PROTOCOL',
      'SERIAL1_BAUD',
    ];

    int totalChecked = 0;
    int missingEnumCount = 0;
    final List<String> missingEnumParams = [];

    // 遍历所有固件类型
    for (final vehicleTypeEntry in _mpMetadataCache.entries) {
      final vehicleType = vehicleTypeEntry.key;
      final vehicleParams = vehicleTypeEntry.value;

      // 检查每个关键参数
      for (final paramName in criticalParams) {
        if (vehicleParams.containsKey(paramName)) {
          totalChecked++;
          final metadata = vehicleParams[paramName]!;

          // 检查是否有枚举值
          if (metadata.enumValues == null || metadata.enumValues!.isEmpty) {
            missingEnumCount++;
            final key = '$vehicleType.$paramName';
            missingEnumParams.add(key);
            print(
                '⚠️ [参数验证] $key 缺少枚举值（CopyValuesFrom: ${metadata.copyValuesFrom ?? "无"}）');

            // 对于RCx_OPTION，如果缺少枚举值且没有CopyValuesFrom，这是问题
            if (paramName.startsWith('RC') &&
                paramName.endsWith('_OPTION') &&
                metadata.copyValuesFrom == null) {
              print(
                  '❌ [参数验证] $key 是RC_OPTION参数但缺少枚举值且无CopyValuesFrom，这可能导致下拉列表为空');
            }
          } else {
            // 验证枚举值数量是否合理（至少应该有"0:Do Nothing"）
            if (metadata.enumValues!.isEmpty) {
              _debugLog('⚠️ [参数验证] $vehicleType.$paramName 枚举值为空');
            } else {
              // 检查是否有"0:Do Nothing"或类似的基础选项
              final hasDoNothing = metadata.enumValues!.containsKey(0) &&
                  (metadata.enumValues![0]!.toLowerCase().contains('nothing') ||
                      metadata.enumValues![0]!.toLowerCase().contains('none') ||
                      metadata.enumValues![0]!
                          .toLowerCase()
                          .contains('disable'));

              if (!hasDoNothing &&
                  paramName.startsWith('RC') &&
                  paramName.endsWith('_OPTION')) {
                _debugLog(
                    '⚠️ [参数验证] $vehicleType.$paramName 枚举值中缺少"0:Do Nothing"基础选项');
              }
            }
          }
        }
      }
    }

    // 输出验证结果
    if (missingEnumCount > 0) {
      print(
          '⚠️ [参数验证] 验证完成: 检查了 $totalChecked 个关键参数，其中 $missingEnumCount 个缺少枚举值');
      if (missingEnumParams.length <= 10) {
        for (final param in missingEnumParams) {
          print('  - $param');
        }
      } else {
        for (int i = 0; i < 10; i++) {
          print('  - ${missingEnumParams[i]}');
        }
        print('  ... 还有 ${missingEnumParams.length - 10} 个参数缺少枚举值');
      }
    } else {
      _debugLog('✅ [参数验证] 验证完成: 所有 $totalChecked 个关键参数都有枚举值');
    }
  }

  /// 解析单个参数节点
  ParameterMetadata _parseParameter(XmlElement param) {
    String? shortDesc;
    String? longDesc;
    String? unit;
    double? min;
    double? max;
    double? defaultValue;
    Map<int, String>? enumValues;
    List<BitmaskOption>? bitmaskOptions;

    // 解析 short_desc
    final shortDescElement = param.findElements('short_desc').firstOrNull;
    final shortDescText = shortDescElement?.innerText.trim();
    // 只有当描述不为空且不是参数名称本身时才使用
    if (shortDescText != null && shortDescText.isNotEmpty) {
      shortDesc = shortDescText;
    }

    // 解析 long_desc
    final longDescElement = param.findElements('long_desc').firstOrNull;
    final longDescText = longDescElement?.innerText.trim();
    // 只有当描述不为空时才使用
    if (longDescText != null && longDescText.isNotEmpty) {
      longDesc = longDescText;
    }

    // 解析 unit
    final unitElement = param.findElements('unit').firstOrNull;
    unit = unitElement?.innerText.trim();

    // 解析 min
    final minElement = param.findElements('min').firstOrNull;
    if (minElement != null) {
      min = double.tryParse(minElement.innerText.trim());
    }

    // 解析 max
    final maxElement = param.findElements('max').firstOrNull;
    if (maxElement != null) {
      max = double.tryParse(maxElement.innerText.trim());
    }

    // 解析 default
    final defaultAttr = param.getAttribute('default');
    if (defaultAttr != null) {
      defaultValue = double.tryParse(defaultAttr.trim());
    }

    // 解析 values (枚举值)
    final valuesElement = param.findElements('values').firstOrNull;
    if (valuesElement != null) {
      enumValues = {};
      final valueElements = valuesElement.findElements('value');
      for (final valueElement in valueElements) {
        final codeStr = valueElement.getAttribute('code');
        if (codeStr != null) {
          final code = int.tryParse(codeStr.trim());
          if (code != null) {
            final description = valueElement.innerText.trim();
            enumValues[code] = description;
          }
        }
      }
    }

    // 解析位掩码（从 short_desc 或 long_desc 中解析）
    // 优先从 short_desc 解析（如 EKF2_GPS_CHECK 的位掩码在 short_desc 中）
    String? descToParse = shortDesc ?? longDesc;
    if (descToParse != null && descToParse.isNotEmpty) {
      bitmaskOptions = _parseBitmaskFromDescription(descToParse);
    }

    return ParameterMetadata(
      description: shortDesc ?? longDesc,
      shortDesc: shortDesc,
      longDesc: longDesc,
      unit: unit,
      min: min,
      max: max,
      defaultValue: defaultValue,
      enumValues: enumValues?.isNotEmpty == true ? enumValues : null,
      bitmaskOptions:
          bitmaskOptions?.isNotEmpty == true ? bitmaskOptions : null,
    );
  }

  /// 从描述中解析位掩码选项
  /// 支持多种格式：
  /// - "0 : 说明\n1 : 说明"
  /// - "Bit 0: 说明\nBit 1: 说明"
  /// - "0: 说明\n1: 说明"
  List<BitmaskOption>? _parseBitmaskFromDescription(String description) {
    final List<BitmaskOption> options = [];

    // 检查是否包含位掩码关键词或格式特征
    final lowerDesc = description.toLowerCase();
    final hasBitmaskKeywords = lowerDesc.contains('bitmask') ||
        lowerDesc.contains('bit mask') ||
        lowerDesc.contains('bit position') ||
        lowerDesc.contains('set bits');

    // 检查是否包含位掩码格式（数字 : 说明）
    final hasBitmaskFormat = RegExp(r'\d+\s*:\s*[^\n]+').hasMatch(description);

    if (!hasBitmaskKeywords && !hasBitmaskFormat) {
      return null;
    }

    // 尝试多种正则表达式模式
    final patterns = [
      // 格式: "0 : 说明" 或 "0: 说明"（最常见）
      RegExp(r'^(\d+)\s*:\s*(.+?)(?=\n|\d+\s*:|$)', multiLine: true),
      // 格式: "Bit 0: 说明" 或 "bit 0: 说明"
      RegExp(r'(?:bit|Bit)\s+(\d+)\s*:\s*(.+?)(?=\n|(?:bit|Bit)\s+\d+|$)',
          caseSensitive: false, multiLine: true),
      // 格式: "0 = 说明"
      RegExp(r'^(\d+)\s*=\s*(.+?)(?=\n|\d+\s*=|$)', multiLine: true),
    ];

    for (final pattern in patterns) {
      final matches = pattern.allMatches(description);
      if (matches.isNotEmpty) {
        for (final match in matches) {
          final bitStr = match.group(1);
          final desc = match.group(2)?.trim();

          if (bitStr != null && desc != null && desc.isNotEmpty) {
            final bit = int.tryParse(bitStr);
            if (bit != null && bit >= 0 && bit < 32) {
              // 限制在32位内
              options.add(BitmaskOption(bit: bit, description: desc));
            }
          }
        }

        if (options.isNotEmpty) {
          // 按位位置排序
          options.sort((a, b) => a.bit.compareTo(b.bit));
          return options;
        }
      }
    }

    return null;
  }

  /// 解析MP格式的参数节点
  /// MP格式示例：
  /// <GPS_TYPE>
  ///   <DisplayName>1st GPS type</DisplayName>
  ///   <Description>GPS type of 1st GPS</Description>
  ///   <Values>0:None,1:AUTO,2:uBlox,...</Values>
  ///   <Range>0.000 0.400</Range>
  ///   <Bitmask>0:NSats,1:HDoP</Bitmask>
  ///   <Units>Hz</Units>
  ///   <RebootRequired>True</RebootRequired>
  ///   <User>Advanced</User>
  ///   <Group>CAM_</Group>
  ///   <Path>../libraries/AP_Camera/AP_Camera.cpp</Path>
  /// </GPS_TYPE>
  ParameterMetadata? _parseMpParameter(XmlElement paramElement) {
    // 获取参数名称（在解析其他字段之前获取，以便在日志中使用）
    final paramName = paramElement.localName;

    String? displayName;
    String? description;
    String? unit;
    double? min;
    double? max;
    Map<int, String>? enumValues;
    List<BitmaskOption>? bitmaskOptions;
    String? group;
    String? path;
    String? user;
    bool rebootRequired = false;

    // 解析 DisplayName
    final displayNameElement =
        paramElement.findElements('DisplayName').firstOrNull;
    if (displayNameElement != null) {
      displayName = displayNameElement.innerText.trim();
    }

    // 解析 Description
    final descriptionElement =
        paramElement.findElements('Description').firstOrNull;
    if (descriptionElement != null) {
      description = descriptionElement.innerText.trim();
    }

    // 解析 Units
    final unitsElement = paramElement.findElements('Units').firstOrNull;
    if (unitsElement != null) {
      unit = unitsElement.innerText.trim();
    }

    // 解析 Range（格式：0.000 0.400 或 -0.5 0.95）
    final rangeElement = paramElement.findElements('Range').firstOrNull;
    if (rangeElement != null) {
      final rangeText = rangeElement.innerText.trim();
      final rangeParts = rangeText.split(RegExp(r'\s+'));
      if (rangeParts.length >= 2) {
        min = double.tryParse(rangeParts[0]);
        max = double.tryParse(rangeParts[1]);
      }
    }

    // 解析 Values（格式：0:None,1:AUTO,2:uBlox 或 0:Disabled,0.1:Very Low,0.2:Low）
    final valuesElement = paramElement.findElements('Values').firstOrNull;
    if (valuesElement != null) {
      final valuesText = valuesElement.innerText.trim();
      if (paramName == 'RC5_OPTION' || paramName == 'RC1_OPTION') {
        print('🔍 [Values解析] $paramName - Values文本长度: ${valuesText.length}');
        print(
            '🔍 [Values解析] $paramName - Values前200字符: ${valuesText.length > 200 ? valuesText.substring(0, 200) : valuesText}...');
      }
      enumValues = _parseValuesString(valuesText);
      if (paramName == 'RC5_OPTION' || paramName == 'RC1_OPTION') {
        print(
            '🔍 [Values解析] $paramName - 解析后枚举值数量: ${enumValues?.length ?? 0}');
        if (enumValues != null && enumValues!.isNotEmpty) {
          final sampleEntries = enumValues!.entries
              .take(5)
              .map((e) => '${e.key}:${e.value}')
              .join(', ');
          print('✅ [Values解析] $paramName - 示例枚举值: $sampleEntries...');
        } else {
          print('❌ [Values解析] $paramName - 枚举值解析失败或为空');
        }
      }
    }

    // 解析 Bitmask（格式：0:NSats,1:HDoP）
    final bitmaskElement = paramElement.findElements('Bitmask').firstOrNull;
    if (bitmaskElement != null) {
      final bitmaskText = bitmaskElement.innerText.trim();
      final bitmaskValues = _parseValuesString(bitmaskText);
      if (bitmaskValues != null && bitmaskValues.isNotEmpty) {
        bitmaskOptions = bitmaskValues.entries
            .map((e) => BitmaskOption(bit: e.key, description: e.value))
            .toList();
        bitmaskOptions.sort((a, b) => a.bit.compareTo(b.bit));
      }
    }

    // 解析 Group（参数分组）
    final groupElement = paramElement.findElements('Group').firstOrNull;
    if (groupElement != null) {
      group = groupElement.innerText.trim();
    }

    // 解析 Path（源码路径）
    final pathElement = paramElement.findElements('Path').firstOrNull;
    if (pathElement != null) {
      path = pathElement.innerText.trim();
    }

    // 解析 User（用户级别：Standard/Advanced）
    final userElement = paramElement.findElements('User').firstOrNull;
    if (userElement != null) {
      user = userElement.innerText.trim();
    }

    // 解析 RebootRequired（是否需要重启）
    final rebootRequiredElement =
        paramElement.findElements('RebootRequired').firstOrNull;
    if (rebootRequiredElement != null) {
      final rebootText = rebootRequiredElement.innerText.trim().toLowerCase();
      rebootRequired = rebootText == 'true' || rebootText == '1';
    }

    // 解析 CopyValuesFrom（如果存在，需要从源参数复制枚举值）
    String? copyValuesFrom;
    final copyValuesFromElement =
        paramElement.findElements('CopyValuesFrom').firstOrNull;
    if (copyValuesFromElement != null) {
      copyValuesFrom = copyValuesFromElement.innerText.trim();
      _debugLog('📋 [XML解析] $paramName 发现 CopyValuesFrom: $copyValuesFrom');
    }

    // 调试：打印SERVO1_FUNCTION的解析结果
    if (paramName == 'SERVO1_FUNCTION' ||
        (paramName.startsWith('SERVO') && paramName.endsWith('_FUNCTION'))) {
      print(
          '🔍 [XML解析] $paramName - 枚举值数量: ${enumValues?.length ?? 0}, CopyValuesFrom: $copyValuesFrom');
      if (enumValues != null && enumValues.isNotEmpty) {
        final sampleEntries = enumValues.entries
            .take(5)
            .map((e) => '${e.key}:${e.value}')
            .join(', ');
        print('   📋 示例枚举值: $sampleEntries...');
      }
    }

    return ParameterMetadata(
      displayName: displayName,
      description: description,
      unit: unit,
      min: min,
      max: max,
      enumValues: enumValues?.isNotEmpty == true ? enumValues : null,
      bitmaskOptions:
          bitmaskOptions?.isNotEmpty == true ? bitmaskOptions : null,
      group: group,
      path: path,
      user: user,
      rebootRequired: rebootRequired,
      copyValuesFrom: copyValuesFrom,
    );
  }

  /// pdef 的参数分两处：
  /// 1. `<vehicles><parameters>` —— 车型自身的参数（ArduCopter 约 101 条）
  /// 2. `<libraries><parameters>` —— 各前缀共享库（SERVO_*、GPS_*、OSD_* 等），
  ///    占整个文件的 98%
  /// 只读第一处会让绝大多数参数没有元数据，界面只能退化成数字输入框。
  List<XmlElement> _pdefParameterGroups(XmlElement paramfileElement) {
    final groups = <XmlElement>[];
    final vehiclesElement =
        paramfileElement.findElements('vehicles').firstOrNull;
    if (vehiclesElement != null) {
      groups.addAll(vehiclesElement.findElements('parameters'));
    }
    final librariesElement =
        paramfileElement.findElements('libraries').firstOrNull;
    if (librariesElement != null) {
      groups.addAll(librariesElement.findElements('parameters'));
    }
    return groups;
  }

  /// 解析 apm.pdef.xml 格式的参数节点
  /// 格式示例：
  /// <param humanName="Servo output function" name="SERVO1_FUNCTION" documentation="..." user="Standard">
  ///   <field name="Units">PWM</field>
  ///   <field name="Range">800 2200</field>
  ///   <values>
  ///     <value code="0">Disabled</value>
  ///     <value code="33">Motor1</value>
  ///   </values>
  ///   <field name="RebootRequired">True</field>
  /// </param>
  ParameterMetadata? _parsePdefParameter(XmlElement paramElement) {
    String? displayName;
    String? description;
    String? unit;
    double? min;
    double? max;
    Map<int, String>? enumValues;
    List<BitmaskOption>? bitmaskOptions;
    String? user;
    bool rebootRequired = false;
    String? copyValuesFrom; // CopyValuesFrom字段（pdef格式可能不支持，但为了一致性添加）

    // 解析 humanName（相当于 DisplayName）
    final humanNameAttr = paramElement.getAttribute('humanName');
    if (humanNameAttr != null && humanNameAttr.isNotEmpty) {
      displayName = humanNameAttr.trim();
    }

    // 解析 documentation（相当于 Description）
    final documentationAttr = paramElement.getAttribute('documentation');
    if (documentationAttr != null && documentationAttr.isNotEmpty) {
      description = documentationAttr.trim();
    }

    // 解析 user（用户级别：Standard/Advanced）
    final userAttr = paramElement.getAttribute('user');
    if (userAttr != null && userAttr.isNotEmpty) {
      user = userAttr.trim();
    }

    // 解析 CopyValuesFrom（pdef格式通常不支持，但检查一下）
    final copyValuesFromElement =
        paramElement.findElements('CopyValuesFrom').firstOrNull;
    if (copyValuesFromElement != null) {
      copyValuesFrom = copyValuesFromElement.innerText.trim();
      _debugLog('📋 [XML解析-pdef] 发现 CopyValuesFrom: $copyValuesFrom');
    }

    // 解析 field 节点
    final fieldElements = paramElement.findElements('field');
    for (final fieldElement in fieldElements) {
      final fieldName = fieldElement.getAttribute('name');
      if (fieldName == null || fieldName.isEmpty) continue;

      final fieldValue = fieldElement.innerText.trim();

      switch (fieldName) {
        case 'Units':
          unit = fieldValue;
          break;
        case 'Range':
          final rangeParts = fieldValue.split(RegExp(r'\s+'));
          if (rangeParts.length >= 2) {
            min = double.tryParse(rangeParts[0]);
            max = double.tryParse(rangeParts[1]);
          }
          break;
        case 'RebootRequired':
          final rebootText = fieldValue.toLowerCase();
          rebootRequired = rebootText == 'true' || rebootText == '1';
          break;
      }
    }

    // 解析 values（枚举值）
    final valuesElement = paramElement.findElements('values').firstOrNull;
    if (valuesElement != null) {
      enumValues = {};
      final valueElements = valuesElement.findElements('value');

      // 调试：对于 RCx_OPTION 参数，输出详细信息
      final paramName = paramElement.getAttribute('name') ?? 'unknown';
      if (paramName.contains('RC') && paramName.contains('OPTION')) {
        print(
            '🔍 [pdef解析] $paramName - 找到 <values> 标签，包含 ${valueElements.length} 个 <value> 子元素');
      }

      int parsedCount = 0;
      int failedCount = 0;

      for (final valueElement in valueElements) {
        final codeStr = valueElement.getAttribute('code');
        if (codeStr != null) {
          final code = int.tryParse(codeStr.trim());
          if (code != null) {
            final valueText = valueElement.innerText.trim();
            if (valueText.isNotEmpty) {
              enumValues[code] = valueText;
              parsedCount++;
            } else {
              failedCount++;
              if (paramName.contains('RC') &&
                  paramName.contains('OPTION') &&
                  failedCount <= 3) {
                print('⚠️ [pdef解析] $paramName - <value code="$codeStr"> 的文本为空');
              }
            }
          } else {
            failedCount++;
            if (paramName.contains('RC') &&
                paramName.contains('OPTION') &&
                failedCount <= 3) {
              print('⚠️ [pdef解析] $paramName - 无法解析 code 属性: "$codeStr"');
            }
          }
        } else {
          failedCount++;
          if (paramName.contains('RC') &&
              paramName.contains('OPTION') &&
              failedCount <= 3) {
            print('⚠️ [pdef解析] $paramName - <value> 元素缺少 code 属性');
          }
        }
      }

      if (paramName.contains('RC') && paramName.contains('OPTION')) {
        print(
            '✅ [pdef解析] $paramName - 解析完成: 成功 $parsedCount 个，失败 $failedCount 个');
        if (enumValues.isNotEmpty) {
          final sampleEntries = enumValues.entries
              .take(5)
              .map((e) => '${e.key}:${e.value}')
              .join(', ');
          print('   📋 示例枚举值: $sampleEntries...');
        }
      }
    } else {
      // 调试：对于 RCx_OPTION 参数，如果没有 values 标签，输出警告
      final paramName = paramElement.getAttribute('name') ?? 'unknown';
      if (paramName.contains('RC') && paramName.contains('OPTION')) {
        print('⚠️ [pdef解析] $paramName - 未找到 <values> 标签');
      }
    }

    // 解析 bitmask（位掩码）
    final bitmaskElement = paramElement.findElements('bitmask').firstOrNull;
    if (bitmaskElement != null) {
      bitmaskOptions = [];
      final bitElements = bitmaskElement.findElements('bit');
      for (final bitElement in bitElements) {
        final codeStr = bitElement.getAttribute('code');
        if (codeStr != null) {
          final code = int.tryParse(codeStr.trim());
          if (code != null) {
            final bitText = bitElement.innerText.trim();
            bitmaskOptions.add(BitmaskOption(bit: code, description: bitText));
          }
        }
      }
      if (bitmaskOptions.isNotEmpty) {
        bitmaskOptions.sort((a, b) => a.bit.compareTo(b.bit));
      }
    }

    return ParameterMetadata(
      displayName: displayName,
      description: description,
      unit: unit,
      min: min,
      max: max,
      enumValues: enumValues?.isNotEmpty == true ? enumValues : null,
      bitmaskOptions:
          bitmaskOptions?.isNotEmpty == true ? bitmaskOptions : null,
      user: user,
      rebootRequired: rebootRequired,
      copyValuesFrom: copyValuesFrom,
    );
  }

  /// 解析Values字符串（格式：0:None,1:AUTO,2:uBlox 或 0:Disabled,0.1:Very Low,0.2:Low）
  /// 支持整数和小数作为key
  /// 改进：处理包含换行符、特殊字符（括号、逗号）的长字符串
  Map<int, String>? _parseValuesString(String valuesText) {
    if (valuesText.isEmpty) return null;

    // 清理字符串：移除换行符和多余的空白字符
    final cleanedText = valuesText
        .replaceAll(RegExp(r'\s+'), ' ') // 将多个空白字符替换为单个空格
        .replaceAll(RegExp(r'\n|\r'), '') // 移除换行符
        .trim();

    if (cleanedText.isEmpty) return null;

    final enumValues = <int, String>{};
    int parseErrors = 0;
    final List<String> errorDetails = [];

    // 使用正则表达式分割，但要注意描述中可能包含逗号（如 "ArmDisarm (4.1 and lower)"）
    // 策略：按 "数字:" 模式分割，但需要处理描述中的逗号
    // 先找到所有 "数字:" 的位置
    final pattern = RegExp(r'(-?\d+(?:\.\d+)?)\s*:');
    final matches = pattern.allMatches(cleanedText);

    if (matches.isEmpty) {
      debugPrint('⚠️ [Values解析] 未找到有效的枚举值格式。文本长度: ${cleanedText.length}');
      debugPrint(
          '⚠️ [Values解析] 前200字符: ${cleanedText.length > 200 ? cleanedText.substring(0, 200) : cleanedText}...');
      return null;
    }

    // 调试：输出匹配数量（对于包含关键字的文本）
    if (cleanedText.contains('Do Nothing') || cleanedText.contains('Flip')) {
      debugPrint('🔍 [Values解析] 找到 ${matches.length} 个枚举值匹配');
    }

    // 提取每个枚举值对
    for (int i = 0; i < matches.length; i++) {
      final match = matches.elementAt(i);
      final codeStr = match.group(1)!;
      final startIndex = match.start;
      final endIndex = (i < matches.length - 1)
          ? matches.elementAt(i + 1).start
          : cleanedText.length;

      // 提取描述（从冒号后到下一个枚举值或字符串结尾）
      final valuePart = cleanedText.substring(startIndex, endIndex);
      final colonIndex = valuePart.indexOf(':');

      if (colonIndex < 0) continue;

      // 从冒号后开始提取描述，移除开头的空格
      var desc = valuePart.substring(colonIndex + 1).trim();

      // 移除末尾的逗号（如果有）
      // 注意：描述中可能包含逗号，所以只有在确定是最后一个字符是逗号时才移除
      // 更安全的做法：检查下一个字符是否是数字（新的枚举值开始）
      while (desc.endsWith(',') && desc.length > 1) {
        desc = desc.substring(0, desc.length - 1).trim();
      }

      final cleanDesc = desc;

      if (cleanDesc.isEmpty) {
        parseErrors++;
        errorDetails.add('${AppText.ui('代码 ')}${codeStr}${AppText.ui(' 的描述为空')}');
        continue;
      }

      // 解析代码
      var code = int.tryParse(codeStr);
      // 如果是小数，转换为整数（例如0.1 -> 1，0.2 -> 2，但这样会丢失精度）
      // 更好的方式是使用double作为key，但为了保持兼容性，我们使用int
      // 对于小数，我们将其乘以10的幂次方转换为整数
      if (code == null) {
        final doubleValue = double.tryParse(codeStr);
        if (doubleValue != null) {
          // 将小数转换为整数：0.1 -> 1, 0.2 -> 2, 0.3 -> 3
          // 假设最多两位小数，乘以100
          code = (doubleValue * 100).round();
        }
      }

      if (code != null) {
        enumValues[code] = cleanDesc;
      } else {
        parseErrors++;
        errorDetails.add('${AppText.ui('无法解析代码: ')}${codeStr}');
      }
    }

    // 如果有解析错误，记录日志
    if (parseErrors > 0) {
      _debugLog(
          '⚠️ [Values解析] 解析了 ${enumValues.length} 个枚举值，但有 $parseErrors 个错误');
      if (errorDetails.length <= 5) {
        for (final error in errorDetails) {
          _debugLog('  - $error');
        }
      } else {
        for (int i = 0; i < 5; i++) {
          _debugLog('  - ${errorDetails[i]}');
        }
        _debugLog('  ... 还有 ${errorDetails.length - 5} 个错误');
      }
    } else if (enumValues.isNotEmpty && _debugMode) {
      _debugLog('✅ [Values解析] 成功解析 ${enumValues.length} 个枚举值');
    }

    return enumValues.isNotEmpty ? enumValues : null;
  }

  /// ArduPilot 4.7.1+ jerk 参数二次改名：pdef 多为旧名，飞控回包为新名。
  static const Map<String, String> _paramMetadataNameAliases = {
    'PSC_NE_JERK': 'PSC_JERK_NE',
    'PSC_JERK_NE': 'PSC_NE_JERK',
    'PSC_D_JERK': 'PSC_JERK_D',
    'PSC_JERK_D': 'PSC_D_JERK',
    'Q_P_NE_JERK': 'Q_P_JERK_NE',
    'Q_P_JERK_NE': 'Q_P_NE_JERK',
    'Q_P_D_JERK': 'Q_P_JERK_D',
    'Q_P_JERK_D': 'Q_P_D_JERK',
  };

  static String? _metadataAliasName(String paramName) =>
      _paramMetadataNameAliases[paramName];

  ParameterMetadata? _lookupInMap(
    Map<String, ParameterMetadata> params,
    String name,
  ) {
    final direct = params[name];
    if (direct != null) return direct;
    final alias = _metadataAliasName(name);
    if (alias == null) return null;
    return params[alias];
  }

  /// 获取参数元数据（标准格式，向后兼容）
  ParameterMetadata? getParameterMetadata(String paramName) {
    if (_isMpFormat) {
      // MP格式：尝试从所有固件类型中查找（向后兼容）
      for (final vehicleParams in _mpMetadataCache.values) {
        final meta = _lookupInMap(vehicleParams, paramName);
        if (meta != null) return meta;
      }
      return null;
    } else {
      return _lookupInMap(_metadataCache, paramName);
    }
  }

  /// 加载 PX4 ParameterFactMetaData.xml（可与 MP/AP 元数据并存）。
  Future<void> _loadPx4FactMetadata() async {
    if (_px4MetadataCache.isNotEmpty) return;
    try {
      final String xmlString =
          await rootBundle.loadString('assets/ParameterFactMetaData.xml');
      final document = XmlDocument.parse(xmlString);
      for (final param in document.findAllElements('parameter')) {
        final name = param.getAttribute('name');
        if (name == null || name.isEmpty) continue;
        _px4MetadataCache[name] = _parseParameter(param);
      }
      print(
          '✅ [参数XML解析] PX4 ParameterFactMetaData 已加载: ${_px4MetadataCache.length} 个参数');
    } catch (e) {
      print('⚠️ [参数XML解析] PX4 ParameterFactMetaData 加载失败: $e');
    }
  }

  /// PX4 专用元数据查询。
  ParameterMetadata? getPx4ParameterMetadata(String paramName) =>
      _px4MetadataCache[paramName];

  /// 获取参数元数据（MP格式，按固件类型）
  /// [paramName] 参数名称
  /// [vehicleType] 固件类型（如"ArduCopter2"、"ArduPlane"、"ArduRover"、"PX4"）
  ParameterMetadata? getParameterMetadataByVehicleType(
      String paramName, String vehicleType) {
    if (vehicleType == 'PX4') {
      return _px4MetadataCache[paramName];
    }

    if (!_isMpFormat) {
      // 如果不是MP格式，使用标准格式的查询方法
      return getParameterMetadata(paramName);
    }

    // 从指定固件类型的缓存中查找（含 4.7.1 jerk 新旧名互查）
    final vehicleParams = _mpMetadataCache[vehicleType];
    if (vehicleParams != null) {
      final meta = _lookupInMap(vehicleParams, paramName);
      if (meta != null) return meta;
    }

    // 如果指定固件类型中找不到，尝试从所有固件类型中查找（向后兼容）
    return getParameterMetadata(paramName);
  }

  /// 获取所有已加载的参数名称
  List<String> getAllParameterNames() {
    if (_isMpFormat) {
      // MP格式：返回所有固件类型的参数名称（去重）
      final allNames = <String>{};
      for (final vehicleParams in _mpMetadataCache.values) {
        allNames.addAll(vehicleParams.keys);
      }
      return allNames.toList();
    } else {
      return _metadataCache.keys.toList();
    }
  }

  /// 获取所有支持的固件类型（MP格式）
  List<String> getSupportedVehicleTypes() {
    if (_isMpFormat) {
      return _mpMetadataCache.keys.toList();
    }
    return [];
  }

  /// 获取指定固件类型的所有参数元数据（用于分组等操作）
  Map<String, ParameterMetadata>? getVehicleTypeMetadata(String vehicleType) {
    if (_isMpFormat) {
      return _mpMetadataCache[vehicleType];
    }
    return null;
  }

  /// 检查是否已加载
  bool get isLoaded => _isLoaded;

  /// 是否已有可用的参数元数据缓存（MP/AP 或 PX4）
  bool get hasUsableCache {
    return _metadataCache.isNotEmpty ||
        _px4MetadataCache.isNotEmpty ||
        _mpMetadataCache.isNotEmpty;
  }

  /// 清除加载状态以便重新加载
  void clearLoadState() {
    _isLoaded = false;
  }

  /// 检查是否使用MP格式
  bool get isMpFormat => _isMpFormat;

  /// 解析XML字符串（用于从文件加载）
  Future<void> _parseXmlString(String xmlString, {String? fileName}) async {
    try {
      // XmlDocument.parse 在 4MB pdef 上是 CPU 密集操作，放到后台 isolate
      // 避免首次进入飞控设置页时主线程被卡住。
      final document = await compute(XmlDocument.parse, xmlString);

      // 检查是否是 pdef 格式
      final paramfileElement = document.findElements('paramfile').firstOrNull;
      if (paramfileElement != null) {
        final vehiclesElement =
            paramfileElement.findElements('vehicles').firstOrNull;
        if (vehiclesElement != null) {
          final parametersElements = vehiclesElement.findElements('parameters');
          for (final parametersElement in parametersElements) {
            final vehicleName = parametersElement.getAttribute('name');
            if (vehicleName == null) continue;

            // 映射到MP格式的vehicleType
            String vehicleType = vehicleName;
            if (vehicleName == 'ArduCopter')
              vehicleType = 'ArduCopter2';
            else if (vehicleName == 'Rover') vehicleType = 'ArduRover';

            final vehicleMetadata = <String, ParameterMetadata>{};
            final paramElements = parametersElement.findElements('param');
            for (final paramElement in paramElements) {
              final paramNameAttr = paramElement.getAttribute('name');
              if (paramNameAttr == null || paramNameAttr.isEmpty) continue;

              String paramName = paramNameAttr;
              if (paramName.contains(':')) {
                paramName = paramName.split(':').last;
              }

              final metadata = _parsePdefParameter(paramElement);
              if (metadata != null) {
                vehicleMetadata[paramName] = metadata;
              }
            }

            if (vehicleMetadata.isNotEmpty) {
              _mpMetadataCache[vehicleType] = vehicleMetadata;
              debugPrint(
                  '✅ [参数XML解析] 从缓存加载固件类型 $vehicleType，共 ${vehicleMetadata.length} 个参数');
            }
          }
        }
      }
    } catch (e) {
      debugPrint('❌ [参数XML解析] 解析XML字符串失败: $e');
    }
  }

  /// 解析PX4 JSON格式的参数元数据
  /// PX4使用JSON格式存储参数元数据
  Future<void> _parsePX4JsonString(String jsonString,
      {String? fileName}) async {
    try {
      final jsonData = jsonDecode(jsonString) as Map<String, dynamic>;

      // PX4 JSON格式示例：
      // {
      //   "parameters": [
      //     {
      //       "name": "PARAM_NAME",
      //       "type": "FLOAT",
      //       "default": 1.0,
      //       "min": 0.0,
      //       "max": 100.0,
      //       "unit": "m",
      //       "description": "Parameter description",
      //       "group": "GroupName",
      //       "values": {...} // 枚举值（可选）
      //     }
      //   ]
      // }

      final parameters = jsonData['parameters'] as List<dynamic>?;
      if (parameters == null) {
        debugPrint('⚠️ [参数JSON解析] PX4 JSON格式无效：缺少parameters字段');
        return;
      }

      final vehicleMetadata = <String, ParameterMetadata>{};

      for (final paramData in parameters) {
        final paramMap = paramData as Map<String, dynamic>;
        final paramName = paramMap['name'] as String?;
        if (paramName == null || paramName.isEmpty) continue;

        // 解析参数元数据
        final displayName = paramMap['short_desc'] as String? ??
            paramMap['description'] as String?;
        final description = paramMap['description'] as String?;
        final unit = paramMap['unit'] as String?;
        final min = (paramMap['min'] as num?)?.toDouble();
        final max = (paramMap['max'] as num?)?.toDouble();
        final defaultValue = (paramMap['default'] as num?)?.toDouble();
        final group = paramMap['group'] as String?;

        // 解析枚举值（如果有）
        Map<int, String>? enumValues;
        final values = paramMap['values'] as Map<String, dynamic>?;
        if (values != null) {
          enumValues = {};
          for (final entry in values.entries) {
            final key = int.tryParse(entry.key);
            if (key != null && entry.value is String) {
              enumValues[key] = entry.value as String;
            }
          }
        }

        final metadata = ParameterMetadata(
          displayName: displayName,
          description: description,
          unit: unit,
          min: min,
          max: max,
          defaultValue: defaultValue,
          group: group,
          enumValues: enumValues,
        );

        vehicleMetadata[paramName] = metadata;
      }

      if (vehicleMetadata.isNotEmpty) {
        _mpMetadataCache['PX4'] = vehicleMetadata;
        debugPrint('✅ [参数JSON解析] 从缓存加载PX4参数，共 ${vehicleMetadata.length} 个参数');
      }
    } catch (e) {
      debugPrint('❌ [参数JSON解析] 解析PX4 JSON失败: $e');
    }
  }
}
