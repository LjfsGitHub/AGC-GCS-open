/// 官方 CLI 页（`tabs/cli.js`）的终端行缓冲 / 输出历史 / 命令增量 / 历史回溯 /
/// 自动补全缓存逻辑，抽成纯 Dart，便于单元测试与页面复用。
///
/// 对齐依据（逐条写在各类/方法注释里）：
/// - `tabs/cli.js:436-540` `cliTab.read()`：字节流 → 行
/// - `tabs/cli.js:517-527` `writeLineToOutput()`：`### ERROR: ` 前缀红字
/// - `tabs/cli.js:21-46` `removePromptHash` / `getCliCommand`
/// - `tabs/cli.js:376-404` `cliTab.history`
/// - `js/CliAutoComplete.js:94-196` 哨兵协议构建补全缓存
library;

import 'dart:async';
import 'dart:math';

/// 终端里的一行输出。
class InavCliLine {
  const InavCliLine(this.text, {this.isError = false});

  final String text;

  /// 官方 `cli.js:523`：`text.startsWith("### ERROR: ")` 时用 `.error_message`
  /// （`cli.css:61-64`：红色 + 加粗）渲染。
  final bool isError;

  @override
  String toString() => 'InavCliLine(${isError ? 'ERR' : 'OUT'}: $text)';
}

/// 官方 `cli.css:61-64` 的错误行前缀。
const String kInavCliErrorPrefix = '### ERROR: ';

/// 官方 `cli.js:21-23` `removePromptHash()`：把输入框里回显的 `# ` 前缀去掉。
String inavCliStripPromptHash(String text) {
  return text.startsWith('# ') ? text.substring(2) : text;
}

/// 官方 `cli.js:25-46` `cliBufferCharsToDelete` + `commandWithBackSpaces` +
/// `getCliCommand`。
///
/// 飞控会把收到的每个字符回显到串口，所以页面上的 `cliBuffer` 已经含有用户
/// 视觉上"输入过"的内容。真正要发给飞控的字节只有**增量**：
/// - 命令以缓冲区为前缀 → 只发剩余部分；
/// - 否则算公共前缀，先发 `删除数` 个 DEL(127) 再发剩余部分。
///
/// 例：缓冲区 `# set`、命令 `set align_mag default\n` → 发 ` align_mag default\n`。
String inavCliCommandFor(String command, String cliBuffer) {
  final buffer = inavCliStripPromptHash(cliBuffer);
  if (buffer.isEmpty) return command;
  if (command.startsWith(buffer)) return command.substring(buffer.length);

  var common = 0;
  for (var i = 0; i < buffer.length; i++) {
    if (i < command.length && command[i] == buffer[i]) {
      common++;
    } else {
      break;
    }
  }
  final toDelete = buffer.length - common;
  return '${String.fromCharCode(127) * toDelete}${command.substring(common)}';
}

/// 官方 `cli.js:376-404`：↑/↓ 回溯历史输入。
class InavCliHistory {
  final List<String> _items = [];
  int _index = 0;

  List<String> get entries => List.unmodifiable(_items);
  int get length => _items.length;

  /// 官方 `history.add()`：追加并把游标移到末尾。
  void add(String text) {
    final value = text.trim();
    // 官方会连空行一起存；这里跳过空行——按 ↑ 却取出一个空串，用户只会以为坏了。
    if (value.isEmpty) return;
    _items.add(value);
    _index = _items.length;
  }

  /// 官方 `history.prev()`：游标先退再取。
  String prev() {
    if (_index > 0) _index -= 1;
    if (_items.isEmpty) return '';
    return _items[_index.clamp(0, _items.length - 1)];
  }

  /// 官方 `history.next()`：游标先走后取上一条（越过末尾时停在最后一条）。
  String next() {
    if (_index < _items.length) _index += 1;
    if (_items.isEmpty) return '';
    return _items[(_index - 1).clamp(0, _items.length - 1)];
  }

  void clear() {
    _items.clear();
    _index = 0;
  }
}

/// 官方 `tabs/cli.js:436-540` `cliTab.read()` 的等价实现。
///
/// 用法：把串口字节逐个 [feed] 进来，返回本次新结束的行（供 UI 增量追加）；
/// 需要"等到下一个 `# ` 提示符"时用 [prompts]。
class InavCliTerminal {
  InavCliTerminal({
    this.lfTerminatesLine = true,
    this.maxLines = 2000,
    this.maxHistoryChars = 400000,
  });

  /// 官方 `cli.js:474-492`：Windows 用 LF(10) 断行，其它平台用 CR(13)。
  /// 桌面端（`windows/` runner）走 true。
  final bool lfTerminatesLine;

  /// 我方裁剪：官方 DOM 无限追加会吃内存，这里保留最近 N 行。
  final int maxLines;

