import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show
        ValueNotifier,
        debugPrint,
        defaultTargetPlatform,
        kDebugMode,
        kIsWeb,
        TargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'voice_command_parser.dart';
import 'voice_control_preferences.dart';
import 'voice_text_normalizer.dart';
import '../../utils/app_text.dart';

/// 语音控制诊断日志：默认仅在 [kDebugMode] 输出，避免 release 刷屏。
void voiceControlTrace(String message) {
  if (!kDebugMode) return;
  debugPrint('[AGC_VoiceControl] $message');
}

/// 语音识别状态
enum SpeechRecognitionState {
  idle,
  listening,
  processing,
  error,
}

/// [VoiceControlService.initialize] 失败原因（用于界面层本地化提示，不触发 [VoiceControlService.onError] 时）。
enum VoiceEngineSetupFailure {
  microphoneDenied,

  /// iOS：系统「语音识别」(SFSpeechRecognizer) 与麦克风是分开的权限。
  speechRecognitionDenied,
  speechUnavailable,
  other,
}

/// 每次 STT 回调（含 partial / final）向 UI 投递的识别串，[id] 递增以便相同文字重复刷新。
class VoiceRecognitionDisplayEvent {
  final String text;
  final int id;
  final bool isFinal;

  const VoiceRecognitionDisplayEvent(this.text, this.id, this.isFinal);
}

/// 语音识别与唤醒前缀处理（不含执行；由界面层调用 [VoiceCommandExecutor]）。
class VoiceControlService {
  /// 传给 [addErrorListener] / [onError] 时，界面应改用本地化「不支持识别并已关闭」类文案，勿直接展示本串。
  static const String notifyTokenRecognizerUnavailable =
      '__agc_recognizer_unavailable__';

  static VoiceControlService? _instance;
  static VoiceControlService get instance {
    _instance ??= VoiceControlService._();
    return _instance!;
  }

  VoiceControlService._();

  final stt.SpeechToText _speech = stt.SpeechToText();

  SpeechRecognitionState _state = SpeechRecognitionState.idle;
  bool _isEnabled = false;
  String _lastRecognizedText = '';
  String? _currentError;
  VoiceEngineSetupFailure? _lastSetupFailure;

  Function(String)? onTextRecognized;

  /// 已Apply唤醒前缀裁剪后的解析结果（与 [addParsedInputListener] 并存，单点兼容）。
  Function(ParsedVoiceInput)? onParsedInput;

  final List<void Function(ParsedVoiceInput)> _parsedInputListeners = [];

  /// 多监听者：离开语音设置页后仍可由地面站等继续处理指令。
  void addParsedInputListener(void Function(ParsedVoiceInput) listener) {
    if (!_parsedInputListeners.contains(listener)) {
      _parsedInputListeners.add(listener);
    }
  }

  void removeParsedInputListener(void Function(ParsedVoiceInput) listener) {
    _parsedInputListeners.remove(listener);
  }

  final List<void Function(String)> _errorListeners = [];

  /// 与 [onError] 并存：地面站等可注册，离开语音设置页后仍生效。
  void addErrorListener(void Function(String message) listener) {
    if (!_errorListeners.contains(listener)) {
      _errorListeners.add(listener);
    }
  }

  void removeErrorListener(void Function(String message) listener) {
    _errorListeners.remove(listener);
  }

  void _notifyError(String message) {
    for (final l in List<void Function(String)>.from(_errorListeners)) {
      try {
        l(message);
      } catch (_) {}
    }
    onError?.call(message);
  }

  final List<void Function(String prefix, String normalizedUtterance)>
      _wakePrefixMismatchListeners = [];

  void addWakePrefixMismatchListener(
    void Function(String prefix, String normalizedUtterance) listener,
  ) {
    if (!_wakePrefixMismatchListeners.contains(listener)) {
      _wakePrefixMismatchListeners.add(listener);
    }
  }

