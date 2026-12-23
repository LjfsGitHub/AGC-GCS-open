import 'package:flutter/material.dart';
import '../firmware/apm/ap_copter_47_parameter_profile.dart';
import '../firmware/apm/ap_parameter_read_aliases.dart';
import '../firmware/apm/ap_plane_47_parameter_profile.dart';
import '../protocol/mavlink_command_builder.dart';
import 'crash_log_service.dart';
import 'parameter_xml_parser.dart';
import 'parameter_translation_service.dart';
import '../utils/app_text.dart';

/// 参数元数据服务
/// 完全使用MP的XML格式（ParameterMetaDataBackup.xml）
/// 支持多语言描述（根据当前语言环境返回翻译后的描述）
class ParameterMetadataService {
  static ParameterMetadataService? _instance;
  static ParameterMetadataService get instance {
    _instance ??= ParameterMetadataService._();
    return _instance!;
  }

  ParameterMetadataService._() {
    // 语言包按需加载是异步的：加载完成后踢一次重建，让首屏的英文兜底
    // 替换成对应语言的说明。
    _translationService.revision.addListener(_onTranslationLoaded);
  }

  void _onTranslationLoaded() {
    metadataRevision.value++;
  }

  bool _isLoaded = false;

  // XML 解析器
  final ParameterXmlParser _xmlParser = ParameterXmlParser.instance;

  // 翻译服务
  final ParameterTranslationService _translationService =
      ParameterTranslationService.instance;

  // 加载元数据的Future（用于确保只加载一次）
  Future<void>? _loadMetadataFuture;

  /// 元数据「就绪版本号」。每次真正拿到可用缓存后 +1。
  ///
  /// 手机端不预加载元数据（见 flight_control_settings_screen.dart
  /// _scheduleMetadataLoad），参数页首屏往往在 XML 解析完成前就渲染完了。
  /// 参数行又用 Selector 按「参数值」缓存，元数据解析完成后界面不会自动
  /// 重建，于是带枚举/位掩码的参数一直显示成普通数字输入框。参数页监听
  /// 这个版本号即可在加载完成后强制刷新已渲染的行。
  final ValueNotifier<int> metadataRevision = ValueNotifier<int>(0);

  /// 最近一次查询使用的语言：语言包是懒加载的，加载完成后再踢一次重建
  Locale? _lastLocale;

  /// 手机端在 HEARTBEAT 确认机型前会 defer（解析器直接 return、缓存为空）。
  /// 这里做「页面仍活跃时才继续」的低频重试：机型一旦确认，下一次重试就
  /// 会真正解析。页面离开超过 30s 后自动停止，避免后台常驻定时器。
  bool _deferredRetryScheduled = false;
  int _deferredRetryCount = 0;
  DateTime? _lastMetadataRequest;

  /// 从assets文件加载参数元数据
  /// 完全使用MP的XML格式，不再使用JSON
  /// 扩展：支持从下载的缓存文件加载
  /// [cachedFilePaths] 可选的缓存文件路径列表
  Future<void> loadMetadata({List<String>? cachedFilePaths}) async {
    _lastMetadataRequest = DateTime.now();
    if (_isLoaded) {
      return; // 已经加载过，直接返回
    }

    // 如果正在加载，等待加载完成
    if (_loadMetadataFuture != null) {
      return _loadMetadataFuture;
    }

    // 开始加载
    _loadMetadataFuture = _doLoadMetadata(cachedFilePaths: cachedFilePaths);
    try {
      await _loadMetadataFuture;
    } finally {
      // 加载完成后清除Future，允许重新加载（如果需要）
      _loadMetadataFuture = null;
    }
  }

  /// 实际执行加载的方法
  Future<void> _doLoadMetadata({List<String>? cachedFilePaths}) async {
    if (_isLoaded) {
      debugPrint('⏱️ [参数元数据] 已加载，跳过重复加载');
      return; // 已经加载过，直接返回
    }

    final loadStartTime = DateTime.now();
    debugPrint('⏱️ [参数元数据] 开始加载: ${loadStartTime.millisecondsSinceEpoch}');

    try {
      // 加载 XML 元数据（支持从缓存文件加载）
      final xmlLoadStartTime = DateTime.now();
      await _xmlParser.loadMetadata(cachedFilePaths: cachedFilePaths);
      final xmlLoadEndTime = DateTime.now();
      debugPrint(
          '⏱️ [参数元数据] XML解析完成，耗时: ${xmlLoadEndTime.difference(xmlLoadStartTime).inMilliseconds}ms');

      // 翻译文件按界面语言懒加载（简繁各 1.3 MB，不一起常驻内存）
      final translationLoadStartTime = DateTime.now();
      final locale = _lastLocale;
      if (locale != null) {
        await _translationService.ensureLoadedFor(locale);
      }
      debugPrint(
          '⏱️ [参数元数据] 翻译加载完成，耗时: ${DateTime.now().difference(translationLoadStartTime).inMilliseconds}ms');
    } catch (e, st) {
      // 解析中途抛异常（内存紧张、XML 损坏等）时，缓存里通常已经有可用
      // 数据。旧实现直接向上抛出、`_isLoaded` 永远停在 false，手机端就表现
      // 为「所有枚举/位掩码参数一直是普通数字输入框」且后台无限重试解析。
      CrashLogService.instance.recordError(e, st, type: 'fc_metadata_load');
      debugPrint('⚠️ [参数元数据] 加载过程异常: $e');
    }

    // 以「缓存里到底有没有东西」为准，而不是「整条流程有没有跑完」。
    _isLoaded = _xmlParser.hasUsableCache;
    if (_isLoaded) {
      _deferredRetryCount = 0;
      // 通知所有参数输入控件：元数据已就绪，可以用下拉框/位掩码重建了。
      metadataRevision.value++;
    } else {
      debugPrint('⚠️ [参数元数据] 加载流程结束但无可用参数元数据缓存');
      _scheduleDeferredRetry();
    }

    final loadEndTime = DateTime.now();
    debugPrint(
        '⏱️ [参数元数据] 加载完成，总耗时: ${loadEndTime.difference(loadStartTime).inMilliseconds}ms');
  }