  /// 输出历史（复制/保存到文件用）的字符上限。
  final int maxHistoryChars;

  static const int _esc = 27;
  static const int _lf = 10;
  static const int _cr = 13;
  static const int _backspace = 8;
  static const int _delete = 127;

  /// 行缓冲（官方 `cliTab.cliBuffer`）：含飞控回显的提示符 `# `。
  String _buffer = '';

  /// 进入 CLI 前飞控打印的横幅（官方 `validateText`）。
  String _validate = '';

  final List<InavCliLine> _lines = [];
  final StringBuffer _history = StringBuffer();
  final StreamController<void> _prompts = StreamController<void>.broadcast();

  int _escapeSkip = 0;
  bool _cliValid = false;
  bool _rebootDetected = false;
  int _promptCount = 0;

  String get buffer => _buffer;

  /// 输入框里应显示的内容（去掉 `# ` 前缀，官方 `setPrompt(removePromptHash)`）。
  String get promptText => inavCliStripPromptHash(_buffer);

  List<InavCliLine> get lines => List.unmodifiable(_lines);

  /// 复制/保存用的原始文本（官方 `outputHistory`）。
  String get outputHistory => _history.toString();

  /// 官方 `CONFIGURATOR.cliValid`：识别到 CLI 横幅后为 true。
  bool get cliValid => _cliValid;

  /// 官方 `cli.js:500-511`：见到 `Rebooting` 说明固件重启，页面应退出 CLI。
  bool get rebootDetected => _rebootDetected;

  /// 已收到的 `# ` 提示符个数（顺序执行多条命令时按它推进）。
  int get promptCount => _promptCount;

  /// 每收到一个 `# ` 提示符广播一次（官方 `promptCallback`）。
  Stream<void> get prompts => _prompts.stream;

  void reset() {
    _buffer = '';
    _validate = '';
    _lines.clear();
    _history.clear();
    _escapeSkip = 0;
    _cliValid = false;
    _rebootDetected = false;
    _promptCount = 0;
  }

  /// 清空输出（官方 `cli.js:288-291` 的 `clear` 按钮 / 输入 `cls`）。
  void clearOutput() {
    _lines.clear();
    _history.clear();
  }

  /// 喂入一个字节，返回本次新产生的整行。
  List<InavCliLine> feed(int byte) {
    final emitted = <InavCliLine>[];

    // 官方 `cli.js:452-459`：ESC 起头的 3 字节序列（颜色/光标控制）整体丢弃。
    if (byte == _esc && _escapeSkip == 0) _escapeSkip = 3;
    if (_escapeSkip > 0) {
      _escapeSkip--;
      return emitted;
    }

    final char = String.fromCharCode(byte);

    if (!_cliValid) {
      // 官方 `cli.js:443-447`：进入 CLI 前的横幅直接写输出，不进 cliBuffer。
      if (byte == _lf || byte == _cr) {
        if (_validate.isNotEmpty) {
          emitted.add(_pushLine(InavCliLine(_validate)));
          _appendHistory('\n');
          _validate = '';
        }
      } else if (byte >= 32 || byte == 9) {
        _validate += char;
        _appendHistory(char);
        // 官方 `cli.js:508-516`：横幅里出现 `CLI` 即认为已进入 CLI 模式。
        // 另外把「裸提示符 `# `」也算进来——重启后飞控可能只吐提示符不吐
        // 横幅，只认 `CLI` 会让终端永远停在"未就绪"，输入全被吞掉。
        if (_validate.contains('CLI') || _validate.endsWith('# ')) {
          _cliValid = true;
        }
      }
      return emitted;
    }

    final terminates = lfTerminatesLine ? byte == _lf : byte == _cr;
    if (terminates) {
      emitted.add(_commitLine());
      return emitted;
    }
    if (byte == (lfTerminatesLine ? _cr : _lf)) {
      // 另一种换行符在该平台被忽略（官方同样只认一种）。
      return emitted;
    }

    switch (byte) {
      case _backspace:
      case _delete:
        // 官方 `cli.js:495`：退格从行缓冲里删一个字符（不改输出历史）。
        if (_buffer.isNotEmpty) _buffer = _buffer.substring(0, _buffer.length - 1);
        return emitted;
      default:
        if (byte == 9) {
          _buffer += '\t';
        } else if (byte >= 32 && byte <= 126) {
          // 官方把 `<`/`>` 转义成 `&lt`/`&gt` 是因为在写 HTML；
          // Flutter 侧用 TextSpan 渲染，原样保留即可。
          _buffer += char;
        }
    }

    _appendHistory(char);

    // 官方 `cli.js:505-510`
    if (_buffer == 'Rebooting') _rebootDetected = true;

    // 官方 `cli.js:531-536`：提示符到达才推进下一条命令。
    if (_buffer.endsWith('# ')) {
      _promptCount++;
      if (!_prompts.isClosed) _prompts.add(null);
    }
    return emitted;
  }