  void removeWakePrefixMismatchListener(
    void Function(String prefix, String normalizedUtterance) listener,
  ) {
    _wakePrefixMismatchListeners.remove(listener);
  }

  void _notifyWakePrefixMismatch(String prefix, String normalizedUtterance) {
    for (final l
        in List<void Function(String prefix, String normalizedUtterance)>.from(
      _wakePrefixMismatchListeners,
    )) {
      try {
        l(prefix, normalizedUtterance);
      } catch (_) {}
    }
  }

  Function(String)? onError;

  /// 底层监听会话是否活跃（用于界面状态点；连续监听时会在会话之间短暂为 false）。
  void Function(bool isActive)? onListeningSessionActive;

  // --- AI 输入框听写：与飞控语音共用 STT，但不走唤醒词与 [VoiceCommandParser] ---
  bool _aiDictationMode = false;
  bool _savedWantContinuousForAiDictation = false;
  void Function(String text)? onAiDictationPartial;
  void Function(String text)? onAiDictationFinal;

  /// 一轮识别自然结束（静默超时等）时回调；在此之前会调用 [endAiDictationInput]。
  void Function()? onAiDictationSessionEnded;

  /// 开始 AI 听写前调用；会暂时关闭连续监听以免与听写抢会话。
  void beginAiDictationInput({
    void Function(String text)? onPartial,
    required void Function(String text) onFinal,
    void Function()? onSessionEnded,
  }) {
    _savedWantContinuousForAiDictation = wantContinuousListening;
    wantContinuousListening = false;
    _invalidatePendingResume();
    onAiDictationPartial = onPartial;
    onAiDictationFinal = onFinal;
    onAiDictationSessionEnded = onSessionEnded;
    _aiDictationMode = true;
  }

  /// 结束 AI 听写（可重复调用）。
  void endAiDictationInput() {
    if (!_aiDictationMode) return;
    _aiDictationMode = false;
    onAiDictationPartial = null;
    onAiDictationFinal = null;
    onAiDictationSessionEnded = null;
    wantContinuousListening = _savedWantContinuousForAiDictation;
    if (wantContinuousListening && _isEnabled) {
      _scheduleResumeListen();
    }
  }

  void _finishAiDictationSessionFromEngine() {
    if (!_aiDictationMode) return;
    final ended = onAiDictationSessionEnded;
    endAiDictationInput();
    try {
      ended?.call();
    } catch (_) {}
  }

  /// 为 true 时，在一次 listen 结束后自动再次 [startListening]（需先已成功 [initialize]）。
  bool wantContinuousListening = false;

  bool _resumeListenPending = false;
  int _resumeScheduleGeneration = 0;
  int _speechDisplaySeq = 0;

  /// 防止地面站与语音页等同时 [startListening] 造成重复入口 / error_busy。
  Future<bool>? _startListenInFlight;

  /// 防止重叠调用 [initialize]（部分机型上并发会卡住 [SpeechToText.locales] / 引擎初始化）。
  Future<bool>? _initializeInFlight;

  /// 合并并发 [_ensureListenLocaleId]，避免对 [SpeechToText.locales] 重入。
  Future<void>? _listenLocaleIdFuture;

  /// 主界面气泡等订阅：每次有非空识别串时更新（含 partial，便于确认麦克风在工作）。
  final ValueNotifier<VoiceRecognitionDisplayEvent?> recognizedSpeechDisplay =
      ValueNotifier<VoiceRecognitionDisplayEvent?>(null);

  /// 已说出唤醒前缀后的「免前缀指令窗口」：为 true 时主界面可显示聆听动效。
  final ValueNotifier<bool> wakeCommandSessionActive =
      ValueNotifier<bool>(false);

  Timer? _wakeCommandSessionTimer;
  DateTime? _wakeCommandSessionUntil;

  bool _isWakeCommandSessionAlive() {
    final u = _wakeCommandSessionUntil;
    return u != null && DateTime.now().isBefore(u);
  }