  /// 手机端 defer 后的低频重试（由页面活跃度决定何时停止）。
  ///
  /// 不轮询解析大 XML：defer 时解析器几乎零成本直接返回，只会读一次
  /// FirmwarePluginRegistry；机型确认后的那次重试才真正解析当前机型 pdef。
  /// 重试成功会由 _doLoadMetadata 递增 metadataRevision 刷新界面。
  void _scheduleDeferredRetry() {
    if (_deferredRetryScheduled) return;
    _deferredRetryScheduled = true;
    _deferredRetryCount++;
    // 前 6 次 2s，之后退避到 5s；不设固定次数上限，由「页面是否还在
    // 请求元数据」决定何时停止，覆盖「先开 App、过很久才连飞控」的场景。
    final delay = Duration(seconds: _deferredRetryCount <= 6 ? 2 : 5);
    Future.delayed(delay, () async {
      _deferredRetryScheduled = false;
      if (_isLoaded && _xmlParser.hasUsableCache) return;
      final last = _lastMetadataRequest;
      if (last == null ||
          DateTime.now().difference(last) > const Duration(seconds: 30)) {
        return; // 页面已离开，停止后台重试；再次进入页面会重新触发
      }
      // loadMetadata() 内部若已有加载中的 Future 会直接等待它；
      // 那次加载结束后 _doLoadMetadata 会自行安排下一次重试。
      await loadMetadata();
    });
  }

  /// 确保元数据已加载（如果未加载则等待加载完成）
  /// 这个方法可以在需要元数据时调用，确保元数据已准备好
  Future<void> ensureMetadataLoaded() async {
    _lastMetadataRequest = DateTime.now();
    if (_isLoaded && _xmlParser.hasUsableCache) {
      return; // 已经加载过，直接返回
    }

    if (_isLoaded && !_xmlParser.hasUsableCache) {
      debugPrint('⚠️ [参数元数据] 上次加载无可用缓存，重新加载...');
      _isLoaded = false;
      _loadMetadataFuture = null;
      _xmlParser.clearLoadState();
    }

    // 如果正在加载，等待加载完成
    if (_loadMetadataFuture != null) {
      await _loadMetadataFuture;
      return;
    }

    // 如果未加载，开始加载
    await loadMetadata();
  }

  /// 检查元数据是否已加载（公共方法，用于外部检查）
  bool get isMetadataLoaded => _isLoaded;

  /// RC 通道选项翻译（RC1_OPTION 为共享键）；元数据缺英文时作 UI 兜底
  String? getRcOptionTranslationLabel(int optionValue, Locale locale) {
    if (!_isLoaded) {
      return null;
    }
    return _translationService.getOptionValueTranslation(
      'RC1_OPTION',
      optionValue.toString(),
      locale,
    );
  }

  /// RC 通道选项英文标签（RC1_OPTION 共享枚举）；用于中文 UI「中文 (English)」
  String? getRcOptionEnglishLabel(int optionValue, {int? mavType}) {
    final types = <int?>[if (mavType != null && mavType > 0) mavType, 1, 2, null];
    for (final type in types) {
      ParameterMetadata? meta;
      if (type != null && _xmlParser.isMpFormat) {
        final vehicleType = _mavTypeToVehicleType(type);
        if (vehicleType != null) {
          meta = _xmlParser.getParameterMetadataByVehicleType(
              'RC1_OPTION', vehicleType);
        }
      }
      meta ??= _xmlParser.getParameterMetadata('RC1_OPTION');
      if (meta != null) {
        meta = _mergeRcOptionEnumsFromRc1(
          meta,
          'RC1_OPTION',
          mavType: type,
        );
        final label = meta.enumValues?[optionValue];
        if (label != null && label.isNotEmpty) {
          return label;
        }
      }
    }
    return null;
  }

  /// 中文 RC 选项标签：优先「中文 (English)」
  String formatRcOptionBilingualLabel(
    String primaryText,
    Locale locale, {
    int? optionCode,
    int? mavType,
  }) {
    if (locale.languageCode != 'zh' || optionCode == null) {
      return primaryText;
    }
    final english = getRcOptionEnglishLabel(optionCode, mavType: mavType);
    if (english == null || english.isEmpty || english == primaryText) {
      return primaryText;
    }
    return '$primaryText ($english)';
  }

  /// 触发元数据加载（如果未加载，不等待完成）
  /// 用于在同步方法中触发异步加载
  void triggerMetadataLoad() {
    if (!_isLoaded && _loadMetadataFuture == null) {
      loadMetadata().catchError((error) {
        debugPrint('⚠️ [参数元数据] 触发加载失败: $error');
      });
    }
  }

