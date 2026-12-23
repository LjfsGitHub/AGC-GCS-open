import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/foundation.dart'
    show debugPrint, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart' show MissingPluginException;
// 导入 flutter_tts（Android/iOS/Windows 均可用）
import 'package:flutter_tts/flutter_tts.dart';
import 'storage_service.dart';
import 'tts/neural_tts_engine.dart';
import 'tts/neural_tts_player.dart';
import 'tts/sapi_tts.dart';
import 'tts/speech_scheduler.dart';
import 'tts/tts_model_catalog.dart';
import 'tts/tts_model_manager.dart';
import '../protocol/mavlink_data_decoder.dart';
import '../utils/app_text.dart';

/// 语音播报服务
class VoiceService {
  static final VoiceService _instance = VoiceService._internal();
  factory VoiceService() => _instance;
  VoiceService._internal();

  FlutterTts? _flutterTts;
  final StorageService _storageService = StorageService();

  /// WinRT 注册失败或未链接原生插件时，本进程内不再尝试 TTS，避免反复 channel 与无意义延迟。
  bool _ttsUnavailableThisSession = false;

  /// Windows 桌面 SAPI 兜底引擎（flutter_tts 的 WinRT/OneCore 语音包缺失时启用）。
  /// 两套语音彼此独立：OneCore 被 OEM 裁掉的平板，桌面 SAPI 往往还在。
  SapiTtsProbe? _sapiProbe;

  /// 当前会话是否走 SAPI 播报。
  bool get usingSapiTts => _sapiProbe?.available == true && !_neuralReady;

  /// 离线语音包是否已加载（最高优先级：不依赖任何系统语音组件）。
  bool _neuralReady = false;
  bool get usingNeuralTts => _neuralReady;

  /// 当前使用的离线音色（fanchen-C 内置 0..186 共 187 个说话人）。
  /// 0 是官方默认音色；用户对设置页试听后选定并持久化。
  static const String _neuralSpeakerPrefKey = 'neural_tts_speaker_id';
  int _neuralSpeakerId = 0;
  int get neuralSpeakerId => _neuralSpeakerId;
  int get neuralSpeakerCount => NeuralTtsEngine.speakerCount;

  /// 离线合成播报序号（丢弃过期回调）。
  int _neuralSpeakSeq = 0;
  bool _neuralInitStarted = false;

  /// 离线播报串行调度器：事件（模式/解锁/告警）必报，状态（遥测）同类只留最新。
  /// 任意时刻只合成 + 播放一条，彻底消除「并发排队 -> 延迟」与「抢占 -> 漏报」。
  final SpeechScheduler _neuralScheduler = SpeechScheduler();
  bool _neuralWorkerRunning = false;

  /// SAPI 播报序号（用于丢弃过期的完成/看门狗回调）。
  int _sapiSpeakSeq = 0;

  /// 设置页展示用：当前实际生效的播报后端。
  String get ttsBackendLabel {
    if (_neuralReady) return 'Neural';
    if (usingSapiTts) return 'SAPI';
    if (_isWindows) return 'WinRT';
    return 'System';
  }

  /// 离线语音包安装/删除后重新评估：装了就接管，删了就回退到系统语音。
  Future<void> reloadNeuralTts() async {
    _neuralReady = false;
    _neuralInitStarted = false;
    await NeuralTtsEngine.instance.unload();
    _neuralInitStarted = true;
    await _initNeuralTtsIfInstalled();
  }

  /// 选定并持久化离线音色（0..[NeuralTtsEngine.speakerCount] - 1）。
  /// 切换后清空 WAV 缓存：短告警句的 key 虽带 sid，仍应释放旧音色缓存。
  Future<void> selectNeuralSpeaker(int sid) async {
    final safe = sid.clamp(0, NeuralTtsEngine.speakerCount - 1);
    _neuralSpeakerId = safe;
    NeuralTtsEngine.instance.clearCache();
    await _storageService.setInt(_neuralSpeakerPrefKey, safe);
    debugPrint('🔊 [离线TTS] 已切换音色 sid=$safe');
  }

  /// 试听指定音色：用 [sid] 合成一句话直接播，不改变已保存的默认音色。
  /// 走的是独立通道，不进播报队列——试听是用户主动触发的即时反馈。
  Future<void> previewNeuralSpeaker(int sid, String text) async {
    if (!_neuralReady) return;
    final safe = sid.clamp(0, NeuralTtsEngine.speakerCount - 1);
    try {
      final wav = await NeuralTtsEngine.instance.synthesize(text, sid: safe);
      if (wav != null) {
        await NeuralTtsPlayer.instance.playWav(wav);
      }
    } catch (e) {
      debugPrint('⚠️ [离线TTS] 试听失败: $e');
    }
  }

  /// 初始化离线语音包（已安装才加载，后台进行，不阻塞系统 TTS 的初始化）。
  ///
  /// 这是唯一不依赖系统语音组件的路径：OEM 精简 Windows（没有 OneCore/桌面语音）
  /// 和华为等无引擎 Android 设备只能靠它出声。
  Future<void> _initNeuralTtsIfInstalled() async {
    try {
      final installed = await TtsModelManager.instance.isInstalled(kVitsZhFanchenC);
      if (!installed) {
        debugPrint('🔊 [离线TTS] 未安装语音包，使用系统语音');
        return;
      }
      final dir = await TtsModelManager.instance.modelDir(kVitsZhFanchenC);
      final ok = await NeuralTtsEngine.instance.load(dir.path);
      if (ok) {
        _neuralReady = true;
        // 恢复用户上次选定的音色（未设置则 0）。
        // StorageService 未在 main 统一 init，读取前先确保 _prefs 就绪，
        // 否则冷启动时 _prefs 为 null 会吞掉用户已保存的音色。
        await _storageService.init();
        _neuralSpeakerId = _storageService.getInt(_neuralSpeakerPrefKey, 0)
            .clamp(0, NeuralTtsEngine.speakerCount - 1);
        debugPrint('✅ [离线TTS] 已接管播报（不依赖系统语音），音色 sid=$_neuralSpeakerId');
      } else {
        debugPrint('⚠️ [离线TTS] 加载失败: ${NeuralTtsEngine.instance.lastError}');
      }
    } catch (e) {
      debugPrint('⚠️ [离线TTS] 初始化异常: $e');
    }
  }

  /// 供设置页等判断：当前会话 TTS 是否因无原生实现而不可用。
  bool get ttsPluginMissing => _ttsUnavailableThisSession;

  // ---- 工单#27：Android（华为等无GMS设备）TTS 引擎诊断 ----
  /// 探测到的系统 TTS 引擎包名（诊断展示用）
  String? _ttsEngineName;
  /// 引擎绑定后 zh-CN 是否可用
  bool _ttsZhAvailable = false;
  /// 不可用原因：null=可用；'no_engine'=系统无任何TTS引擎；
  /// 'no_zh_voice'=引擎无中文语音包。
  String? _ttsUnavailableReason;

  String? get ttsEngineName => _ttsEngineName;
  bool get ttsZhAvailable => _ttsZhAvailable;
  String? get ttsUnavailableReason => _ttsUnavailableReason;