  void _clearWakeCommandSession() {
    _wakeCommandSessionTimer?.cancel();
    _wakeCommandSessionTimer = null;
    _wakeCommandSessionUntil = null;
    if (wakeCommandSessionActive.value) {
      wakeCommandSessionActive.value = false;
    }
  }

  void _armWakeCommandSession() {
    final sec = VoiceControlPreferences.instance.wakeCommandWindowSeconds;
    _wakeCommandSessionUntil = DateTime.now().add(Duration(seconds: sec));
    _wakeCommandSessionTimer?.cancel();
    _wakeCommandSessionTimer = Timer(Duration(seconds: sec), () {
      _wakeCommandSessionTimer = null;
      _wakeCommandSessionUntil = null;
      if (wakeCommandSessionActive.value) {
        wakeCommandSessionActive.value = false;
      }
    });
    if (!wakeCommandSessionActive.value) {
      wakeCommandSessionActive.value = true;
    }
  }

  /// 与系统可用语言对齐后的识别 locale（如 zh_CN / en_US）。
  String? _listenLocaleId;

  void _emitRecognizedSpeechForUi(String raw, {required bool isFinal}) {
    final t = raw.trim();
    if (t.isEmpty) return;
    _speechDisplaySeq++;
    recognizedSpeechDisplay.value =
        VoiceRecognitionDisplayEvent(t, _speechDisplaySeq, isFinal);
  }

  /// 可自动重试、不必对用户弹窗刷屏的 STT 错误（仍会 debugPrint）。
  /// 含 [error_client]：Android 上多为识别服务连接/状态异常，常与 TTS 抢麦、
  /// 连续监听重连过快有关；弹窗只会误导用户，应退避后 [stop]+重听。
  static bool _isRecoverableSttErrorNoUi(String msg) {
    final m = msg.toLowerCase();
    return m.contains('error_busy') ||
        m.contains('error_no_match') ||
        m.contains('error_speech_timeout') ||
        m.contains('error_network_timeout') ||
        m.contains('error_client') ||
        m.contains('error_audio');
  }

  /// 下一轮监听前宜拉长间隔，给系统识别服务释放资源（小米等机型尤甚）。
  static bool _needsLongSttBackoff(String msg) {
    final m = msg.toLowerCase();
    return m.contains('error_client') ||
        m.contains('error_busy') ||
        m.contains('error_audio');
  }

  static bool _isTransientSpeechError(String msg) =>
      _isRecoverableSttErrorNoUi(msg);

  /// 部分设备无系统语音识别组件时，插件抛出 [PlatformException](code: recognizerNotAvailable)。
  static bool isRecognizerUnavailableException(Object e) {
    if (e is PlatformException) {
      final c = e.code.toLowerCase();
      if (c.contains('recognizernotavailable') ||
          c == 'recognizer_not_available') {
        return true;
      }
      final m = (e.message ?? '').toLowerCase();
      if (m.contains('speech recognition not') ||
          m.contains('recognizer not available')) {
        return true;
      }
    }
    final s = e.toString().toLowerCase();
    return s.contains('recognizernotavailable') ||
        s.contains('speech recognition not');
  }

  static bool messageImpliesRecognizerUnavailable(String msg) {
    final m = msg.toLowerCase();
    return m.contains('recognizernotavailable') ||
        m.contains('speech recognition not') ||
        msg == notifyTokenRecognizerUnavailable;
  }