  /// 获取参数说明信息（完全使用XML数据）
  /// [paramName] 参数名称
  /// [mavType] 可选的MAV_TYPE，用于按固件类型查询（MP格式）
  /// [locale] 可选的语言环境，用于多语言支持
  Map<String, String> getParameterInfo(String paramName,
      {int? mavType, int? autopilotType, Locale? locale}) {
    // 如果元数据未加载，尝试同步加载（不阻塞，但可能返回默认值）
    // 注意：这是一个同步方法，不能等待异步加载
    // 调用者应该在使用前调用ensureMetadataLoaded()
    if (!_isLoaded && _loadMetadataFuture == null) {
      // 异步触发加载（不等待）
      loadMetadata().catchError((error) {
        debugPrint('⚠️ [参数元数据] 异步加载失败: $error');
      });
    }

    // 记录当前语言并按需加载对应语言包（未就绪时先返回英文，加载完成后重建）
    _lastLocale = locale;
    if (locale != null && !_translationService.isLoadedFor(locale)) {
      _translationService.ensureLoadedFor(locale).catchError((error) {
        debugPrint('⚠️ [参数元数据] 触发翻译加载失败: $error');
      });
    }

    // 设置当前参数名（用于翻译查找）
    _setCurrentParamName(paramName);

    // 如果提供了mavType且使用MP格式，优先从对应固件类型中查找
    ParameterMetadata? xmlMetadata;
    if (mavType != null && _xmlParser.isMpFormat) {
      final vehicleType =
          _mavTypeToVehicleType(mavType, autopilotType: autopilotType);
      if (vehicleType != null) {
        xmlMetadata = _xmlParser.getParameterMetadataByVehicleType(
            paramName, vehicleType);
      }
    }

    if (xmlMetadata == null && autopilotType == 12) {
      xmlMetadata = _xmlParser.getPx4ParameterMetadata(paramName);
    }

    // 如果上面没找到，使用通用查询（PX4 不回退到 ArduPilot 同名参数）
    if (xmlMetadata == null && autopilotType != 12) {
      xmlMetadata = _xmlParser.getParameterMetadata(paramName);
    }

    if (xmlMetadata != null) {
      // 根据语言环境获取描述（支持多语言）
      final desc =
          _getLocalizedDescription(xmlMetadata, locale, paramName: paramName);
      // 根据语言环境获取显示名称（支持多语言）
      final displayName =
          _getLocalizedDisplayName(xmlMetadata, locale, paramName: paramName);

      // 获取翻译后的单位
      String translatedUnit = xmlMetadata.unit ?? '';
      if (translatedUnit.isNotEmpty &&
          locale != null &&
          locale.languageCode != 'en') {
        translatedUnit =
            _translationService.getUnitTranslation(translatedUnit, locale) ??
                translatedUnit;
      }

      // 获取翻译后的分组
      String translatedGroup = xmlMetadata.group ?? '';
      if (translatedGroup.isNotEmpty &&
          locale != null &&
          locale.languageCode != 'en') {
        translatedGroup =
            _translationService.getGroupTranslation(translatedGroup, locale) ??
                translatedGroup;
      }

      // 获取翻译后的用户级别
      String translatedUser = xmlMetadata.user ?? '';
      if (translatedUser.isNotEmpty &&
          locale != null &&
          locale.languageCode != 'en') {
        translatedUser = _translationService.getUserLevelTranslation(
                translatedUser, locale) ??
            translatedUser;
      }

      return {
        'min': xmlMetadata.min?.toString() ?? '-',
        'max': xmlMetadata.max?.toString() ?? '-',
        'desc': desc,
        'displayName': displayName,
        'unit': translatedUnit,
        'group': translatedGroup,
        'user': translatedUser,
      };
    }

    // XML中没有找到参数，尝试从翻译文件中获取翻译
    // 这样可以支持那些只在翻译文件中定义的新参数
    if (locale != null && locale.languageCode != 'en') {
      final translation = _translationService.getTranslation(
        paramName,
        '', // 没有英文原文
        locale,
        isDisplayName: true,
      );

      if (translation != null &&
          translation.isNotEmpty &&
          translation != _getDefaultDescription(locale)) {
        // 找到了翻译，返回翻译的displayName和description
        final descTranslation = _translationService.getTranslation(
          paramName,
          '',
          locale,
          isDisplayName: false,
        );

        return {
          'min': '-',
          'max': '-',
          'desc': descTranslation ?? translation,
          'displayName': translation,
          'unit': '',
          'group': '',
          'user': '',
        };
      }
    }

    // 默认值（XML中没有，翻译文件中也没有）
    // desc 留空：避免使用「参数说明」占位串当作正文（与全部参数表「说明」列混淆）
    return {
      'min': '-',
      'max': '-',
      'desc': '',
      'displayName': paramName,
      'unit': '',
      'group': '',
      'user': '',
    };
  }

  /// 根据语言环境获取本地化的显示名称
  /// 优先使用翻译文件中的翻译，如果没有则使用XML中的英文displayName
  String _getLocalizedDisplayName(ParameterMetadata metadata, Locale? locale,
      {String? paramName}) {
    // 优先使用DisplayName（简短名称），如果没有则使用Description（完整描述）
    final englishDisplayName =
        metadata.displayName ?? metadata.description ?? '';

    if (englishDisplayName.isEmpty) {
      return paramName ?? _getCurrentParamName() ?? '';
    }

    // 如果是英文，直接返回
    if (locale == null || locale.languageCode == 'en') {
      return englishDisplayName;
    }

    // 获取参数名（优先使用传入的，否则使用缓存的）
    final currentParamName = paramName ?? _getCurrentParamName();
    if (currentParamName == null) {
      return englishDisplayName;
    }

    // 尝试从翻译文件获取翻译（优先翻译DisplayName）
    final translation = _translationService.getTranslation(
      currentParamName,
      englishDisplayName,
      locale,
      isDisplayName: true, // 明确指定这是DisplayName
    );

    // 如果有翻译且不为空，返回翻译；否则返回英文原文
    if (translation != null &&
        translation.isNotEmpty &&
        translation != _getDefaultDescription(locale)) {
      return translation;
    }

    // 如果翻译为空或等于默认占位符，返回英文原文
    return englishDisplayName;
  }