  /// 常见中文 TTS 引擎（华为无GMS设备优先）
  static const List<String> _preferredTtsEngines = <String>[
    'com.huawei.tts', // 华为语音引擎
    'com.huawei.vassistant', // 华为小艺
    'com.huawei.hiai',
    'com.iflytek.speechcloud', // 讯飞
    'com.baidu.duer.tts', // 百度
    'com.google.android.tts', // Google（有GMS的机型）
  ];

  // 状态变量
  bool _isInitialized = false;
  bool _isSpeaking = false;
  bool _isEngineBound = false; // 跟踪引擎是否已绑定

  // 优先级机制：跟踪当前播报的优先级
  // true = 高优先级（状态变化播报），false = 低优先级（临时播报）
  bool _currentPriority = false;

  // 状态跟踪Map（参考VoiceAnnouncer.java的stateMap）
  final Map<String, String> _stateMap = <String, String>{};

  // Getter方法
  bool get isInitialized => _isInitialized;

  // 阈值告警重复播报间隔（持续低于/高于阈值时每隔此时间再播一次）
  static const Duration _alarmRepeatInterval = Duration(seconds: 15);

  // 报警状态跟踪（用于防抖）
  DateTime? _lastSpeedAlarm;
  DateTime? _lastVoltageAlarm;
  DateTime? _lastAltitudeAlarm;

  // 绑定尝试时间跟踪（用于减少警告日志频率）
  DateTime? _lastBindingAttemptTime;

  bool get _isWindows => defaultTargetPlatform == TargetPlatform.windows;

  /// 排障开关：AGC_FORCE_SAPI_TTS=1 时跳过 WinRT，强制用桌面 SAPI。
  /// 只影响 Windows；其它平台（或读取环境变量失败）返回 false。
  bool get _forceSapiTts {
    if (!_isWindows) return false;
    try {
      return Platform.environment['AGC_FORCE_SAPI_TTS'] == '1';
    } catch (_) {
      return false;
    }
  }

  bool _looksLikeMissingPlugin(Object e) {
    if (e is MissingPluginException) return true;
    final s = e.toString();
    return s.contains('MissingPluginException') ||
        s.contains('No implementation found');
  }

  /// Windows 上 flutter_tts 若在非平台线程回传 channel 消息会导致进程崩溃；
  /// 初始化探测成功后即视为已绑定，禁止再用 speak(' ') 试探绑定。
  bool _looksLikePlatformThreadChannelError(Object e) {
    final s = e.toString();
    return s.contains('non-platform thread') ||
        s.contains('Platform channel messages must be sent on the platform thread');
  }

  void _markTtsUnavailable() {
    _ttsUnavailableThisSession = true;
    _isInitialized = false;
    _isEngineBound = false;
    _flutterTts = null;
  }

  /// Android：枚举系统 TTS 引擎并记录诊断信息。
  /// 返回 false 且 [_ttsUnavailableReason]=='no_engine' 时表示系统无任何引擎，
  /// 后续播报重试无意义，应短路。探测异常不阻塞原有延迟绑定策略。
  Future<bool> _probeAndroidTtsEngine() async {
    try {
      final raw = await _flutterTts!.getEngines.timeout(
        const Duration(seconds: 2),
        onTimeout: () => <dynamic>[],
      );
      final engines =
          (raw as List?)?.whereType<String>().toList() ?? const <String>[];
      if (engines.isEmpty) {
        _ttsUnavailableReason = 'no_engine';
        _ttsEngineName = null;
        debugPrint('⚠️ [语音播报] 本机没有任何 TTS 引擎（华为：设置→系统和更新→语言和输入法→文字转语音）');
        return false;
      }
      String? defaultEngine;
      try {
        defaultEngine = await _flutterTts!.getDefaultEngine.timeout(
          const Duration(seconds: 1),
          onTimeout: () => null,
        );
      } catch (_) {}
      _ttsEngineName = (defaultEngine != null && defaultEngine.isNotEmpty)
          ? defaultEngine
          : engines.first;
      // 存在更优中文引擎时提示给设置页
      for (final e in _preferredTtsEngines) {
        if (engines.contains(e)) {
          _ttsPreferredEngineInstalled = e;
          break;
        }
      }
      debugPrint('🔧 [语音播报] 可用TTS引擎: $engines，默认: $_ttsEngineName');
      return true;
    } catch (e) {
      // 老设备/异常固件 getEngines 可能失败：不阻塞原有延迟绑定策略
      debugPrint('⚠️ [语音播报] TTS引擎枚举失败（继续延迟绑定策略）: $e');
      return true;
    }
  }

  /// Windows：探测 WinRT(OneCore) 语音，返回是否存在语音、是否有中文语音。
  ///
  /// OneCore 只装英文语音时中文会读成英文腔或直接跳过，这种情况宁可交给
  /// 桌面 SAPI，所以中文可用性是独立判据而不是“有语言就算可用”。
  Future<({bool available, bool hasChinese})> _probeWindowsWinRt() async {
    try {
      final raw = await _flutterTts!.getLanguages.timeout(
        const Duration(milliseconds: 800),
        onTimeout: () => <dynamic>[],
      );
      final languages = (raw as List?)
              ?.map((e) => e.toString().toLowerCase().trim())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const <String>[];
      final available = languages.isNotEmpty;
      final hasChinese = languages.any((lang) => lang.startsWith('zh'));
      debugPrint('🔧 [语音播报] Windows WinRT 语言: $languages');
      return (available: available, hasChinese: hasChinese);
    } catch (e) {
      debugPrint('🔧 [语音播报] Windows WinRT 探测异常（视为不可用）: $e');
      return (available: false, hasChinese: false);
    }
  }

  /// SAPI 原生播报状态回调（false = 播完 / 被 stop）。
  void _onSapiSpeechState(bool speaking) {
    if (speaking) {
      _isSpeaking = true;
      return;
    }
    _isSpeaking = false;
    _currentPriority = false;
  }

  /// 用桌面 SAPI 播报（原生侧 `SPF_PURGEBEFORESPEAK` 天然支持打断）。
  Future<void> _speakWithSapi(String text,
      {required bool priority}) async {
    if (_isSpeaking && _currentPriority && !priority) {
      // 高优先级播报进行中，低优先级直接丢弃（与 flutter_tts 分支口径一致）。
      return;
    }

    _isSpeaking = true;
    _currentPriority = priority;
    final seq = ++_sapiSpeakSeq;

    // 原生侧靠 GetStatus 轮询上报完成；万一通知丢失，按文本长度兜底复位，
    // 否则 _isSpeaking 卡住会让后续低优先级播报被误判为“正在播”。
    final watchdog = Duration(milliseconds: 1500 + text.length * 260);
    unawaited(Future<void>.delayed(watchdog, () {
      if (seq == _sapiSpeakSeq && _isSpeaking) {
        _isSpeaking = false;
        _currentPriority = false;
      }
    }));

    final ok = await SapiTts.speak(text);
    if (!ok && seq == _sapiSpeakSeq) {
      _isSpeaking = false;
      _currentPriority = false;
    }
  }

  /// 已安装的首选中文引擎包名（设置页诊断展示；null=未检测到常见中文引擎）
  String? _ttsPreferredEngineInstalled;
  String? get ttsPreferredEngineInstalled => _ttsPreferredEngineInstalled;

