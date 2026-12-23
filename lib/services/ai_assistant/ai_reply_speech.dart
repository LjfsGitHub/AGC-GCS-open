import 'dart:async' show unawaited;

import '../storage_service.dart';
import '../voice_service.dart';

/// AI 文本回复的语音播报（与飞控语音告警共用 [VoiceService]，受「语音播报」总开关影响）。
class AiReplySpeech {
  AiReplySpeech._();

  static const int _maxChars = 3500;

  /// 流式朗读会话代数：与 [stopPlayback] 同步递增，用于丢弃过期的排队任务。
  static int _streamGen = 0;
  static int _plainCursor = 0;
  static final List<String> _speechQueue = <String>[];
  static Future<void>? _drainFuture;

  /// 将 Markdown 等粗略转为适合 TTS 的纯文本。
  static String plainTextForTts(String raw) {
    if (raw.isEmpty) return '';
    var s = raw.replaceAll('\r\n', '\n');
    s = s.replaceAll(RegExp(r'```[\s\S]*?```'), ' ');
    s = s.replaceAll(RegExp(r'`[^`]*`'), ' ');
    s = s.replaceAll(RegExp(r'!\[[^\]]*\]\([^\)]*\)'), '');
    s = s.replaceAllMapped(
      RegExp(r'\[([^\]]*)\]\([^\)]*\)'),
      (m) => m.group(1) ?? '',
    );
    s = s.replaceAll(RegExp(r'^#+\s*', multiLine: true), '');
    s = s.replaceAll(RegExp(r'^\s*[-*+]\s+', multiLine: true), '');
    s = s.replaceAll(RegExp(r'^\s*\d+\.\s+', multiLine: true), '');
    s = s.replaceAll(RegExp(r'[*_#>|\\]{2,}'), ' ');
    s = s.replaceAll('*', '').replaceAll('_', '');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.length > _maxChars) {
      s = s.substring(0, _maxChars);
    }
    return s;
  }

  static Future<bool> _aiReplySpeechGatesOk() async {
    final storage = StorageService();
    await storage.init();
    final token = storage.getToken();
    if (token == null || token.isEmpty) return false;
    if (!(storage.containsKey('ai_feature_enabled')
        ? storage.getBool('ai_feature_enabled', true)
        : true)) {
      return false;
    }
    if (!storage.getBool('ai_reply_speech_enabled', false)) return false;
    final voice = VoiceService();
    if (!voice.isInitialized) {
      await voice.init();
    }
    return true;
  }

  /// 新一条流式回复开始前调用：停止当前朗读并清空排队。
  static void beginStreamingReply() {
    stopPlayback();
  }

  /// 收到 SSE 累计正文（Markdown）时调用：尽快按句/分块开始播报，不等到整段结束。
  static void feedStreamingReplyMarkdown(String accumulatedMarkdown) {
    final plain = plainTextForTts(accumulatedMarkdown);
    unawaited(_feedPlainAndEnqueue(plain, closingFlush: false));
  }

  /// 流式结束后调用：把尚未播报的尾巴一次性读出。
  static Future<void> finishStreamingReplyMarkdown(
      String accumulatedMarkdown) async {
    final plain = plainTextForTts(accumulatedMarkdown);
    await _feedPlainAndEnqueue(plain, closingFlush: true);
    _plainCursor = 0;
  }

  static Future<void> _feedPlainAndEnqueue(String plain,
      {required bool closingFlush}) async {
    if (!await _aiReplySpeechGatesOk()) return;
    if (plain.length < _plainCursor) {
      _plainCursor = 0;
    }
    while (true) {
      final taken = _takeNextSpeakChunk(plain, _plainCursor, closing: false);
      if (taken == null) break;
      _enqueue(taken.text);
      _plainCursor = taken.end;
    }
    if (closingFlush) {
      final tail = _takeNextSpeakChunk(plain, _plainCursor, closing: true);
      if (tail != null) {
        _enqueue(tail.text);
        _plainCursor = tail.end;
      }
    }
  }

  /// 取下一段可播报文本；[closing]==true 时允许无标点的一次性尾块。
  static ({String text, int end})? _takeNextSpeakChunk(
    String plain,
    int start, {
    required bool closing,
  }) {
    if (start >= plain.length) return null;
    final rest = plain.substring(start);

    for (var i = 2; i < rest.length; i++) {
      final ch = rest[i];
      if ('。.!?！？'.contains(ch)) {
        return (text: rest.substring(0, i + 1).trim(), end: start + i + 1);
      }
    }

    if (!closing) {
      if (start == 0 && rest.length >= 20) {
        const n = 20;
        return (text: rest.substring(0, n).trim(), end: start + n);
      }
      if (rest.length >= 52) {
        var cut = 48;
        if (cut > rest.length) cut = rest.length;
        var sp = rest.lastIndexOf(' ', cut);
        if (sp < 16) sp = cut;
        return (text: rest.substring(0, sp).trim(), end: start + sp);
      }
      return null;
    }

    final t = rest.trim();
    if (t.length < 2) return null;
    return (text: t, end: plain.length);
  }

  static void _enqueue(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    _speechQueue.add(t);
    _drainFuture ??= _runDrainLoop();
  }

  static Future<void> _runDrainLoop() async {
    final myGen = _streamGen;
    final voice = VoiceService();
    if (!voice.isInitialized) {
      await voice.init();
    }
    try {
      while (_speechQueue.isNotEmpty && myGen == _streamGen) {
        if (!await _aiReplySpeechGatesOk()) {
          _speechQueue.clear();
          break;
        }
        final chunk = _speechQueue.removeAt(0);
        await voice.speak(chunk, priority: false);
        await voice.waitUntilSpeechIdle();
      }
    } finally {
      _drainFuture = null;
    }
    if (_speechQueue.isNotEmpty && myGen == _streamGen) {
      _drainFuture = _runDrainLoop();
    }
  }

  /// 在「AI 总开关」与「朗读 AI 回复」均开启时播报；失败静默忽略。
  static Future<void> speakReplyIfEnabled(String content) async {
    stopPlayback();
    final text = plainTextForTts(content);
    if (text.isEmpty) return;

    if (!await _aiReplySpeechGatesOk()) return;

    try {
      final voice = VoiceService();
      await voice.speak(text, priority: false);
    } catch (_) {}
  }

  /// 停止当前朗读（关闭/Minimize AI 窗口或离开全屏助手时调用）。
  static void stopPlayback() {
    _streamGen++;
    _plainCursor = 0;
    _speechQueue.clear();
    unawaited(VoiceService().stop());
  }
}