  /// 根据语言环境获取本地化的描述
  /// 优先使用翻译文件中的翻译，如果没有则使用XML中的英文描述
  String _getLocalizedDescription(ParameterMetadata metadata, Locale? locale,
      {String? paramName}) {
    // 优先使用Description（完整描述），如果没有则使用DisplayName（简短名称）
    final englishDesc = metadata.description ?? metadata.displayName ?? '';

    if (englishDesc.isEmpty) {
      return '';
    }

    // 如果是英文，直接返回
    if (locale == null || locale.languageCode == 'en') {
      return englishDesc;
    }

    // 语言包未就绪时先返回英文原文，加载完成后由 revision 触发重建
    if (!_translationService.isLoadedFor(locale)) {
      _translationService.ensureLoadedFor(locale).catchError((error) {
        debugPrint('⚠️ [参数元数据] 触发翻译服务加载失败: $error');
      });
      return englishDesc;
    }

    // 获取参数名（优先使用传入的，否则使用缓存的）
    final currentParamName = paramName ?? _getCurrentParamName();
    if (currentParamName == null) {
      return englishDesc;
    }

    // 尝试从翻译文件获取翻译
    // 优先翻译Description，如果没有则翻译DisplayName
    final isDescription =
        metadata.description != null && metadata.description!.isNotEmpty;
    final translation = _translationService.getTranslation(
      currentParamName,
      englishDesc,
      locale,
      isDisplayName: !isDescription,
    );

    // 如果有翻译且不为空，返回翻译；否则返回英文原文（而不是"参数说明"占位符）
    if (translation != null &&
        translation.isNotEmpty &&
        translation != _getDefaultDescription(locale)) {
      return translation;
    }

    // 如果翻译为空或等于默认占位符，返回英文原文
    return englishDesc;
  }

  // 临时存储当前查询的参数名（用于翻译查找）
  String? _currentParamName;

  /// 设置当前查询的参数名（用于翻译查找）
  void _setCurrentParamName(String paramName) {
    _currentParamName = paramName;
  }

  /// 获取当前查询的参数名
  String? _getCurrentParamName() {
    return _currentParamName;
  }

  /// 获取默认描述（根据语言环境）
  String _getDefaultDescription(Locale? locale) {
    final langCode = locale?.languageCode ?? 'en';
    switch (langCode) {
      case 'zh':
        return AppText.ui('参数说明');
      case 'en':
        return 'Parameter Description';
      default:
        return 'Parameter Description';
    }
  }

  /// 将MAV_TYPE映射到MP的vehicleType字符串
  /// 参考MP的映射关系
  /// 扩展：添加PX4支持（通过autopilot类型判断）
  String? _mavTypeToVehicleType(int mavType, {int? autopilotType}) {
    // 如果autopilotType是PX4（12），返回PX4
    if (autopilotType == 12) {
      // MAV_AUTOPILOT_PX4
      return 'PX4';
    }

    // ArduPilot固件类型映射
    switch (mavType) {
      case 1: // MAV_TYPE_FIXED_WING
        return 'ArduPlane';
      case 2: // MAV_TYPE_QUADROTOR
        return 'ArduCopter2';
      case 5: // MAV_TYPE_ROVER
      case 10: // MAV_TYPE_GROUND_ROVER
      case 11: // MAV_TYPE_SURFACE_BOAT
        return 'ArduRover';
      case 3: // MAV_TYPE_COAXIAL
      case 4: // MAV_TYPE_HELICOPTER
        return 'ArduHeli'; // 如果MP支持
      default:
        return null;
    }
  }

  /// 获取完整的参数元数据（包括枚举值和位掩码）
  /// [paramName] 参数名称
  /// [mavType] 可选的MAV_TYPE，用于按固件类型查询（MP格式）
  /// [autopilotType] 可选的AUTOPILOT类型，用于区分PX4和ArduPilot
  /// [locale] 可选的语言环境，用于多语言支持
  ParameterMetadata? getParameterMetadata(String paramName,
      {int? mavType, int? autopilotType, Locale? locale}) {
    // 如果元数据未加载，尝试同步加载（不阻塞，但可能返回null）
    // 注意：这是一个同步方法，不能等待异步加载
    // 调用者应该在使用前调用ensureMetadataLoaded()
    if (!_isLoaded) {
      if (_loadMetadataFuture == null) {
        // 异步触发加载（不等待）
        loadMetadata();
      }
      // 只要解析器里已经有可用缓存就继续往下查：加载流程可能在中途
      // 抛过异常（见 _doLoadMetadata 的注释），此时 _isLoaded 与缓存
      // 状态可能不同步，不能再凭布尔值把整页元数据判死。
      if (!_xmlParser.hasUsableCache) {
        debugPrint('⚠️ [参数元数据] 元数据未加载，无法获取 $paramName');
        return null;
      }
    }

    // 设置当前参数名（用于翻译查找）
    _setCurrentParamName(paramName);

    // 记录语言并按需加载语言包（未就绪时本次先用英文，加载完成后重建）
    _lastLocale = locale;
    if (locale != null && !_translationService.isLoadedFor(locale)) {
      _translationService.ensureLoadedFor(locale).catchError((error) {
        debugPrint('⚠️ [参数元数据] 触发翻译加载失败: $error');
      });
    }

    // 特殊处理：SERVO*_FUNCTION 参数使用与通道设置界面相同的完整枚举定义
    // PX4 跳过 AP 专用后备，优先 XML
    if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      // 继续走正常 XML 路径
    } else if (paramName.startsWith('SERVO') && paramName.endsWith('_FUNCTION')) {
      final info = getParameterInfo(paramName,
          mavType: mavType, autopilotType: autopilotType, locale: locale);
      // 优先从XML元数据中获取枚举值，如果没有则使用硬编码列表
      // 注意：需要Apply翻译，所以先获取英文版本，然后Apply翻译
      final servoFunctionEnumValuesEn = _getServoFunctionEnumValues(
          mavType: mavType, locale: const Locale('en'));

      // Apply翻译（如果 locale 不是英文）
      Map<int, String>? servoFunctionEnumValues;
      if (locale != null &&
          locale.languageCode != 'en' &&
          servoFunctionEnumValuesEn.isNotEmpty) {
        servoFunctionEnumValues = {};
        // 所有 SERVOx_FUNCTION 参数使用相同的枚举值，统一使用 SERVO1_FUNCTION 作为翻译键
        final translationKey = 'SERVO1_FUNCTION';
        servoFunctionEnumValuesEn.forEach((code, englishText) {
          // 使用 getOptionValueTranslation 从 _OPTION_VALUES 中获取翻译
          // 注意：所有 SERVOx_FUNCTION 都使用 SERVO1_FUNCTION 的选项值翻译
          final translated = _translationService.getOptionValueTranslation(
            translationKey,
            code.toString(),
            locale,
          );
          // 如果找到翻译，使用双语格式 "中文 (English)"，否则使用英文原文
          if (translated != null &&
              translated.isNotEmpty &&
              translated != englishText) {
            servoFunctionEnumValues![code] = '$translated ($englishText)';
          } else {
            servoFunctionEnumValues![code] = englishText;
          }
        });
      } else {
        // 英文环境，直接使用英文版本
        servoFunctionEnumValues = servoFunctionEnumValuesEn;
      }

      return ParameterMetadata(
        displayName: info['desc'],
        description: info['desc'],
        min: double.tryParse(info['min'] ?? '0'),
        max: double.tryParse(info['max'] ?? '128'),
        enumValues: servoFunctionEnumValues,
      );
    }