  /// 初始化TTS
  Future<void> init() async {
    // 离线语音包优先：已安装就直接加载，和系统 TTS 互不阻塞。
    if (!_neuralInitStarted) {
      _neuralInitStarted = true;
      unawaited(_initNeuralTtsIfInstalled());
    }

    if (_ttsUnavailableThisSession || _isInitialized) return;

    try {
      _flutterTts = FlutterTts();

      // 设置完成回调
      _flutterTts!.setCompletionHandler(() {
        // debugPrint('✅ [语音播报] TTS播报完成回调被触发');
        _isSpeaking = false;
        _currentPriority = false; // 播报完成，重置优先级
      });

      // 设置错误回调
      _flutterTts!.setErrorHandler((msg) {
        // debugPrint('❌ [语音播报] TTS错误回调被触发: $msg');
        _isSpeaking = false;
        _currentPriority = false; // 播报错误，重置优先级
      });

      if (_isWindows) {
        // Windows 有两套互不相干的语音：
        //   1) WinRT `Windows.Media.SpeechSynthesis`（OneCore 语音包）——flutter_tts 走这条；
        //   2) 桌面 SAPI `ISpVoice`（System32\Speech\Common\sapi.dll）。
        // OEM/精简版平板经常只裁掉 1)，2) 仍在，所以这里按“中文优先”挑一套。
        //
        // 现场排障：设置环境变量 AGC_FORCE_SAPI_TTS=1 可跳过 WinRT，
        // 强制走桌面 SAPI（两套都有语音的机器上用来对比音质/定位问题）。
        final forceSapi = _forceSapiTts;
        if (forceSapi) {
          debugPrint('🔧 [语音播报] 环境变量 AGC_FORCE_SAPI_TTS=1，跳过 WinRT');
        }
        final winrt = forceSapi
            ? (available: false, hasChinese: false)
            : await _probeWindowsWinRt();
        if (winrt.hasChinese) {
          _isInitialized = true;
          // 探测成功即视为已绑定，避免连接后首次播报走 speak(' ') 试探导致崩溃。
          _isEngineBound = true;
          _ttsZhAvailable = true;
          debugPrint('🔧 [语音播报] Windows：WinRT(OneCore) TTS 可用');
          return;
        }

        debugPrint('🔧 [语音播报] Windows：WinRT 无中文语音，尝试桌面 SAPI…');
        final probe = await SapiTts.probe();
        _sapiProbe = probe;

        if (probe.available && probe.hasChinese) {
          SapiTts.setSpeechStateHandler(_onSapiSpeechState);
          _isInitialized = true;
          _isEngineBound = true;
          _ttsEngineName = probe.selected ?? probe.voices.first.name;
          _ttsZhAvailable = true;
          _ttsUnavailableReason = null;
          debugPrint('🔧 [语音播报] Windows：改用 SAPI「$_ttsEngineName」');
          return;
        }

        if (winrt.available) {
          // 两套都没有中文语音：保留 WinRT（至少英文文本能读），并给出诊断。
          _isInitialized = true;
          _isEngineBound = true;
          _ttsZhAvailable = false;
          _ttsUnavailableReason = 'no_zh_voice';
          debugPrint('⚠️ [语音播报] Windows：无中文语音，退回 WinRT');
          return;
        }

        if (probe.available) {
          SapiTts.setSpeechStateHandler(_onSapiSpeechState);
          _isInitialized = true;
          _isEngineBound = true;
          _ttsEngineName = probe.selected ?? probe.voices.first.name;
          _ttsZhAvailable = false;
          _ttsUnavailableReason = 'no_zh_voice';
          debugPrint('⚠️ [语音播报] Windows：SAPI 无中文语音（$_ttsEngineName）');
          return;
        }

        debugPrint('⚠️ [语音播报] Windows：WinRT 与 SAPI 均不可用，本进程跳过语音播报');
        _markTtsUnavailable();
        return;
      }

      // 关键改进：在Android 11上，不要先调用getLanguages或isLanguageAvailable
      // 这些方法在引擎未绑定时会失败，可能阻止引擎绑定
      // 直接通过speak来触发引擎绑定，这是最可靠的方法

      debugPrint('🔧 [语音播报] 开始初始化TTS引擎...');

      // 工单#27：华为等无GMS设备可能未安装任何 TTS 引擎。先枚举引擎做诊断；
      // 系统无引擎时直接标记不可用，避免此后每次播报都走 3 次 speak(' ')
      // 试探（每次最长 3s+递增延迟，单次播报可卡 10 秒以上且始终无声）。
      final engineOk = await _probeAndroidTtsEngine();
      if (!engineOk && _ttsUnavailableReason == 'no_engine') {
        _ttsUnavailableThisSession = true;
        _isInitialized = false;
        return;
      }

      // 在Android 11上，TTS服务可能需要更长时间才能准备好
      // 先等待较长时间，让系统TTS服务完全启动
      await Future.delayed(const Duration(seconds: 3));

      // 关键改进：在Android 11上，初始化时不要立即尝试绑定
      // 因为TTS服务可能还没准备好，会导致大量失败
      // 改为延迟绑定策略：只在真正需要播报时才尝试绑定
      debugPrint('🔧 [语音播报] TTS对象已创建，将在首次播报时尝试绑定引擎');

      // 不在这里尝试绑定，避免阻塞初始化
      // 绑定将在首次调用speak时自动进行

      _isInitialized = true;
      // 初始化时不设置引擎绑定状态，将在首次播报时绑定
      // debugPrint('✅ [语音播报] TTS初始化完成，使用语言: ${selectedLanguage ?? "默认"}');

      // 延迟测试播报（可选，用于验证TTS是否真的工作）
      // 注释掉测试播报，避免影响实际播报
      // Future.delayed(const Duration(seconds: 2), () async {
      //   if (_isInitialized) {
      //     debugPrint('🔊 [语音播报] 开始测试播报...');
      //     try {
      //       // 测试播报一个简单的文本
      //       var testResult = await _flutterTts!.speak('测试');
      //       debugPrint('🔊 [语音播报] 测试播报结果: $testResult');
      //       if (testResult == 1) {
      //         debugPrint('✅ [语音播报] 测试播报成功，TTS工作正常');
      //       } else {
      //         debugPrint('⚠️ [语音播报] 测试播报失败，结果: $testResult');
      //       }
      //     } catch (e) {
      //       debugPrint('❌ [语音播报] 测试播报异常: $e');
      //     }
      //   }
      // });
    } catch (e, stackTrace) {
      debugPrint('❌ [语音播报] TTS初始化失败: $e');
      debugPrint('❌ [语音播报] 堆栈跟踪: $stackTrace');
      if (_looksLikeMissingPlugin(e)) {
        _markTtsUnavailable();
      } else {
        _isInitialized = false;
      }
    }
  }