  /// 桌面端 [Permission.microphone] 常未实现或误报，会挡住 [initialize]；仅移动平台用 permission_handler。
  static bool get _usePermissionHandlerMicGate {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  /// 请求麦克风（及 iOS 语音识别）权限并初始化引擎。
  ///
  /// [notifyError] 为 false 时失败不回调 [onError]（避免历史记录刷屏），由界面用 [lastSetupFailure] 等方式提示。
  Future<bool> initialize({bool notifyError = true}) async {
    if (_isEnabled) {
      voiceControlTrace(AppText.ui('initialize() 引擎已就绪，跳过重复初始化'));
      await _ensureListenLocaleId();
      return true;
    }
    if (_initializeInFlight != null) {
      voiceControlTrace(AppText.ui('initialize() 合并等待进行中的初始化'));
      return _initializeInFlight!;
    }
    final mine = _initializeBody(notifyError: notifyError);
    _initializeInFlight = mine;
    try {
      return await mine;
    } finally {
      if (identical(_initializeInFlight, mine)) {
        _initializeInFlight = null;
      }
    }
  }

  Future<bool> _initializeBody({required bool notifyError}) async {
    _lastSetupFailure = null;
    voiceControlTrace(
      '${AppText.ui('initialize() 开始 notifyError=')}${notifyError}${' wantContinuous='}${wantContinuousListening}',
    );
    try {
      final permitted = await _ensureVoicePermissions();
      if (!permitted) {
        voiceControlTrace(
          '${AppText.ui('initialize() 权限未通过: ')}${_lastSetupFailure}${' msg='}${_currentError ?? ""}',
        );
        _state = SpeechRecognitionState.error;
        if (notifyError && _currentError != null) {
          _notifyError(_currentError!);
        }
        return false;
      }

      final available = await _speech.initialize(
        onError: (error) {
          debugPrint('❌ [VoiceControl] 语音识别错误: $error');
          _currentError = error.errorMsg;
          if (_isRecoverableSttErrorNoUi(error.errorMsg)) {
            // 取消 onStatus 已排队的短间隔重试，改成长退避，减轻 error_client / busy 连打。
            if (_needsLongSttBackoff(error.errorMsg)) {
              _invalidatePendingResume();
            }
            if (wantContinuousListening && _isEnabled) {
              _scheduleResumeListen(
                longBackoff: _needsLongSttBackoff(error.errorMsg),
              );
            }
            return;
          }
          _state = SpeechRecognitionState.error;
          _notifyError(error.errorMsg);
        },
        onStatus: (status) {
          debugPrint('📢 [VoiceControl] 语音识别状态: $status');
          voiceControlTrace('STT onStatus: $status');
          if (status == 'done' || status == 'notListening') {
            _state = SpeechRecognitionState.idle;
            onListeningSessionActive?.call(false);
            if (_aiDictationMode && !wantContinuousListening) {
              Future.microtask(() {
                if (!_speech.isListening) {
                  _finishAiDictationSessionFromEngine();
                }
              });
            }
            // 会话真正结束后再续听；勿在 await listen 后调度（7.x 的 listen Future 仅表示已发起监听）。
            // notListening 与 done 往往成对出现，[_resumeListenPending] 合并为单次延迟重试。
            if (wantContinuousListening && _isEnabled) {
              _scheduleResumeListen();
            }
          } else if (status == 'listening') {
            _state = SpeechRecognitionState.listening;
            onListeningSessionActive?.call(true);
          }
        },
        finalTimeout: const Duration(milliseconds: 2800),
        options: defaultTargetPlatform == TargetPlatform.android
            ? [stt.SpeechToText.androidIntentLookup]
            : const [],
      );

      if (available) {
        _isEnabled = true;
        await _ensureListenLocaleId();
        voiceControlTrace(
          '${AppText.ui('initialize() 成功 locale=')}${_listenLocaleId ?? "?"}',
        );
        return true;
      } else {
        _currentError = AppText.ui('本机语音识别不可用（可能未安装语音组件或插件未注册，其它功能不受影响）');
        _state = SpeechRecognitionState.error;
        _lastSetupFailure = VoiceEngineSetupFailure.speechUnavailable;
        voiceControlTrace(AppText.ui('initialize() 引擎报告不可用'));
        await _disableVoiceControlForUnsupportedDevice();
        if (notifyError) {
          _notifyError(notifyTokenRecognizerUnavailable);
        }
        return false;
      }
    } catch (e) {
      debugPrint('❌ [VoiceControl] 初始化异常: $e');
      _state = SpeechRecognitionState.error;
      if (isRecognizerUnavailableException(e)) {
        _lastSetupFailure = VoiceEngineSetupFailure.speechUnavailable;
        _currentError = notifyTokenRecognizerUnavailable;
        voiceControlTrace(AppText.ui('initialize() 识别器不可用(PlatformException)'));
        await _disableVoiceControlForUnsupportedDevice();
        if (notifyError) {
          _notifyError(notifyTokenRecognizerUnavailable);
        }
        return false;
      }
      _currentError = e.toString();
      _lastSetupFailure = VoiceEngineSetupFailure.other;
      if (notifyError) _notifyError(_currentError!);
      voiceControlTrace('${AppText.ui('initialize() 异常: ')}${e}');
      return false;
    }
  }

  Future<void> _disableVoiceControlForUnsupportedDevice() async {
    wantContinuousListening = false;
    await VoiceControlPreferences.instance.ensureInit();
    await VoiceControlPreferences.instance.setEnabled(false);
    _isEnabled = false;
    await stopListening();
  }

  /// 先读 [Permission.status] 再 [request]，确保系统有机会弹出授权框；iOS 额外申请 [Permission.speech]。
  Future<bool> _ensureVoicePermissions() async {
    if (!_usePermissionHandlerMicGate) {
      voiceControlTrace(
        AppText.ui('权限门闸跳过(非 Android/iOS)，交由 speech_to_text 与系统处理'),
      );
      return true;
    }

    voiceControlTrace(AppText.ui('权限门闸: 请求麦克风/语音识别(移动平台)'));
    await Future<void>.delayed(const Duration(milliseconds: 100));

    var mic = await Permission.microphone.status;
    if (mic.isPermanentlyDenied || mic.isRestricted) {
      _currentError = AppText.ui('麦克风权限未授予');
      _lastSetupFailure = VoiceEngineSetupFailure.microphoneDenied;
      return false;
    }
    if (!mic.isGranted) {
      mic = await Permission.microphone.request();
    }
    if (!mic.isGranted) {
      _currentError = AppText.ui('麦克风权限未授予');
      _lastSetupFailure = VoiceEngineSetupFailure.microphoneDenied;
      return false;
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      var speech = await Permission.speech.status;
      if (speech.isPermanentlyDenied || speech.isRestricted) {
        _currentError = AppText.ui('语音识别权限未授予');
        _lastSetupFailure = VoiceEngineSetupFailure.speechRecognitionDenied;
        return false;
      }
      if (!speech.isGranted) {
        speech = await Permission.speech.request();
      }
      if (!speech.isGranted) {
        _currentError = AppText.ui('语音识别权限未授予');
        _lastSetupFailure = VoiceEngineSetupFailure.speechRecognitionDenied;
        return false;
      }
    }

    return true;
  }

  String _fallbackListenLocale(ui.Locale loc) {
    if (loc.languageCode.toLowerCase().startsWith('zh')) {
      final cc = loc.countryCode?.toUpperCase();
      if (cc == 'TW' || cc == 'HK' || cc == 'MO') return 'zh_TW';
      return 'zh_CN';
    }
    if (loc.languageCode.toLowerCase().startsWith('en')) {
      return 'en_US';
    }
    return 'zh_CN';
  }

  Future<void> _ensureListenLocaleId() {
    if (_listenLocaleId != null) return Future.value();
    return _listenLocaleIdFuture ??= _resolveListenLocaleId();
  }

  Future<void> _resolveListenLocaleId() async {
    final loc = ui.PlatformDispatcher.instance.locale;
    voiceControlTrace(AppText.ui('_ensureListenLocaleId 调用 _speech.locales() …'));
    try {
      final langs = await _speech.locales().timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          debugPrint(
            '⚠️ [VoiceControl] locales() 超时，使用系统 locale 回退',
          );
          voiceControlTrace(AppText.ui('_ensureListenLocaleId locales 超时'));
          return <stt.LocaleName>[];
        },
      );
      voiceControlTrace(
        '${AppText.ui('_ensureListenLocaleId locales 返回 ')}${langs.length}${AppText.ui(' 个语言包')}',
      );
      if (langs.isEmpty) {
        _listenLocaleId = _fallbackListenLocale(loc);
        voiceControlTrace('${AppText.ui('_ensureListenLocaleId 结束 选用=')}${_listenLocaleId}');
        return;
      }
      final want = loc.languageCode.toLowerCase();
      var candidates = langs
          .where((l) =>
              l.localeId.toLowerCase().replaceAll('-', '_').startsWith(want))
          .toList();
      if (candidates.isEmpty && want.startsWith('zh')) {
        candidates = langs
            .where((l) => l.localeId.toLowerCase().startsWith('zh'))
            .toList();
      }
      if (candidates.isEmpty) {
        _listenLocaleId = langs.first.localeId;
        voiceControlTrace('${AppText.ui('_ensureListenLocaleId 结束 选用=')}${_listenLocaleId}');
        return;
      }
      final cc = loc.countryCode?.toLowerCase();
      if (cc != null && cc.isNotEmpty) {
        final exact = candidates
            .where((l) =>
                l.localeId.toLowerCase().endsWith('_$cc') ||
                l.localeId.toLowerCase().endsWith('-$cc'))
            .toList();
        if (exact.isNotEmpty) {
          _listenLocaleId = exact.first.localeId;
          voiceControlTrace('${AppText.ui('_ensureListenLocaleId 结束 选用=')}${_listenLocaleId}');
          return;
        }
      }
      _listenLocaleId = candidates.first.localeId;
    } catch (e) {
      debugPrint('⚠️ [VoiceControl] 选择识别语言失败: $e');
      voiceControlTrace('${AppText.ui('_ensureListenLocaleId 异常: ')}${e}');
      _listenLocaleId = _fallbackListenLocale(loc);
    }
    voiceControlTrace('${AppText.ui('_ensureListenLocaleId 结束 选用=')}${_listenLocaleId}');
  }

  void _scheduleResumeListen({bool longBackoff = false}) {
    if (!wantContinuousListening || !_isEnabled) {
      debugPrint(
        '[AGC_VoiceControl] _scheduleResumeListen 跳过 want=$wantContinuousListening enabled=$_isEnabled',
      );
      return;
    }
    if (_resumeListenPending) return;
    _resumeListenPending = true;
    final gen = ++_resumeScheduleGeneration;
    final ms = longBackoff ? 1600 : 520;
    voiceControlTrace(
        '${'_scheduleResumeListen '}${ms}${AppText.ui('ms 后尝试再次 listen long=')}${longBackoff}');
    Future.delayed(Duration(milliseconds: ms), () async {
      if (gen != _resumeScheduleGeneration) return;
      _resumeListenPending = false;
      if (!wantContinuousListening || !_isEnabled) return;
      if (_speech.isListening) return;
      if (_state == SpeechRecognitionState.listening) return;
      await _preListenAndroidResetIfNeeded(longBackoff: longBackoff);
      await startListening(notifyError: false);
    });
  }

  /// error_client / busy 后 native 侧可能仍占用识别器，短停一下再 listen。
  Future<void> _preListenAndroidResetIfNeeded(
      {required bool longBackoff}) async {
    if (!longBackoff ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
    } catch (e) {
      voiceControlTrace('preListen reset stop: $e');
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }

  void _invalidatePendingResume() {
    _resumeScheduleGeneration++;
    _resumeListenPending = false;
  }

  /// 开始监听；若引擎未就绪会先 [initialize]（会触发系统麦克风授权）。
  /// 返回是否已进入监听流程（权限被拒或初始化失败时为 false）。
  Future<bool> startListening({bool notifyError = true}) async {
    if (_startListenInFlight != null) {
      voiceControlTrace(AppText.ui('startListening() 合并等待进行中的会话'));
      return _startListenInFlight!;
    }
    final mine = _startListeningBody(notifyError: notifyError);
    _startListenInFlight = mine;
    try {
      return await mine;
    } finally {
      if (identical(_startListenInFlight, mine)) {
        _startListenInFlight = null;
      }
    }
  }

  Future<bool> _startListeningBody({required bool notifyError}) async {
    voiceControlTrace(
      '${AppText.ui('startListening() 入口 _isEnabled=')}${_isEnabled}${' isListening='}${_speech.isListening}',
    );
    if (!_isEnabled) {
      final initialized = await initialize(notifyError: notifyError);
      if (!initialized) {
        voiceControlTrace(AppText.ui('startListening() 初始化失败，退出'));
        return false;
      }
    }

    await _ensureListenLocaleId();
    voiceControlTrace(
      '${AppText.ui('startListening() locale 就绪 id=')}${_listenLocaleId}${' isListening='}${_speech.isListening}',
    );

    if (_speech.isListening) {
      voiceControlTrace(AppText.ui('startListening() 已在监听，跳过'));
      return true;
    }

    await VoiceControlPreferences.instance.ensureInit();
    final prefs = VoiceControlPreferences.instance;
    final listenMode = _aiDictationMode
        ? stt.ListenMode.dictation
        : (prefs.sttDictationMode
            ? stt.ListenMode.dictation
            : stt.ListenMode.search);
    final preferOnDevice = prefs.preferOnDeviceStt;

    Future<void> runListen(bool onDevice) {
      return _speech.listen(
        onResult: (result) {
          final text = result.recognizedWords;
          _emitRecognizedSpeechForUi(text, isFinal: result.finalResult);
          if (_aiDictationMode) {
            try {
              onAiDictationPartial?.call(text);
            } catch (_) {}
            if (result.finalResult) {
              _lastRecognizedText = text.trim();
              try {
                onAiDictationFinal?.call(_lastRecognizedText);
              } catch (_) {}
            }
            return;
          }
          if (result.finalResult) {
            _lastRecognizedText = text.trim();
            onTextRecognized?.call(_lastRecognizedText);
            _processUtterance(_lastRecognizedText);
          }
        },
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 5),
        localeId: _listenLocaleId,
        listenOptions: stt.SpeechListenOptions(
          partialResults: true,
          cancelOnError: false,
          onDevice: onDevice,
          listenMode: listenMode,
        ),
      );
    }

    try {
      voiceControlTrace(
        '${AppText.ui('startListening() 调用 _speech.listen locale=')}${_listenLocaleId}${' onDevice='}${preferOnDevice}${' mode='}${listenMode}',
      );
      try {
        await runListen(preferOnDevice);
      } catch (e) {
        if (preferOnDevice) {
          voiceControlTrace('${AppText.ui('startListening() onDevice 失败，回退云端: ')}${e}');
          await runListen(false);
        } else {
          rethrow;
        }
      }
      // speech_to_text 7.x：此处 Future 在会话「已成功发起」后即完成，不代表已结束监听。
      // 状态由 initialize(onStatus) 驱动；连续监听在 onStatus(done) / onError(瞬时) 中调度。
      if (!_speech.isListening) {
        voiceControlTrace(AppText.ui('startListening() 平台未进入监听，稍后由连续恢复重试'));
        if (wantContinuousListening) {
          _scheduleResumeListen();
        }
      }
      return true;
    } catch (e) {
      debugPrint('❌ [VoiceControl] 开始监听异常: $e');
      _state = SpeechRecognitionState.idle;
      onListeningSessionActive?.call(false);
      final msg = e.toString();
      if (isRecognizerUnavailableException(e)) {
        _lastSetupFailure = VoiceEngineSetupFailure.speechUnavailable;
        _currentError = notifyTokenRecognizerUnavailable;
        await _disableVoiceControlForUnsupportedDevice();
        if (notifyError) {
          _notifyError(notifyTokenRecognizerUnavailable);
        }
        voiceControlTrace(AppText.ui('startListening() 识别器不可用'));
        return false;
      }
      _currentError = msg;
      if (_isTransientSpeechError(msg) && wantContinuousListening) {
        _scheduleResumeListen();
      } else if (!_isTransientSpeechError(msg)) {
        _notifyError(_currentError!);
      }
      voiceControlTrace('${AppText.ui('startListening() 异常: ')}${e}');
      return false;
    }
  }

  Future<void> stopListening() async {
    _clearWakeCommandSession();
    _invalidatePendingResume();
    if (_speech.isListening) {
      try {
        await _speech.stop();
      } catch (e) {
        debugPrint('⚠️ [VoiceControl] stop 异常: $e');
      }
    }
    _state = SpeechRecognitionState.idle;
    onListeningSessionActive?.call(false);
  }

  Future<void> cancelListening() async {
    _clearWakeCommandSession();
    _invalidatePendingResume();
    if (_speech.isListening) {
      try {
        await _speech.cancel();
      } catch (e) {
        debugPrint('⚠️ [VoiceControl] cancel 异常: $e');
      }
    }
    _state = SpeechRecognitionState.idle;
    onListeningSessionActive?.call(false);
  }

  Future<void> _processUtterance(String raw) async {
    _state = SpeechRecognitionState.processing;
    await VoiceControlPreferences.instance.ensureInit();

    var text = VoiceTextNormalizer.normalizeStt(raw.trim());
    final prefix = VoiceControlPreferences.instance.wakePrefix.trim();
    if (prefix.isEmpty) {
      _clearWakeCommandSession();
    } else {
      final inSession = _isWakeCommandSessionAlive();
      if (inSession) {
        final rest = VoiceTextNormalizer.stripWakePrefixLenient(text, prefix);
        if (rest == null) {
          // 窗口内可直接说指令，整句视为命令文本。
        } else if (rest.isEmpty) {
          // 再次只说唤醒语：刷新窗口，不解析。
          _armWakeCommandSession();
          voiceControlTrace(AppText.ui('唤醒窗口内重复唤醒语，已续期'));
          _state = SpeechRecognitionState.idle;
          return;
        } else {
          text = rest;
        }
      } else {
        final rest = VoiceTextNormalizer.stripWakePrefixLenient(text, prefix);
        if (rest == null) {
          debugPrint('🔇 [VoiceControl] 未匹配唤醒前缀（宽松），已忽略');
          voiceControlTrace('${AppText.ui('唤醒前缀不匹配 prefix="')}${prefix}${'" text="'}${text}${'"'}');
          _notifyWakePrefixMismatch(prefix, text);
          _state = SpeechRecognitionState.idle;
          return;
        }
        if (rest.isEmpty) {
          _armWakeCommandSession();
          debugPrint('🎙️ [VoiceControl] 唤醒成功，进入免前缀指令窗口');
          voiceControlTrace(
            '${AppText.ui('唤醒成功，免前缀窗口 ')}${VoiceControlPreferences.instance.wakeCommandWindowSeconds}${'s'}',
          );
          _state = SpeechRecognitionState.idle;
          return;
        }
        text = rest;
      }
    }

    final parsed = VoiceCommandParser.instance.parse(text);
    for (final l
        in List<void Function(ParsedVoiceInput)>.from(_parsedInputListeners)) {
      l(parsed);
    }
    onParsedInput?.call(parsed);
    if (prefix.isNotEmpty) {
      _armWakeCommandSession();
    }
    _state = SpeechRecognitionState.idle;
  }

  SpeechRecognitionState get state => _state;
  String get lastRecognizedText => _lastRecognizedText;
  String? get currentError => _currentError;
  bool get isEnabled => _isEnabled;
  VoiceEngineSetupFailure? get lastSetupFailure => _lastSetupFailure;
}