    // 如果提供了mavType且使用MP格式，优先从对应固件类型中查找
    if (mavType != null && _xmlParser.isMpFormat) {
      final vehicleType =
          _mavTypeToVehicleType(mavType, autopilotType: autopilotType);
      if (vehicleType != null) {
        var metadata = _xmlParser.getParameterMetadataByVehicleType(
            paramName, vehicleType);
        if (metadata != null) {
          // 调试：检查关键参数
          if ((paramName == 'RC5_OPTION' || paramName == 'RC1_OPTION') &&
              (metadata.enumValues == null || metadata.enumValues!.isEmpty)) {
            debugPrint(
                '⚠️ [参数元数据] $vehicleType.$paramName 没有枚举值（CopyValuesFrom: ${metadata.copyValuesFrom ?? "无"}）');
          }
          metadata = _mergeRcOptionEnumsFromRc1(
            metadata,
            paramName,
            mavType: mavType,
            autopilotType: autopilotType,
          );
          // Apply多语言支持
          return _applyLocalization(metadata, locale, paramName: paramName);
        }
      }
    }

    // 从 XML 获取（标准格式或MP格式的向后兼容查询）
    var metadata = autopilotType == 12
        ? _xmlParser.getPx4ParameterMetadata(paramName)
        : _xmlParser.getParameterMetadata(paramName);

    // 调试：检查关键参数
    // PX4 跳过
    if (autopilotType != MavlinkCommandBuilder.MAV_AUTOPILOT_PX4 &&
        (paramName == 'RC5_OPTION' || paramName == 'RC1_OPTION') &&
        (metadata == null ||
            metadata.enumValues == null ||
            metadata.enumValues!.isEmpty)) {
      debugPrint(
          '⚠️ [参数元数据] 从向后兼容查询获取 $paramName，元数据: ${metadata != null ? "找到" : "未找到"}，枚举值: ${metadata?.enumValues?.length ?? 0}');
    }

    if (metadata != null) {
      // CopyValuesFrom处理现在在XML解析器中的_processCopyValuesFrom()方法中自动完成
      // 解析器会在所有参数解析完成后统一处理CopyValuesFrom引用，无需在这里再次处理

      if (autopilotType != MavlinkCommandBuilder.MAV_AUTOPILOT_PX4 &&
          metadata.enumValues == null &&
          paramName.startsWith('SERIAL') &&
          paramName.endsWith('_PROTOCOL')) {
        final portNum = paramName.replaceAll(RegExp(r'SERIAL|_PROTOCOL'), '');
        if (portNum.isNotEmpty && portNum != '1') {
          final serial1Metadata =
              _xmlParser.getParameterMetadata('SERIAL1_PROTOCOL');
          if (serial1Metadata?.enumValues != null &&
              serial1Metadata!.enumValues!.isNotEmpty) {
            debugPrint(
                '✅ [参数元数据] $paramName 从 SERIAL1_PROTOCOL 复制了 ${serial1Metadata.enumValues!.length} 个枚举值');
            metadata = ParameterMetadata(
              displayName: metadata.displayName,
              description: metadata.description,
              unit: metadata.unit,
              min: metadata.min,
              max: metadata.max,
              defaultValue: metadata.defaultValue,
              enumValues: serial1Metadata.enumValues,
              bitmaskOptions: metadata.bitmaskOptions,
              group: metadata.group,
              path: metadata.path,
              user: metadata.user,
              rebootRequired: metadata.rebootRequired,
            );
          }
        }
      }

      metadata = _mergeRcOptionEnumsFromRc1(
        metadata,
        paramName,
        mavType: mavType,
        autopilotType: autopilotType,
      );

      // Apply多语言支持
      return _applyLocalization(metadata, locale, paramName: paramName);
    }

    if (autopilotType != MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      for (final alt in ApParameterReadAliases.expandBidirectional(
        [paramName],
        ApCopter47ParameterProfile.renameTable,
      )) {
        if (alt == paramName) continue;
        final altMeta = autopilotType == 12
            ? _xmlParser.getPx4ParameterMetadata(alt)
            : _xmlParser.getParameterMetadata(alt);
        if (altMeta != null) {
          return _applyLocalization(altMeta, locale, paramName: paramName);
        }
      }
      for (final alt in ApParameterReadAliases.expandBidirectional(
        [paramName],
        ApPlane47ParameterProfile.renameTable,
      )) {
        if (alt == paramName) continue;
        final altMeta = _xmlParser.getParameterMetadata(alt);
        if (altMeta != null) {
          return _applyLocalization(altMeta, locale, paramName: paramName);
        }
      }
    }