  /// 批量喂入。
  List<InavCliLine> feedBytes(Iterable<int> bytes) {
    final out = <InavCliLine>[];
    for (final b in bytes) {
      out.addAll(feed(b));
    }
    return out;
  }

  /// 本地提示行（对应官方 `GUI.log()` 写进终端的那类消息）。
  ///
  /// 与 [feed] 的区别：不经过串口字节流，不受"是否已进 CLI"影响。
  void addLocalLine(String text) {
    _pushLine(InavCliLine(text));
    _appendHistory('$text\n');
  }

  /// 行入列表并按上限裁剪。
  InavCliLine _pushLine(InavCliLine line) {
    _lines.add(line);
    if (_lines.length > maxLines) {
      _lines.removeRange(0, _lines.length - maxLines);
    }
    return line;
  }

  InavCliLine _commitLine() {
    final text = _buffer;
    _buffer = '';
    _appendHistory('\n');
    // 飞控的提示符 `# ` 不带换行，会留在缓冲里跟下一条命令的回显黏在一起
    // （`# ### ERROR: invalid name`）。判「错误行」前必须先剥掉这层前缀，
    // 否则 CLI 输出里的 `### ERROR` 永远高亮不出来。
    final body = text.startsWith('# ') ? text.substring(2) : text;
    return _pushLine(InavCliLine(
      text,
      isError: body.startsWith(kInavCliErrorPrefix),
    ));
  }

  void _appendHistory(String chunk) {
    _history.write(chunk);
    final s = _history.toString();
    if (s.length > maxHistoryChars) {
      final trimmed = s.substring(s.length - (maxHistoryChars ~/ 2));
      _history
        ..clear()
        ..write(trimmed);
    }
  }

  Future<void> dispose() async {
    await _prompts.close();
  }
}

/// 官方 `js/CliAutoComplete.js:94-196`：用哨兵行确认"上一条命令输出结束"，
/// 顺序发送 `help` 抓命令名，构建 Tab 补全缓存。
///
/// 我方子集：只跑 `help` 一步（命令名）；`dump`/`get` 两步抓的是 resource 与
/// 设置名，输出上百行、在 57600 波特下要十几秒，且只影响"设置名补全"，
/// 先不做（记在 `docs/inav_dev_parity_notes.md`）。
class InavCliCompletionCache {
  InavCliCompletionCache({String? sentinel})
      : sentinel = sentinel ?? '# ${Random().nextInt(1 << 30)}';

  /// 官方 `builder.sentinel = '# ' + Math.random()`。
  final String sentinel;

  /// 官方 `builder.commandSequence`。
  static const List<String> commandSequence = ['help'];

  String _state = 'reset';
  int _pending = 0;
  final List<String> _commands = [];

  String get state => _state;
  bool get isBuilding => _state != 'reset' && _state != 'done';
  bool get isReady => _state == 'done';
  List<String> get commands => List.unmodifiable(_commands);

  /// 开始构建，返回需要立刻发送的命令行（官方先发哨兵再发 `help`）。
  List<String> start() {
    if (isBuilding) return const [];
    _state = 'init';
    _pending = 0;
    _commands.clear();
    return [sentinel];
  }

  /// 处理一行输出；返回接下来还要发送的命令行。
  List<String> acceptLine(String line) {
    if (!isBuilding) return const [];
    if (line.contains(sentinel)) {
      if (_pending < commandSequence.length) {
        final cmd = commandSequence[_pending];
        _pending++;
        _state = 'parse-${cmd.toLowerCase()}';
        return [cmd, sentinel];
      }
      _commands.sort();
      _state = 'done';
      return const [];
    }
    if (_state == 'parse-help') {
      // 官方 `CliAutoComplete.js:154-157`：每行首个单词即命令名。
      final m = RegExp(r'^(\w+)').firstMatch(line.trim());
      if (m != null) {
        final name = m.group(1)!;
        if (!_commands.contains(name)) _commands.add(name);
      }
    }
    return const [];
  }

  /// 前缀匹配（最多 [limit] 条），供 Tab 下拉使用。
  List<String> matches(String prefix, {int limit = 8}) {
    final p = prefix.trim();
    if (p.isEmpty) return const [];
    final hit = _commands.where((c) => c.startsWith(p)).toList()..sort();
    return hit.length > limit ? hit.sublist(0, limit) : hit;
  }

  void reset() {
    _state = 'reset';
    _pending = 0;
    _commands.clear();
  }
}

/// 官方 `cli.js:322-327`：输入 `cls` / `clear` 时清屏而不发给飞控。
bool inavCliIsClearCommand(String text) {
  final t = text.trim().toLowerCase();
  return t == 'cls' || t == 'clear';
}