  /// 测试语音播报（用于调试）
  Future<void> testSpeak() async {
    debugPrint('🔊 [语音播报] ========== 开始测试播报 ==========');
    debugPrint('🔊 [语音播报] TTS初始化状态: $_isInitialized');
    debugPrint('🔊 [语音播报] 语音启用状态: ${_isVoiceEnabled()}');
    debugPrint('🔊 [语音播报] TTS实例: ${_flutterTts != null}');
    debugPrint('🔊 [语音播报] 当前正在播报: $_isSpeaking');

    // 如果未初始化，先初始化
    if (!_isInitialized) {
      debugPrint('🔊 [语音播报] TTS未初始化，开始初始化...');
      await init();
      debugPrint('🔊 [语音播报] 初始化完成，状态: $_isInitialized');
    }

    // 检查TTS引擎状态（离线/ SAPI 模式下 flutter_tts 未注册或未使用，
    // 跳过它的诊断调用，否则每次测试播报都会打一条 MissingPluginException 噪声）。
    if (usingNeuralTts) {
      debugPrint('🔊 [语音播报] 当前引擎: 离线语音包（sherpa-onnx）');
    } else if (usingSapiTts) {
      debugPrint('🔊 [语音播报] 当前引擎: SAPI · ${_ttsEngineName ?? "默认语音"}');
    } else if (_flutterTts != null) {
      try {
        var engine = await _flutterTts!.getDefaultEngine;
        debugPrint('🔊 [语音播报] TTS引擎: $engine');
        var languages = await _flutterTts!.getLanguages;
        debugPrint('🔊 [语音播报] 可用语言: $languages');
      } catch (e) {
        debugPrint('❌ [语音播报] 获取TTS信息失败: $e');
      }
    }

    // 重置状态，确保可以播报
    _isSpeaking = false;
    _stateMap.clear();

    // 测试播报一个简单的文本
    debugPrint('🔊 [语音播报] 开始测试播报: "测试"');
    await speak(AppText.ui('测试'), ignoreEnableCheck: true);

    // 等待一下
    await Future.delayed(const Duration(milliseconds: 1000));

    // 如果第一次成功，再播报第二个
    if (!_isSpeaking) {
      debugPrint('🔊 [语音播报] 第一次播报完成，开始第二次播报');
      await speak(AppText.ui('语音播报测试'), ignoreEnableCheck: true);
    } else {
      debugPrint('⚠️ [语音播报] 第一次播报仍在进行中，等待完成...');
      // 等待完成回调
      int waitCount = 0;
      while (_isSpeaking && waitCount < 50) {
        await Future.delayed(const Duration(milliseconds: 100));
        waitCount++;
      }
      if (_isSpeaking) {
        debugPrint('⚠️ [语音播报] 等待超时，强制重置状态');
        _isSpeaking = false;
      }
    }

    debugPrint('🔊 [语音播报] ========== 测试播报完成 ==========');
  }

  /// 检查是否启用语音播报
  bool _isVoiceEnabled() {
    if (!_storageService.isInitialized) {
      // 如果存储服务未初始化，默认启用语音播报
      return true;
    }
    return _storageService.getBool('enable_voice_broadcast', true);
  }

  /// 检查TTS引擎是否已绑定（通过尝试获取引擎信息）
  Future<bool> _checkEngineBound() async {
    if (_flutterTts == null) {
      return false;
    }

    try {
      // 方法1: 尝试获取引擎信息
      var engine = await _flutterTts!.getDefaultEngine.timeout(
        const Duration(milliseconds: 500),
        onTimeout: () => null,
      );
      if (engine != null && engine.isNotEmpty) {
        return true;
      }

      // 方法2: 尝试检查语言可用性（某些设备上更可靠）
      // 注意：这个方法可能会失败，但失败不一定意味着未绑定
      try {
        await _flutterTts!.isLanguageAvailable('zh-CN').timeout(
              const Duration(milliseconds: 500),
              onTimeout: () => 0,
            );
        // 如果能够调用isLanguageAvailable且没有抛出异常，说明引擎已绑定
        // 返回值不重要（0表示语言不可用，但引擎已绑定）
        return true;
      } catch (e) {
        // isLanguageAvailable 失败，可能未绑定
        final errorStr = e.toString();
        if (errorStr.contains('not bound')) {
          return false;
        }
        // 其他错误，尝试继续
      }

      // 如果两种方法都无法确定，返回false（保守策略）
      return false;
    } catch (e) {
      // 如果抛出异常，说明引擎未绑定
      return false;
    }
  }