    return null;
  }

  bool _isRcOptionParam(String paramName) =>
      paramName.startsWith('RC') && paramName.endsWith('_OPTION');

  /// RCx_OPTION 与 RC1_OPTION 共享同一套枚举；缓存/pdef 里 RC5~RC16 常缺新选项（如 181 QuickTune）
  ParameterMetadata _mergeRcOptionEnumsFromRc1(
    ParameterMetadata metadata,
    String paramName, {
    int? mavType,
    int? autopilotType,
  }) {
    if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4 ||
        !_isRcOptionParam(paramName)) {
      return metadata;
    }

    ParameterMetadata? rc1Metadata;
    if (mavType != null && _xmlParser.isMpFormat) {
      final vehicleType =
          _mavTypeToVehicleType(mavType, autopilotType: autopilotType);
      if (vehicleType != null) {
        rc1Metadata =
            _xmlParser.getParameterMetadataByVehicleType('RC1_OPTION', vehicleType);
      }
    }
    rc1Metadata ??= _xmlParser.getParameterMetadata('RC1_OPTION');

    final rc1Enums = rc1Metadata?.enumValues;
    if (rc1Enums == null || rc1Enums.isEmpty) {
      return metadata;
    }

    final baseEnums = metadata.enumValues;
    if (baseEnums == null || baseEnums.isEmpty) {
      return ParameterMetadata(
        displayName: metadata.displayName,
        description: metadata.description,
        unit: metadata.unit,
        min: metadata.min,
        max: metadata.max,
        defaultValue: metadata.defaultValue,
        enumValues: Map<int, String>.from(rc1Enums),
        bitmaskOptions: metadata.bitmaskOptions,
        group: metadata.group,
        path: metadata.path,
        user: metadata.user,
        rebootRequired: metadata.rebootRequired,
        copyValuesFrom: metadata.copyValuesFrom,
      );
    }

    final merged = Map<int, String>.from(baseEnums);
    var added = 0;
    for (final entry in rc1Enums.entries) {
      if (!merged.containsKey(entry.key)) {
        merged[entry.key] = entry.value;
        added++;
      }
    }
    if (added == 0) {
      return metadata;
    }

    return ParameterMetadata(
      displayName: metadata.displayName,
      description: metadata.description,
      unit: metadata.unit,
      min: metadata.min,
      max: metadata.max,
      defaultValue: metadata.defaultValue,
      enumValues: merged,
      bitmaskOptions: metadata.bitmaskOptions,
      group: metadata.group,
      path: metadata.path,
      user: metadata.user,
      rebootRequired: metadata.rebootRequired,
      copyValuesFrom: metadata.copyValuesFrom,
    );
  }

  /// Apply多语言支持到参数元数据
  /// 替换displayName、description、enumValues、unit、group、user、bitmaskOptions中的描述为翻译后的文本
  ParameterMetadata _applyLocalization(
      ParameterMetadata metadata, Locale? locale,
      {String? paramName}) {
    // 获取参数名（优先使用传入的，否则使用缓存的）
    final currentParamName = paramName ?? _getCurrentParamName();
    if (currentParamName == null) {
      return metadata;
    }

    // 修复/补齐已知位掩码参数的缺失选项（例如 OSD_OPTIONS 的 bit 5~7 在某些元数据源里会丢失）
    final normalizedMetadata =
        _supplementKnownBitmaskOptions(metadata, currentParamName);

    if (locale == null || locale.languageCode == 'en') {
      return normalizedMetadata; // 英文不需要翻译
    }

    // 翻译displayName
    String? translatedDisplayName;
    if (normalizedMetadata.displayName != null &&
        normalizedMetadata.displayName!.isNotEmpty) {
      translatedDisplayName = _translationService.getTranslation(
            currentParamName,
            normalizedMetadata.displayName!,
            locale,
            isDisplayName: true,
          ) ??
          normalizedMetadata.displayName;
    }

    // 翻译description
    String? translatedDescription;
    if (normalizedMetadata.description != null &&
        normalizedMetadata.description!.isNotEmpty) {
      translatedDescription = _translationService.getTranslation(
            currentParamName,
            normalizedMetadata.description!,
            locale,
            isDisplayName: false,
          ) ??
          normalizedMetadata.description;
    }

    // 翻译unit
    String? translatedUnit;
    if (normalizedMetadata.unit != null &&
        normalizedMetadata.unit!.isNotEmpty) {
      translatedUnit = _translationService.getUnitTranslation(
              normalizedMetadata.unit!, locale) ??
          normalizedMetadata.unit;
    }

    // 翻译group
    String? translatedGroup;
    if (normalizedMetadata.group != null &&
        normalizedMetadata.group!.isNotEmpty) {
      translatedGroup = _translationService.getGroupTranslation(
              normalizedMetadata.group!, locale) ??
          normalizedMetadata.group;
    }

    // 翻译user
    String? translatedUser;
    if (normalizedMetadata.user != null &&
        normalizedMetadata.user!.isNotEmpty) {
      translatedUser = _translationService.getUserLevelTranslation(
              normalizedMetadata.user!, locale) ??
          normalizedMetadata.user;
    }

    // 翻译enumValues
    Map<int, String>? translatedEnumValues;
    if (normalizedMetadata.enumValues != null &&
        normalizedMetadata.enumValues!.isNotEmpty) {
      translatedEnumValues = {};
      normalizedMetadata.enumValues!.forEach((code, englishText) {
        final translationParamName = _isRcOptionParam(currentParamName)
            ? 'RC1_OPTION'
            : currentParamName;
        // 使用 getOptionValueTranslation 从 _OPTION_VALUES 中获取翻译
        final translated = _translationService.getOptionValueTranslation(
          translationParamName,
          code.toString(),
          locale,
        );
        // 如果找到翻译，使用翻译；否则使用英文原文
        translatedEnumValues![code] = translated ?? englishText;
      });
    }

    // 翻译bitmaskOptions
    List<BitmaskOption>? translatedBitmaskOptions;
    if (normalizedMetadata.bitmaskOptions != null &&
        normalizedMetadata.bitmaskOptions!.isNotEmpty) {
      translatedBitmaskOptions = [];
      for (final option in normalizedMetadata.bitmaskOptions!) {
        // 尝试翻译位掩码选项描述
        final translatedDesc = _translationService.getBitmaskOptionTranslation(
              currentParamName,
              option.bit,
              option.description,
              locale,
            ) ??
            option.description;

        translatedBitmaskOptions.add(BitmaskOption(
          bit: option.bit,
          description: translatedDesc,
        ));
      }
    }

    // 如果有任何翻译，返回新的元数据；否则返回原始元数据
    if (translatedDisplayName != null ||
        translatedDescription != null ||
        translatedUnit != null ||
        translatedGroup != null ||
        translatedUser != null ||
        translatedEnumValues != null ||
        translatedBitmaskOptions != null) {
      return ParameterMetadata(
        displayName: translatedDisplayName ?? normalizedMetadata.displayName,
        description: translatedDescription ?? normalizedMetadata.description,
        unit: translatedUnit ?? normalizedMetadata.unit,
        min: normalizedMetadata.min,
        max: normalizedMetadata.max,
        defaultValue: normalizedMetadata.defaultValue,
        enumValues: translatedEnumValues ?? normalizedMetadata.enumValues,
        bitmaskOptions:
            translatedBitmaskOptions ?? normalizedMetadata.bitmaskOptions,
        group: translatedGroup ?? normalizedMetadata.group,
        path: normalizedMetadata.path,
        user: translatedUser ?? normalizedMetadata.user,
        rebootRequired: normalizedMetadata.rebootRequired,
      );
    }

    return normalizedMetadata;
  }

  /// 补齐部分已知位掩码参数在某些元数据源中的缺失 bit 选项
  /// 目的：保证 UI 里能完整展示（例如 ArduPilot 的 OSD_OPTIONS bit 5~7）。
  ParameterMetadata _supplementKnownBitmaskOptions(
      ParameterMetadata metadata, String paramName) {
    if (paramName != 'OSD_OPTIONS') {
      return metadata;
    }

    // ArduPilot OSD_OPTIONS（参考官方 pdef / MP 元数据）
    const known = <int, String>{
      0: 'UseDecimalPack',
      1: 'InvertedWindArrow',
      2: 'InvertedAHRoll',
      3: 'Convert feet to miles at 5280ft instead of 10000ft',
      4: 'DisableCrosshair',
      5: 'TranslateArrows',
      6: 'AviationStyleAH',
      7: 'Prefix LQ with RF Mode',
    };

    final existing = metadata.bitmaskOptions ?? const <BitmaskOption>[];
    if (existing.isEmpty) {
      // 如果完全缺失，避免强行改变控件类型（UI 可能还会按普通输入框处理）。
      // 这里不自动补全，防止误判；仅在部分缺失时补齐。
      return metadata;
    }

    final existingBits = existing.map((e) => e.bit).toSet();
    final missingEntries =
        known.entries.where((e) => !existingBits.contains(e.key)).toList();
    if (missingEntries.isEmpty) {
      return metadata;
    }

    final merged = <BitmaskOption>[
      ...existing,
      ...missingEntries
          .map((e) => BitmaskOption(bit: e.key, description: e.value)),
    ]..sort((a, b) => a.bit.compareTo(b.bit));

    return ParameterMetadata(
      displayName: metadata.displayName,
      description: metadata.description,
      unit: metadata.unit,
      min: metadata.min,
      max: metadata.max,
      defaultValue: metadata.defaultValue,
      enumValues: metadata.enumValues,
      bitmaskOptions: merged,
      group: metadata.group,
      path: metadata.path,
      user: metadata.user,
      rebootRequired: metadata.rebootRequired,
      copyValuesFrom: metadata.copyValuesFrom,
    );
  }

  /// 获取 SERVO FUNCTION 的完整枚举值定义（与通道设置界面保持一致）
  /// 获取SERVO FUNCTION枚举值
  /// 优先从XML元数据中读取，确保与MP地面站一致
  /// 如果元数据不可用，则使用硬编码列表作为后备
  /// 获取 SERVO FUNCTION 的枚举值（英文版本，用于翻译）
  /// 注意：此方法返回英文版本，调用者需要自己Apply翻译
  Map<int, String> _getServoFunctionEnumValues({int? mavType, Locale? locale}) {
    // 直接从XML解析器获取SERVO1_FUNCTION的枚举值（避免循环调用getParameterMetadata）
    ParameterMetadata? xmlMetadata;

    // 如果提供了mavType且使用MP格式，优先从对应固件类型中查找
    if (mavType != null && _xmlParser.isMpFormat) {
      final vehicleType = _mavTypeToVehicleType(mavType);
      if (vehicleType != null) {
        xmlMetadata = _xmlParser.getParameterMetadataByVehicleType(
            'SERVO1_FUNCTION', vehicleType);
      }
    }

    // 如果上面没找到，使用通用查询
    xmlMetadata ??= _xmlParser.getParameterMetadata('SERVO1_FUNCTION');

    Map<int, String> result = {};
    if (xmlMetadata?.enumValues != null &&
        xmlMetadata!.enumValues!.isNotEmpty) {
      result = Map<int, String>.from(xmlMetadata.enumValues!);
    }

    // getParameterMetadata 在 MP 格式下按缓存顺序返回「第一个机型」的 SERVO1_FUNCTION。
    // 未收到 HEARTBEAT（mavType=0）时常落到 ArduCopter2，其枚举不含 26=GroundSteering、70=Throttle 等车类项。
    // Rover/船已能命中 ArduRover 时下面 merge 多为 putIfAbsent 空操作；mavType 未知时再并入 ArduRover 子集。
    const int mavTypeRover = 5;
    const int mavTypeGroundRover = 10;
    const int mavTypeSurfaceBoat = 11;
    final roverMav = mavType == mavTypeRover ||
        mavType == mavTypeGroundRover ||
        mavType == mavTypeSurfaceBoat;
    final needRoverServoMerge = mavType == null || mavType == 0 || roverMav;
    if (_xmlParser.isMpFormat && needRoverServoMerge) {
      final roverMeta = _xmlParser.getParameterMetadataByVehicleType(
          'SERVO1_FUNCTION', 'ArduRover');
      final roverEnums = roverMeta?.enumValues;
      if (roverEnums != null && roverEnums.isNotEmpty) {
        for (final e in roverEnums.entries) {
          result.putIfAbsent(e.key, () => e.value);
        }
      }
    }

    if (result.isNotEmpty) {
      return result;
    }

    // 后备：仅当XML元数据完全不可用时，才使用硬编码列表（不应发生，如果XML文件正确加载）
    // 注意：硬编码列表使用英文版本，调用者需要Apply翻译
    // 不再在此处 print，避免频繁打印导致日志刷屏和界面卡顿

    // 硬编码列表（英文版本，需要调用者Apply翻译）
    final enumValues = <int, String>{
      -1: 'GPIO',
      0: 'Disabled',
      1: 'RCPassThru',
      2: 'Flap',
      3: 'Flap_auto',
      4: 'Aileron',
      6: 'MountPan',
      7: 'MountTilt',
      8: 'MountRoll',
      9: 'MountOpen',
      10: 'CameraTrigger',
      12: 'Mount2Pan',
      13: 'Mount2Tilt',
      14: 'Mount2Roll',
      15: 'Mount2Open',
      16: 'DifferentialSpoilerLeft1',
      17: 'DifferentialSpoilerRight1',
      19: 'Elevator',
      21: 'Rudder',
      22: 'SprayerPump',
      23: 'SprayerSpinner',
      24: 'FlaperonLeft',
      25: 'FlaperonRight',
      26: 'GroundSteering',
      27: 'Parachute',
      28: 'Gripper',
      29: 'LandingGear',
      30: 'EngineRunEnable',
      31: 'HeliRSC',
      32: 'HeliTailRSC',
      // 电机功能（33-40对应Motor1-Motor8）
      for (int i = 33; i <= 40; i++) i: 'Motor${i - 32}',
      41: 'MotorTilt',
      // RC输入功能（51-66对应RCIN1-RCIN16）
      for (int i = 51; i <= 66; i++) i: 'RCIN${i - 50}',
      67: 'Ignition',
      68: 'Choke',
      69: 'Starter',
      70: 'Throttle',
      71: 'TrackerYaw',
      72: 'TrackerPitch',
      73: 'ThrottleLeft',
      74: 'ThrottleRight',
      75: 'TiltMotorFrontLeft',
      76: 'TiltMotorFrontRight',
      77: 'ElevonLeft',
      78: 'ElevonRight',
      79: 'VTailLeft',
      80: 'VTailRight',
      81: 'BoostThrottle',
      // 电机功能（82-85对应Motor9-Motor12）
      for (int i = 82; i <= 85; i++) i: 'Motor${i - 32}',
      86: 'DifferentialSpoilerLeft2',
      87: 'DifferentialSpoilerRight2',
      88: 'Winch',
      89: 'Main Sail',
      90: 'CameraISO',
      91: 'CameraAperture',
      92: 'CameraFocus',
      93: 'CameraShutterSpeed',
      // 脚本功能（94-109对应Script1-Script16）
      for (int i = 94; i <= 109; i++) i: 'Script${i - 93}',
      // NeoPixel功能（120-123对应NeoPixel1-NeoPixel4）
      for (int i = 120; i <= 123; i++) i: 'NeoPixel${i - 119}',
      124: 'RateRoll',
      125: 'RatePitch',
      126: 'RateThrust',
      127: 'RateYaw',
      128: 'Wing Sail Elevator',
      129: 'ProfiLED 1',
      130: 'ProfiLED 2',
      131: 'ProfiLED 3',
      132: 'ProfiLED Clock',
      133: 'Winch Clutch',
      134: 'SERVOn_MIN',
      135: 'SERVOn_TRIM',
      136: 'SERVOn_MAX',
      138: 'Alarm',
      139: 'Alarm Inverted',
    };

    // 注意：电机功能（33-40）、RC输入功能（51-66）、脚本功能（94-109）、电机功能（82-85）、NeoPixel功能（120-123）已在Map字面量中使用for循环添加，不需要再次添加

    return enumValues;
  }

  /// 从描述文本中解析枚举值
  /// 支持格式：0=None, 1=MAVLink1, 2=MAVLink2 或 0:None, 1:MAVLink1
  Map<int, String>? _parseEnumFromDescription(String description) {
    if (description.isEmpty) return null;

    // 匹配模式：数字=描述 或 数字:描述
    final pattern = RegExp(r'(\d+)\s*[=:]\s*([^,，]+)');
    final matches = pattern.allMatches(description);

    if (matches.isEmpty) return null;

    final enumValues = <int, String>{};
    for (final match in matches) {
      final codeStr = match.group(1);
      final desc = match.group(2)?.trim();

      if (codeStr != null && desc != null && desc.isNotEmpty) {
        final code = int.tryParse(codeStr);
        if (code != null) {
          enumValues[code] = desc;
        }
      }
    }

    return enumValues.isNotEmpty ? enumValues : null;
  }

  /// 获取参数分组信息（用于参数分类显示）
  /// 返回所有参数的分组信息
  Map<String, List<String>> getParameterGroups({int? mavType}) {
    final groups = <String, List<String>>{};

    if (_xmlParser.isMpFormat && mavType != null) {
      final vehicleType = _mavTypeToVehicleType(mavType);
      if (vehicleType != null) {
        final vehicleParams = _xmlParser.getVehicleTypeMetadata(vehicleType);
        if (vehicleParams != null) {
          vehicleParams.forEach((paramName, metadata) {
            final group = metadata.group ?? AppText.ui('其他');
            if (!groups.containsKey(group)) {
              groups[group] = [];
            }
            groups[group]!.add(paramName);
          });
        }
      }
    } else {
      // 标准格式或向后兼容
      final allParams = _xmlParser.getAllParameterNames();
      for (final paramName in allParams) {
        final metadata = _xmlParser.getParameterMetadata(paramName);
        if (metadata != null) {
          final group = metadata.group ?? AppText.ui('其他');
          if (!groups.containsKey(group)) {
            groups[group] = [];
          }
          groups[group]!.add(paramName);
        }
      }
    }

    return groups;
  }
}
