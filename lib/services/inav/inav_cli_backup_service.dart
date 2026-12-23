import 'dart:async';

import '../connection_service.dart';
import '../../providers/inav/inav_topbar_provider.dart' show InavTopBarProvider;
import '../../utils/inav_cli_terminal.dart';

/// 备份/恢复需要的串口能力（`ConnectionService` 的最小子集）。
///
/// `ConnectionService` 是单例工厂、构造函数私有，串口不可注入；把用到的三个
/// 成员抽成接口后，单测可以喂一段「假的 CLI 输出」验证 dump 抓取与逐行写回。
abstract class InavCliTransport {
  bool get isConnected;
  Stream<List<int>>? get dataStream;
  void sendData(List<int> data);
}

class _ConnectionServiceTransport implements InavCliTransport {
  final ConnectionService _cs = ConnectionService();
  @override
  bool get isConnected => _cs.isConnected;
  @override
  Stream<List<int>>? get dataStream => _cs.dataStream;
  @override
  void sendData(List<int> data) => _cs.sendData(data);
}

/// 恢复结果：写了多少行、飞控回了哪些 `### ERROR`。
class InavCliRestoreResult {
  const InavCliRestoreResult({required this.written, required this.errors});

  final int written;
  final List<String> errors;

  bool get ok => errors.isEmpty;
}

/// 官方 `js/backup_restore.js`（578 行）的两条主链路裁剪版。
///
/// **备份**：发 `#` 进 CLI（官方 `cli.js:352-361`）→ 等 `cliValid` → 发 `dump`
/// → 收到下一个 `# ` 提示符即收尾 → 把 `dump` 与提示符之间的内容当备份正文。
///
/// **恢复**：读备份正文 → 丢掉空行 / `#` 注释 / `//` 注释 → 逐行发送（每行等
/// 一个提示符，与官方 `backup_restore.js` 的顺序写回一致）→ 末尾 `save`。
/// 飞控对不认识的行会回 `### ERROR: `（`kInavCliErrorPrefix`），这里逐行收集后
/// 一起报给用户，而不是假装成功。
///
/// 调用期间必须停掉顶栏 MSP 轮询（官方 `cli.js:98-104`）：300ms 一次的二进制
/// 帧会把 CLI 输出冲成乱码。
///
/// **未做**：官方恢复前会把备份与当前固件版本比对，给出「迁移预览」（哪些行会
/// 被跳过、哪些参数改了名，`tabs/firmware_flasher_restore.js:1-411`）。那需要
/// 一份跨版本的参数改名/删除规则表，我方没有 —— 同版本恢复是安全的，跨版本时
/// 靠上面收集的 `### ERROR` 如实暴露。已登记 `docs/inav_deferred.md` D-47。
class InavCliBackupService {
  InavCliBackupService({
    InavCliTransport? transport,
    InavTopBarProvider? topBar,
    this.timeout = const Duration(seconds: 30),
    this.pollInterval = const Duration(milliseconds: 40),
  })  : _transport = transport ?? _ConnectionServiceTransport(),
        _topBar = topBar;

  final InavCliTransport _transport;
  final InavTopBarProvider? _topBar;
  final Duration timeout;
  final Duration pollInterval;

  final InavCliTerminal _term = InavCliTerminal();
  StreamSubscription<List<int>>? _sub;
  bool _busy = false;

  bool get busy => _busy;

  Future<T> _run<T>(Future<T> Function() body) async {
    if (_busy) throw StateError('已有备份或恢复在进行');
    if (!_transport.isConnected) throw StateError('没有连接飞控');
    _busy = true;
    // 官方 `cli.js:98-104`：进 CLI 前先停轮询，否则二进制帧混进输出。
    _topBar?.stopPolling();
    _sub = _transport.dataStream?.listen(_term.feedBytes);
    try {
      await _enterCli();
      return await body();
    } finally {
      _busy = false;
      await _sub?.cancel();
      _sub = null;
      _term.reset();
      _topBar?.startPolling();
    }
  }

  Future<void> _enterCli() async {
    _transport.sendData(const [0x23]); // '#'
    final deadline = DateTime.now().add(timeout);
    while (!_term.cliValid) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('进入 CLI 超时：飞控没有回提示符');
      }
      await Future<void>.delayed(pollInterval);
    }
  }

  /// 发一条命令并等下一个提示符。
  Future<void> _send(String command) async {
    final before = _term.promptCount;
    _transport.sendData('$command\n'.codeUnits);
    final deadline = DateTime.now().add(timeout);
    while (_term.promptCount <= before) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('命令超时：$command');
      }
      await Future<void>.delayed(pollInterval);
    }
  }

  /// 抓 `dump` 全文（不含命令回显与结尾提示符）。
  Future<String> captureDump() => _run(() async {
        await _send('dump');
        return cleanInavCliDump(_term.outputHistory);
      });

  /// 把备份正文逐行写回飞控，末尾 `save`。
  Future<InavCliRestoreResult> restore(
    String text, {
    void Function(int done, int total)? onProgress,
  }) =>
      _run(() async {
        final commands = inavCliRestoreCommands(text);
        final errors = <String>[];
        for (var i = 0; i < commands.length; i++) {
          final before = _term.lines.length;
          await _send(commands[i]);
          for (var k = before; k < _term.lines.length; k++) {
            final line = _term.lines[k];
            if (line.isError) errors.add(line.text);
          }
          onProgress?.call(i + 1, commands.length);
        }
        // 官方写回最后一步是 `save`（`backup_restore.js` 的结束动作）。
        // `save` 会让飞控 `Rebooting` 并断开，不会再回提示符 —— 所以只发不等待。
        _transport.sendData('save\n'.codeUnits);
        return InavCliRestoreResult(written: commands.length, errors: errors);
      });
}

/// 从 CLI 原始输出里截出 `dump` 正文。
///
/// 官方输出的形状是：
/// ```
/// # dump
/// # version
/// ...
/// # feature
/// ...
/// # 
/// ```
/// 起止都以 `# ` 开头，所以取「`# dump` 之后、下一条**裸**提示符之前」。
/// 注意 dump 正文里 `# version` / `# feature` 这些**分段标题**也以 `#` 开头，
/// 不能见到 `#` 就收尾 —— 只有 `#` 后面只剩空白才是提示符。
String cleanInavCliDump(String raw) {
  final out = <String>[];
  var started = false;
  for (final line in raw.split('\n')) {
    final l = line.replaceAll('\r', '');
    if (!started) {
      if (l.trim().startsWith('# dump')) started = true;
      continue;
    }
    // 裸提示符：`#`、`# `、`#   ` 等。
    if (l.startsWith('#') && l.substring(1).trim().isEmpty) break;
    out.add(l);
  }
  // 去掉首尾空行（飞控在 dump 前后各留一行）。
  while (out.isNotEmpty && out.first.trim().isEmpty) {
    out.removeAt(0);
  }
  while (out.isNotEmpty && out.last.trim().isEmpty) {
    out.removeLast();
  }
  return out.join('\n');
}

/// 备份正文 → 要逐行发送的命令（丢掉空行与 `#` / `//` 注释）。
List<String> inavCliRestoreCommands(String text) {
  final out = <String>[];
  for (final raw in text.split('\n')) {
    final line = raw.replaceAll('\r', '').trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#') || line.startsWith('//')) continue;
    out.add(line);
  }
  return out;
}