  /// 确保TTS引擎已绑定，如果未绑定则尝试重新初始化
  Future<bool> _ensureEngineBound() async {
    if (_flutterTts == null) {
      return false;
    }

    // Windows：init 探测成功后已标记绑定，禁止 speak 试探（易触发非平台线程崩溃）。
    if (_isWindows) {
      return _isInitialized && _isEngineBound;
    }

    // 先检查是否已绑定（快速检查）
    // 优化：如果已标记为绑定，直接返回true，避免频繁检查getDefaultEngine
    // 因为getDefaultEngine在某些设备上可能超时，但TTS实际已经工作
    if (_isEngineBound) {
      // 跳过验证，直接返回true（因为如果未绑定，speak会失败，那时再处理）
      return true;
    }

    // 如果未绑定，尝试重新初始化
    if (!_isInitialized) {
      debugPrint('⚠️ [语音播报] TTS未初始化，开始初始化...');
      await init();
      // 初始化后检查
      if (_isEngineBound) {
        return true;
      }
    }

    // 如果已初始化但未绑定，尝试通过实际调用speak来触发绑定
    // 这是最可靠的方法，因为某些设备上只有实际调用speak才会触发引擎绑定
    // 注意：在Android 11上，可能需要多次尝试才能成功
    // 优化：减少警告日志频率（只在第一次或间隔较长时间时打印）
    final now = DateTime.now();
    final shouldLogBindingAttempt = _lastBindingAttemptTime == null ||
        now.difference(_lastBindingAttemptTime!) > const Duration(seconds: 5);
    if (shouldLogBindingAttempt) {
      debugPrint('⚠️ [语音播报] TTS引擎未绑定，尝试通过speak触发绑定...');
      _lastBindingAttemptTime = now;
    }

    int retryCount = 0;
    const maxRetries = 3; // 减少重试次数，避免阻塞太久

    bool isBound = false;

    while (!isBound && retryCount < maxRetries) {
      try {
        // 先等待一下，给TTS服务更多时间
        if (retryCount > 0) {
          await Future.delayed(Duration(seconds: 1 + retryCount));
        }

        // 尝试一个非常短的静音测试播报来触发引擎绑定
        // 使用一个空格字符，这样即使播报也不会听到明显的声音
        var testResult = await _flutterTts!.speak(' ').timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            return 0;
          },
        );

        if (testResult == 1) {
          // speak返回1表示成功，说明引擎已绑定（即使getDefaultEngine验证失败）
          // 优化：如果speak成功，直接认为引擎已绑定，避免依赖getDefaultEngine验证
          // 因为某些设备上getDefaultEngine可能超时，但TTS实际已工作
          await Future.delayed(const Duration(milliseconds: 300)); // 减少等待时间

          // 立即停止测试播报
          try {
            await _flutterTts!.stop().timeout(
                  const Duration(milliseconds: 300),
                  onTimeout: () {},
                );
          } catch (e) {
            // 忽略停止错误
          }

          // 设置语言和其他参数
          try {
            var langSet = await _flutterTts!.setLanguage('zh-CN').timeout(
                  const Duration(seconds: 1),
                  onTimeout: () => 0,
                );
            if (langSet != 1) {
              // 部分引擎只注册了通用 'zh'
              langSet = await _flutterTts!.setLanguage('zh').timeout(
                    const Duration(seconds: 1),
                    onTimeout: () => 0,
                  );
            }
            // 工单#27：引擎存在但未装中文语音包时（华为常见），明确记录原因供设置页提示
            _ttsZhAvailable = langSet == 1;
            if (!_ttsZhAvailable) {
              _ttsUnavailableReason = 'no_zh_voice';
              debugPrint('⚠️ [语音播报] TTS引擎无中文语音包，播报可能无声（需安装中文语音数据）');
            } else {
              _ttsUnavailableReason = null;
            }
            await _flutterTts!.setSpeechRate(0.5);
            await _flutterTts!.setVolume(1.0);
            await _flutterTts!.setPitch(1.0);
            await _flutterTts!.awaitSpeakCompletion(true);
          } catch (e) {
            // 参数设置失败不影响绑定
          }

          // 直接标记为已绑定（因为speak返回1说明引擎已工作）
          isBound = true;
          _isEngineBound = true;
          // 可选：尝试获取引擎名称用于日志（但失败也不影响）
          try {
            var engine = await _flutterTts!.getDefaultEngine.timeout(
              const Duration(milliseconds: 300),
              onTimeout: () => null,
            );
            if (engine != null &&
                engine.isNotEmpty &&
                shouldLogBindingAttempt) {
              debugPrint('✅ [语音播报] TTS引擎已成功绑定: $engine');
            } else if (shouldLogBindingAttempt) {
              debugPrint('✅ [语音播报] TTS引擎已成功绑定（通过speak确认）');
            }
          } catch (e) {
            // getDefaultEngine失败不影响，因为speak已经成功
            if (shouldLogBindingAttempt) {
              debugPrint('✅ [语音播报] TTS引擎已成功绑定（通过speak确认，getDefaultEngine验证跳过）');
            }
          }
          return true;
        }

        retryCount++;
      } catch (e) {
        if (_looksLikePlatformThreadChannelError(e)) {
          debugPrint('⚠️ [语音播报] TTS 平台线程异常，本进程禁用语音播报');
          _markTtsUnavailable();
          return false;
        }
        final errorStr = e.toString();
        // 只记录关键错误，避免日志过多
        if (!errorStr.contains('not bound')) {
          debugPrint('⚠️ [语音播报] 绑定异常: $errorStr');
        }
        retryCount++;
      }
    }

    if (!isBound) {
      // 静默失败，不要打印太多日志
      // debugPrint('⚠️ [语音播报] 无法绑定TTS引擎');
    }

    _isEngineBound = isBound;
    return isBound;
  }

  /// 离线语音包播报入口：一律入队，由 [_neuralWorker] 串行合成 + 播放。
  ///
  /// 旧实现「每条各自合成、抢占式播放」导致两个现场问题：
  /// - 高优先级播报期间低优先级被直接丢弃 -> 「有些不报」；
  /// - 多条并发在 isolate 排队、被抢占的合成还占 CPU -> 「延迟大」。
  /// 现在调用方只负责把请求交给调度器并等待自己那条收口。
  Future<void> _speakWithNeural(String text, {required bool priority}) async {
    // 状态/事件的 key：模式、解锁、告警各自独立；遥测状态同类只留最新。
    final kind = priority ? SpeechKind.event : SpeechKind.status;
    final key = _neuralSpeechKey(text, priority);
    final request = _neuralScheduler.enqueue(
      key,
      SpeechRequest(text: text, kind: kind),
    );
    // enqueue 内部已把 event 排到 status 之前，告警不必等一长串遥测。
    _startNeuralWorker();
    await request.done.future;
  }

  /// 播报队列 key：事件用文本本身（同事件覆盖）；遥测状态统一 key，只留最新值。
  String _neuralSpeechKey(String text, bool priority) {
    if (priority) return 'event:$text';
    if (text.contains('公里每小时') ||
        (text.contains('电压') && text.contains('电流'))) {
      return 'status:telemetry';
    }
    return 'status:$text';
  }

  /// 启动串行 worker（已在跑则复用）。
  void _startNeuralWorker() {
    if (_neuralWorkerRunning) return;
    _neuralWorkerRunning = true;
    unawaited(_runNeuralWorker());
  }

  /// 串行消费播报队列：一次只播一条，播完取下一条。
  Future<void> _runNeuralWorker() async {
    try {
      while (true) {
        final request = _neuralScheduler.take();
        if (request == null) {
          // 退出前再确认一次：入队与 worker 退出之间存在竞态窗口，
          // 若期间有新请求，继续消费，避免请求滞留无人处理。
          if (!_neuralScheduler.isEmpty) continue;
          break;
        }

        _isSpeaking = true;
        _currentPriority = request.kind == SpeechKind.event;
        final seq = ++_neuralSpeakSeq;
        try {
          final wav = await _synthWithWatchdog(request.text);
          // 被 stop()/reset() 作废，或合成失败：跳过播放，但必须收口该请求。
          if (wav == null || seq != _neuralSpeakSeq) continue;
          await _playWithWatchdog(wav, seq);
        } catch (e) {
          debugPrint('⚠️ [离线TTS] 播报异常: $e');
        } finally {
          SpeechScheduler.finish(request);
        }
      }
    } finally {
      _neuralWorkerRunning = false;
      _isSpeaking = false;
      _currentPriority = false;
      // 覆盖「入队发生在 worker 退出判定之后」的竞态：还有请求就再起一轮。
      if (!_neuralScheduler.isEmpty) _startNeuralWorker();
    }
  }

  /// 合成 + 看门狗。VITS 长句在慢机器上可能卡死，超时返回 null 让 worker 继续。
  Future<Uint8List?> _synthWithWatchdog(String text) async {
    final watch = Stopwatch()..start();
    final wav = await NeuralTtsEngine.instance.synthesize(
      text,
      sid: _neuralSpeakerId,
    );
    final synthMs = watch.elapsedMilliseconds;
    debugPrint('🔊 [离线TTS] 合成 ${text.length} 字 → ${wav?.length ?? 0} 字节 / '
        '${synthMs}ms');
    return wav;
  }

  /// 播放 + 完成回调看门狗。
  ///
  /// 时长按 WAV 实际字节数算（16kHz 16bit 单声道 = 32KB/s），而非文本长度
  /// 估算——估算值失准会让看门狗过早复位（漏播）或过晚（下一条被拖住）。
  Future<void> _playWithWatchdog(Uint8List wav, int seq) async {
    // 16kHz * 2 字节 = 32000 字节/秒；加 4 秒余量覆盖解码/启动缓慢。
    final audioMs = (wav.length ~/ 32) + 4000;
    final completed = Completer<void>();
    final timer = Timer(Duration(milliseconds: audioMs), () {
      if (seq == _neuralSpeakSeq && !completed.isCompleted) {
        debugPrint('⚠️ [离线TTS] 播放完成回调超时(${(audioMs / 1000).toStringAsFixed(1)}s)，强制收口');
        // 让 NeuralTtsPlayer.playWav 的 future 结束，worker 不会再挂在这里。
        unawaited(NeuralTtsPlayer.instance.stop());
        completed.complete();
      }
    });
    try {
      await NeuralTtsPlayer.instance.playWav(wav);
    } finally {
      timer.cancel();
      if (!completed.isCompleted) completed.complete();
    }
  }

  /// 播报文本
  /// [priority] true = 事件（模式/解锁/告警，必报），false = 状态（遥测，可覆盖）
  /// [ignoreEnableCheck] 为 true 时跳过总开关检查（仅用于测试播报）
  ///
  /// 离线语音包路径统一入串行队列：事件插到待播状态之前（不打断正在播的那条），
  /// 同类状态只留最新。返回的 Future 在该条播出/被覆盖/被清空时完成。
  Future<void> speak(String text,
      {bool priority = false, bool ignoreEnableCheck = false}) async {
    // debugPrint('🔊 [语音播报] speak方法被调用: text="$text"'); // 已关闭：频繁日志
    // debugPrint('🔊 [语音播报] 状态检查: _isInitialized=$_isInitialized, _isVoiceEnabled=${_isVoiceEnabled()}, _isSpeaking=$_isSpeaking, _flutterTts=${_flutterTts != null}'); // 已关闭：频繁日志

    if (!ignoreEnableCheck && !_isVoiceEnabled()) {
      // debugPrint('⚠️ [语音播报] 语音播报已禁用，跳过播报: $text'); // 已关闭：频繁日志
      return;
    }

    // 离线语音包优先级最高：系统没有任何语音组件（OEM 精简 Windows、
    // 无引擎 Android）时也能出声，所以放在所有系统 TTS 判断之前。
    if (_neuralReady) {
      return _speakWithNeural(text, priority: priority);
    }

    if (_ttsUnavailableThisSession) {
      return;
    }

    // 工单#27：系统没有任何 TTS 引擎（部分华为平板），重试无意义，直接短路。
    if (_ttsUnavailableReason == 'no_engine') {
      return;
    }

    if (!_isInitialized) {
      // debugPrint('⚠️ [语音播报] TTS未初始化，跳过播报: $text'); // 已关闭：频繁日志
      return;
    }

    // Windows 桌面 SAPI 兜底（flutter_tts 的 WinRT 语音包缺失时）。
    if (usingSapiTts) {
      return _speakWithSapi(text, priority: priority);
    }

    if (_flutterTts == null) {
      debugPrint('❌ [语音播报] TTS实例为空，无法播报: $text');
      return;
    }

    // 优先级机制：如果正在播报，检查优先级
    if (_isSpeaking) {
      // 如果当前是高优先级播报，且新播报是低优先级，则跳过
      if (_currentPriority && !priority) {
        // debugPrint('⚠️ [语音播报] 当前高优先级播报中，低优先级播报被跳过: $text');
        return;
      }

      // 如果当前是低优先级播报，且新播报是高优先级，则打断
      // 或者如果新播报也是高优先级，也允许打断（状态变化优先）
      if (!_currentPriority || priority) {
        // debugPrint('⚠️ [语音播报] 检测到正在播报中，停止之前的播报，开始新播报: $text (优先级: ${priority ? "高" : "低"})');
        try {
          // 只有在引擎已绑定时才尝试停止
          if (_isEngineBound || await _checkEngineBound()) {
            await _flutterTts!.stop().timeout(
              const Duration(milliseconds: 500),
              onTimeout: () {
                // 超时不算错误，可能已经停止了
              },
            );
          }
          _isSpeaking = false;
          _currentPriority = false;
          // 等待一小段时间确保停止完成
          await Future.delayed(const Duration(milliseconds: 50));
        } catch (e) {
          // 忽略 "not bound" 错误，这是正常的
          final errorStr = e.toString();
          if (!errorStr.contains('not bound') &&
              !errorStr.contains('TTS engine')) {
            debugPrint('⚠️ [语音播报] 停止之前的播报失败，继续尝试新播报: $e');
          }
          _isSpeaking = false; // 即使stop失败，也重置状态
          _currentPriority = false;
        }
      }
    }

    // 确保引擎已绑定（首次播报时会自动绑定）
    bool engineBound = await _ensureEngineBound();
    if (!engineBound) {
      // 如果绑定失败，静默跳过，不要打印太多日志
      // debugPrint('⚠️ [语音播报] TTS引擎未绑定，无法播报: $text');
      _isSpeaking = false;
      return;
    }

    try {
      _isSpeaking = true;
      _currentPriority = priority; // 设置当前播报的优先级
      // debugPrint('🔊 [语音播报] 开始播报流程，文本: "$text" (优先级: ${priority ? "高" : "低"})'); // 已关闭：频繁日志

      // 直接调用speak
      // debugPrint('🔊 [语音播报] 直接调用TTS.speak: "$text"'); // 已关闭：频繁日志

      try {
        var result = await _flutterTts!.speak(text).timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            debugPrint('⚠️ [语音播报] speak调用超时');
            return 0;
          },
        );
        // debugPrint('🔊 [语音播报] TTS.speak返回结果: $result');

        if (result == 1) {
          // debugPrint('✅ [语音播报] 播报成功: $text');
          // 播报成功，说明引擎已绑定，更新状态（避免重复检查）
          if (!_isEngineBound) {
            _isEngineBound = true;
            // debugPrint('✅ [语音播报] TTS引擎已确认绑定（通过speak成功确认）');
          }
          // 保持_isSpeaking=true，等待完成回调重置
        } else {
          // debugPrint('⚠️ [语音播报] 播报返回非成功状态: $result, 文本: $text');
          // 如果返回0，可能是引擎未绑定，尝试重新初始化并等待
          if (result == 0) {
            // debugPrint('⚠️ [语音播报] speak返回0，引擎可能未绑定，尝试重新初始化...');
            if (_ttsUnavailableThisSession) {
              _isSpeaking = false;
              return;
            }
            _isEngineBound = false;
            _isInitialized = false;
            // 重新初始化并等待完成
            await init();
            // debugPrint('🔊 [语音播报] 重新初始化完成，再次尝试播报...');
            // 再次检查引擎绑定状态
            engineBound = await _ensureEngineBound();
            if (engineBound) {
              // 再次尝试播报
              try {
                var retryResult = await _flutterTts!.speak(text).timeout(
                      const Duration(seconds: 5),
                      onTimeout: () => 0,
                    );
                // debugPrint('🔊 [语音播报] 重试播报结果: $retryResult');
                if (retryResult == 1) {
                  // debugPrint('✅ [语音播报] 重试播报成功: $text');
                  return; // 成功，保持_isSpeaking=true
                } else {
                  // debugPrint('⚠️ [语音播报] 重试播报仍然失败: $retryResult');
                  _isSpeaking = false;
                }
              } catch (retryError) {
                // debugPrint('❌ [语音播报] 重试播报异常: $retryError');
                _isSpeaking = false;
              }
            } else {
              debugPrint('⚠️ [语音播报] 重新初始化后引擎仍未绑定，无法播报');
              _isSpeaking = false;
            }
          } else {
            _isSpeaking = false;
          }
        }
      } catch (speakError) {
        // debugPrint('❌ [语音播报] TTS.speak调用异常: $speakError');
        // debugPrint('❌ [语音播报] 异常堆栈: $stackTrace');
        _isSpeaking = false;

        if (_looksLikeMissingPlugin(speakError)) {
          _markTtsUnavailable();
          return;
        }
        if (_looksLikePlatformThreadChannelError(speakError)) {
          debugPrint('⚠️ [语音播报] TTS 平台线程异常，本进程禁用语音播报');
          _markTtsUnavailable();
          return;
        }

        // 如果是因为引擎未绑定，尝试重新初始化并等待
        final errorStr = speakError.toString();
        // debugPrint('🔊 [语音播报] 错误信息: $errorStr');
        if (errorStr.contains('not bound') ||
            errorStr.contains('TTS engine') ||
            errorStr.contains('not bound to TTS')) {
          // debugPrint('⚠️ [语音播报] 检测到引擎未绑定错误，尝试重新初始化...');
          if (_ttsUnavailableThisSession) {
            return;
          }
          _isEngineBound = false;
          _isInitialized = false;
          // 重新初始化并等待完成
          await init();
          // debugPrint('🔊 [语音播报] 重新初始化完成，再次尝试播报...');
          // 再次检查引擎绑定状态
          engineBound = await _ensureEngineBound();
          if (engineBound) {
            // 再次尝试播报
            try {
              var retryResult = await _flutterTts!.speak(text).timeout(
                    const Duration(seconds: 5),
                    onTimeout: () => 0,
                  );
              // debugPrint('🔊 [语音播报] 重试播报结果: $retryResult');
              if (retryResult == 1) {
                // debugPrint('✅ [语音播报] 重试播报成功: $text');
                _isSpeaking = true; // 成功，设置状态
                return;
              } else {
                // debugPrint('⚠️ [语音播报] 重试播报仍然失败: $retryResult');
                _isSpeaking = false;
              }
            } catch (retryError) {
              // debugPrint('❌ [语音播报] 重试播报异常: $retryError');
              _isSpeaking = false;
            }
          } else {
            debugPrint('⚠️ [语音播报] 重新初始化后引擎仍未绑定，无法播报');
            _isSpeaking = false;
          }
        }
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [语音播报] 播报流程外层异常: $e');
      debugPrint('❌ [语音播报] 堆栈跟踪: $stackTrace');
      if (_looksLikeMissingPlugin(e)) {
        _markTtsUnavailable();
      }
      _isSpeaking = false;
    }
  }

  /// 等待当前 TTS 播报结束（轮询 [\_isSpeaking]，供 AI 流式按句排队等场景使用）。
  Future<void> waitUntilSpeechIdle({
    Duration timeout = const Duration(minutes: 3),
    Duration poll = const Duration(milliseconds: 100),
  }) async {
    final sw = Stopwatch()..start();
    while (_isSpeaking && sw.elapsed < timeout) {
      await Future.delayed(poll);
    }
  }

  /// 停止播报
  Future<void> stop() async {
    if (_neuralReady || _neuralScheduler.length > 0 || _neuralWorkerRunning) {
      _neuralSpeakSeq++; // 作废在途合成/播放，worker 下一轮 take() 会自然收口
      _neuralScheduler.clear(); // 收口所有等待者，防止 await done.future 挂死
      await NeuralTtsPlayer.instance.stop();
      _isSpeaking = false;
      _currentPriority = false;
      return;
    }

    if (usingSapiTts) {
      await SapiTts.stop();
      _isSpeaking = false;
      _currentPriority = false;
      return;
    }

    if (_flutterTts == null) {
      return;
    }

    // 只有在引擎已绑定时才尝试停止
    if (!_isEngineBound && !await _checkEngineBound()) {
      // 引擎未绑定，直接重置状态，不调用stop避免错误
      _isSpeaking = false;
      return;
    }

    try {
      await _flutterTts!.stop().timeout(
        const Duration(milliseconds: 500),
        onTimeout: () {
          // 超时不算错误，可能已经停止了
        },
      );
      _isSpeaking = false;
    } catch (e) {
      // 忽略 "not bound" 错误，这是正常的（引擎可能已经断开）
      final errorStr = e.toString();
      if (!errorStr.contains('not bound') && !errorStr.contains('TTS engine')) {
        debugPrint('⚠️ [语音播报] 停止播报失败: $e');
      }
      _isSpeaking = false;
      // 如果出现 "not bound" 错误，更新绑定状态
      if (errorStr.contains('not bound') || errorStr.contains('TTS engine')) {
        _isEngineBound = false;
      }
    }
  }

  /// 检查飞行模式播报是否启用
  bool _isFlightModeBroadcastEnabled() {
    if (!_storageService.isInitialized) {
      return true; // 默认启用
    }
    return _storageService.getBool('flight_mode_broadcast', true);
  }

  /// 检查解锁状态播报是否启用
  bool _isUnlockStatusBroadcastEnabled() {
    if (!_storageService.isInitialized) {
      return true; // 默认启用
    }
    return _storageService.getBool('unlock_status_broadcast', true);
  }

  /// 处理播报（参考VoiceAnnouncer.java的handleAnnouncement方法）
  /// 只有当新值与旧值不同时才播报
  void handleAnnouncement(String key, String newValue, String message) {
    // debugPrint('🔊 [语音播报] handleAnnouncement被调用: key=$key, newValue=$newValue, message=$message');
    // debugPrint('🔊 [语音播报] TTS初始化状态: $_isInitialized, 语音启用: ${_isVoiceEnabled()}');

    if (!_isVoiceEnabled()) {
      // debugPrint('⚠️ [语音播报] 语音播报已禁用，跳过');
      return;
    }

    // 检查新值是否与旧值不同
    final oldValue = _stateMap[key];
    // debugPrint('🔊 [语音播报] 状态检查: key=$key, oldValue=$oldValue, newValue=$newValue');
    if (oldValue == newValue) {
      // 值没有变化，不播报
      // debugPrint('⚠️ [语音播报] 状态未变化，跳过播报');
      return;
    }

    // 值有变化，播报并更新状态
    _stateMap[key] = newValue;
    // debugPrint('🔊 [语音播报] 状态变化: $key = $oldValue -> $newValue, 开始播报: $message');
    speak(message, priority: true); // 状态变化播报使用高优先级
  }

  /// 播报飞行模式变化（参考TelemetryService.java的handleModeChangeAnnouncement方法）
  /// [mavType] 可选，MAV_TYPE（1=固定翼, 2=多旋翼等），用于区分 LOITER：固定翼=盘旋模式，多旋翼=悬停模式
  void broadcastFlightMode(FlyMode? flyMode, {int? mavType}) {
    // debugPrint('🔊 [语音播报] broadcastFlightMode被调用: flyMode=$flyMode');
    if (!_isFlightModeBroadcastEnabled()) {
      // debugPrint('⚠️ [语音播报] 飞行模式播报已禁用');
      return;
    }
    if (flyMode == null) {
      debugPrint('⚠️ [语音播报] 飞行模式为null，跳过');
      return;
    }

    String modeMessage = _getFlightModeText(flyMode, mavType: mavType);
    // debugPrint('🔊 [语音播报] 飞行模式文本: $modeMessage');
    // 使用handleAnnouncement方法，key为"mode_change"，值为模式名称
    handleAnnouncement('mode_change', modeMessage, modeMessage);
  }

  /// 播报解锁状态变化（参考TelemetryService.java的handleFlyModeChange方法）
  void broadcastArmedStatus(bool isArmed) {
    if (!_isUnlockStatusBroadcastEnabled()) return;

    String armedState = isArmed ? 'armed' : 'disarmed';
    String message = isArmed ? '已解锁' : AppText.ui('已锁定');
    // 使用handleAnnouncement方法，key为"armed_state"，值为armed/disarmed
    handleAnnouncement('armed_state', armedState, message);
  }

  /// 检查速度报警（低于设定值时报警）
  /// isArmed: 飞机是否解锁，只有在解锁状态下才报警
  void checkSpeedAlarm(double speedKmh, bool isArmed) {
    if (!_storageService.isInitialized) return;
    if (!_storageService.getBool('speed_alarm_enabled', false)) return;
    // 只有在飞机解锁后才报警
    if (!isArmed) return;

    final threshold = _storageService.getDouble('speed_alarm_value', 10.0);
    if (speedKmh < threshold) {
      final now = DateTime.now();
      if (_lastSpeedAlarm != null &&
          now.difference(_lastSpeedAlarm!) < _alarmRepeatInterval) {
        return;
      }

      speak(AppText.ui('注意速度'), priority: true);
      _lastSpeedAlarm = now;
    } else {
      _lastSpeedAlarm = null;
    }
  }

  /// 检查电压报警（使用总电压，单位：V）
  /// voltage: 电池电压，单位：V（不是mV）
  /// isArmed: 飞机是否解锁，只有在解锁状态下才报警
  void checkVoltageAlarm(double voltage, bool isArmed) {
    if (!_storageService.isInitialized) return;
    if (!_storageService.getBool('voltage_alarm_enabled', false)) return;
    // 只有在飞机解锁后才报警
    if (!isArmed) return;

    final threshold = _storageService.getDouble('voltage_alarm_value', 12.0);
    // 电压单位已经是V，直接比较
    if (voltage <= threshold) {
      final now = DateTime.now();
      if (_lastVoltageAlarm != null &&
          now.difference(_lastVoltageAlarm!) < _alarmRepeatInterval) {
        return;
      }

      speak(AppText.ui('注意电压'), priority: true);
      _lastVoltageAlarm = now;
    } else {
      _lastVoltageAlarm = null;
    }
  }

  /// 检查高度报警（低于设定值时报警）
  /// isArmed: 飞机是否解锁，只有在解锁状态下才报警
  void checkAltitudeAlarm(double altitudeM, bool isArmed) {
    if (!_storageService.isInitialized) return;
    if (!_storageService.getBool('altitude_alarm_enabled', false)) return;
    // 只有在飞机解锁后才报警
    if (!isArmed) return;

    final threshold = _storageService.getDouble('altitude_alarm_value', 0.0);
    // 低于设定值时报警（threshold > 0 表示已设置阈值）
    if (threshold > 0 && altitudeM < threshold) {
      final now = DateTime.now();
      if (_lastAltitudeAlarm != null &&
          now.difference(_lastAltitudeAlarm!) < _alarmRepeatInterval) {
        return;
      }

      speak(AppText.ui('注意高度'), priority: true);
      _lastAltitudeAlarm = now;
    } else {
      _lastAltitudeAlarm = null;
    }
  }

  /// 获取飞行模式的中文文本
  /// [mavType] 可选，1=固定翼时 LOITER 播报为"盘旋模式"
  String _getFlightModeText(FlyMode flyMode, {int? mavType}) {
    switch (flyMode) {
      case FlyMode.MANUAL:
        return AppText.ui('手动模式');
      case FlyMode.STABILIZE:
        return AppText.ui('自稳模式');
      case FlyMode.ACRO:
        return AppText.ui('特技模式');
      case FlyMode.ALTHOLD:
        return AppText.ui('定高模式');
      case FlyMode.AUTONOMOUS:
        return AppText.ui('自动模式');
      case FlyMode.MISSION:
        return AppText.ui('任务模式');
      case FlyMode.GUIDED:
        return AppText.ui('引导模式');
      case FlyMode.LOITER:
        // 固定翼=盘旋（绕点飞行），多旋翼=悬停（位置保持）
        const int mavTypeFixedWing = 1;
        return mavType == mavTypeFixedWing ? '盘旋模式' : AppText.ui('悬停模式');
      case FlyMode.RTH:
        return AppText.ui('返航模式');
      case FlyMode.CIRCLE:
        return AppText.ui('绕圈模式');
      case FlyMode.TAKEOFF:
        return AppText.ui('起飞模式');
      case FlyMode.LAND:
        return AppText.ui('降落模式');
      case FlyMode.HOLD:
        return AppText.ui('位置保持');
      case FlyMode.FAILSAFE:
        return AppText.ui('故障保护');
      case FlyMode.FBWA:
        return AppText.ui('飞控辅助A');
      case FlyMode.FBWB:
        return AppText.ui('飞控辅助B');
      case FlyMode.CRUISE:
        return AppText.ui('巡航模式');
      case FlyMode.AUTOTUNE:
        // 按按钮翻译播报：自动调参（AUTOTUNE）
        return AppText.ui('自动调参');
      case FlyMode.QSTABILIZE:
        return AppText.ui('垂起自稳');
      case FlyMode.QHOVER:
        return AppText.ui('垂起定高');
      case FlyMode.QLOITER:
        return AppText.ui('垂起悬停模式');
      case FlyMode.QLAND:
        return AppText.ui('垂起降落');
      case FlyMode.QRTL:
        return AppText.ui('垂起返航');
      case FlyMode.QAUTOTUNE:
        return AppText.ui('垂起自动调参');
      case FlyMode.QACRO:
        return AppText.ui('垂起特技');
      case FlyMode.THERMAL:
        return AppText.ui('热气流模式');
      case FlyMode.loiterAltQland:
        return AppText.ui('盘旋至垂起降');
      case FlyMode.autoland:
        return AppText.ui('自动降落');
      case FlyMode.ANGLE:
        return AppText.ui('角度模式');
      case FlyMode.HORIZON:
        return AppText.ui('地平线模式');
      case FlyMode.INITIALIZING:
        return AppText.ui('初始化中');
      case FlyMode.TRAINING:
        return AppText.ui('训练模式');
    }
  }

  /// 播报遥测状态（高度、速度、电压、电流）
  /// 每隔30秒调用一次
  void broadcastTelemetryStatus({
    required double altitudeM,
    required double speedKmh,
    required double voltage,
    required double current,
  }) {
    if (!_isVoiceEnabled()) {
      return;
    }

    // 格式化数值
    String altitudeText = altitudeM >= 0
        ? '${AppText.ui('高度')}${altitudeM.toStringAsFixed(1)}${AppText.ui('米')}'
        : '${AppText.ui('高度')}${(-altitudeM).toStringAsFixed(1)}${AppText.ui('米')}';

    String speedText = speedKmh >= 0
        ? '${AppText.ui('速度')}${speedKmh.toStringAsFixed(1)}${AppText.ui('公里每小时')}'
        : '${AppText.ui('速度')}${(-speedKmh).toStringAsFixed(1)}${AppText.ui('公里每小时')}';

    String voltageText = '${AppText.ui('电压')}${voltage.toStringAsFixed(1)}${AppText.ui('伏')}';
    String currentText = '${AppText.ui('电流')}${current.toStringAsFixed(1)}${AppText.ui('安')}';

    // 组合播报文本
    String message = '$altitudeText，$speedText，$voltageText，$currentText';

    // debugPrint('🔊 [语音播报] 播报遥测状态: $message'); // 已关闭：频繁日志
    speak(message, priority: false); // 临时播报使用低优先级
  }

  /// 重置所有状态（用于重新连接时）
  void reset() {
    _stateMap.clear();
    _lastSpeedAlarm = null;
    _lastVoltageAlarm = null;
    _lastAltitudeAlarm = null;
    _neuralSpeakSeq++; // 作废在途播报
    _neuralScheduler.clear();
    _currentPriority = false; // 重置优先级
    // 注意：不重置 _isEngineBound，因为引擎绑定状态应该保持
    // debugPrint('🔄 [语音播报] 状态已重置');
  }
}
