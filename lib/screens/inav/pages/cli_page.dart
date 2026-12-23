import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/inav_topbar_provider.dart';
import '../../../services/connection_service.dart';
import '../../../services/inav/inav_page_activity.dart';
import '../../../utils/app_text.dart';
import '../../../utils/inav_cli_terminal.dart';
import '../widgets/inav_rich_text.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 官方 CLI 页 `tabs/cli.html` 的 Flutter 复刻。
///
/// 结构对照（`tabs/cli.html:1-49`）：
/// ```
/// .tab-cli
///   .content_wrapper (padding 20)
///     .note                     → cliInfo 说明（黄底，`main.css:1293`）
///     .backdrop > .window       → 黑底终端窗口（`cli.css:16-27`）
///     <textarea> + a.helpicon   → 输入行 + 命令文档图标
///   .content_toolbar            → 两组按钮（`main.css:1322`）
///     .toolbar-left: MSC / 保存设置 / 退出
///     右侧: Diff All / 清除输出 / 复制 / 载入 / 保存 / 文档
/// ```
///
/// 行为对照全部落在 [InavCliTerminal] / [InavCliCompletionCache] 里，
/// 页面只负责把行渲染出来、把按钮接到发送链上。
class InavCliPage extends StatefulWidget {
  /// 是否由本页暂停/恢复顶栏的 300ms 状态轮询。
  ///
  /// CLI 独占串口，MSP 帧混进去会让终端输出变乱码（官方 `cli.js:98-104`
  /// 同样先置 `cliActive`），所以正常路由下必须是 true。
  /// 仅在被嵌进不带头部 provider 的宿主（测试、独立窗口）里才置 false。
  final bool manageTopBarPolling;

  /// 页面可见性。CLI 页在 `IndexedStack` 里保活，`dispose` 永远不触发，
  /// 所以「离开 CLA 要发 exit / 恢复顶栏轮询」只能靠这个钩子。
  /// 官方是在切页入口拦（`js/configurator_main.js:125-130`）。
  final InavPageActivity? activity;

  const InavCliPage({
    super.key,
    this.manageTopBarPolling = true,
    this.activity,
  });

  @override
  State<InavCliPage> createState() => _InavCliPageState();
}

class _InavCliPageState extends State<InavCliPage> {
  final ConnectionService _cs = ConnectionService();
  final InavCliTerminal _term = InavCliTerminal();
  final InavCliCompletionCache _cache = InavCliCompletionCache();
  final InavCliHistory _history = InavCliHistory();
  final ScrollController _scroll = ScrollController();
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();

  StreamSubscription<List<int>>? _sub;
  InavTopBarProvider? _topBar;

  /// 上一次的可见状态，用于判断「刚离开」/「刚进入」。
  bool _cliVisible = false;

  List<String> _suggestions = const [];
  DateTime? _cacheStartedAt;
  bool _copied = false;
  bool _rebooted = false;

  /// 官方 `cli.css:71-90` 文档按钮指向的设置文档树。
  static const String _docsUrl =
      'https://github.com/iNavFlight/inav/blob/master/docs/Cli.md';

  String _t({required String zh, required String en}) =>
      AppText.tr(zh, en);

  @override
  void initState() {
    super.initState();
    _sub = _cs.dataStream?.listen((bytes) {
      if (bytes.isEmpty) return;
      _feed(bytes);
    });

    // 页面文案说「已暂停全局 MSP 轮询」，旧实现并没停：顶栏 300ms 轮询会不断
    // 往串口塞二进制 MSP 帧，CLI 输出直接变乱码（官方 `cli.js:98-104` 也是
    // 先 `cliActive = true` 再 flush 队列）。
    widget.activity?.addListener(_onActivityChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.manageTopBarPolling) {
        _topBar = context.read<InavTopBarProvider>();
      }
      // 懒构建：首次进页时 activity 已经是 'cli'；离线/测试宿主没有 activity
      // 时按可见处理（保持旧行为）。
      final visible = widget.activity?.isActive('cli') ?? true;
      if (visible) {
        _enterCli();
      }
    });
  }

  @override
  void dispose() {
    widget.activity?.removeListener(_onActivityChanged);
    _topBar?.startPolling();
    _topBar = null;
    _sub?.cancel();
    _scroll.dispose();
    _input.dispose();
    _inputFocus.dispose();
    unawaited(_term.dispose());
    super.dispose();
  }

  // ------------------------------------------------------------ 页面可见性

  /// 官方 `js/configurator_main.js:125-130`：切走 CLI 前先 `exit\r`。
  /// `tabs/cli.js:559-580` 的 `cleanup` 还会把 `cliActive/cliValid` 复位。
  void _onActivityChanged() {
    final visible = widget.activity?.isActive('cli') ?? true;
    if (visible == _cliVisible) return;
    if (visible) {
      _enterCli();
    } else {
      _leaveCli();
    }
  }

  void _enterCli() {
    _cliVisible = true;
    _sub?.resume();
    if (widget.manageTopBarPolling) {
      _topBar?.stopPolling();
    }
    // 官方 `cli.js:352-361`：进 CLI 250ms 后只发一个 '#'（不带换行）。
    Timer(const Duration(milliseconds: 250), () {
      if (!mounted || !_cliVisible) return;
      _send('#');
    });
  }

  void _leaveCli() {
    _cliVisible = false;
    // 官方发的是 `exit\r`（`tabs/cli.js:559-562`），用 \n 有些固件不认。
    if (_cs.isConnected) {
      _send(inavCliCommandFor('exit\r', _term.buffer));
    }
    // 顶栏轮询必须在这里恢复：页面保活不 dispose，以前只在 dispose 里
    // startPolling，结果进过一次 CLI 之后全站状态永久冻结。
    if (widget.manageTopBarPolling) {
      _topBar?.startPolling();
    }
    // 隐藏时不再解析串口字节（否则后续 MSP 回帧会灌进终端，内存白涨）。
    _sub?.pause();
    _closeSuggestions();
  }

  // ---------------------------------------------------------------- 串口链路

  void _send(String text) {
    if (!_cs.isConnected) return;
    _cs.sendData(text.codeUnits);
  }

  void _feed(List<int> bytes) {
    final newLines = _term.feedBytes(bytes);
    if (_term.rebootDetected && !_rebooted) {
      _rebooted = true;
      // 官方 `cli.js:502-508`：见到 `Rebooting` 就退出 CLI 并重连。
      _topBar?.startPolling();
    }
    for (final line in newLines) {
      final follow = _cache.acceptLine(line.text);
      for (final cmd in follow) {
        _send('$cmd\n');
      }
    }
    if (!mounted) return;
    setState(() {});
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  // -------------------------------------------------------------- 命令执行链

  /// 官方 `cli.js:119-172` `executeCommands`：逐行发送，等 `# ` 提示符再发下一条，
  /// 超时 5s 照常往下走（否则一条没回显的命令会卡死整个片段）。
  Future<void> _executeCommands(String text) async {
    final lines = text
        .split('\n')
        .map((l) => l.replaceAll('\r', ''))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return;
    _history.add(text.trim());
    for (var i = 0; i < lines.length; i++) {
      final isLast = i == lines.length - 1;
      // 最后一条走增量算法：缓冲区里已经有飞控回显的字符，只补差值。
      final cmd = isLast ? inavCliCommandFor(lines[i], _term.buffer) : lines[i];
      final wait = _waitPrompt();
      _send('$cmd\n');
      await wait;
    }
    if (mounted) setState(() {});
  }

  Future<void> _waitPrompt() async {
    final completer = Completer<void>();
    final sub = _term.prompts.listen((_) {
      if (!completer.isCompleted) completer.complete();
    });
    try {
      await completer.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      // 官方 5s 超时后继续下一条。
    } finally {
      await sub.cancel();
    }
  }

  /// 输入框回车（官方 `cli.js:322-350`）。
  void _submit() {
    final text = _input.text;
    _input.clear();
    _closeSuggestions();
    if (text.trim().isEmpty) return;
    _history.add(text.trim());
    if (inavCliIsClearCommand(text)) {
      setState(_term.clearOutput);
      return;
    }
    _send('$text\n');
  }

  /// Tab：缓存就绪时给下拉，否则走固件原生补全（官方 `cli.js:300-320` 的
  /// `sendAutoComplete`：发 `line + '\t'`）。
  void _onTab() {
    // 缓存构建超过 8s 没动静就复位，否则会一直停在"正在建"。
    final started = _cacheStartedAt;
    if (started != null &&
        _cache.isBuilding &&
        DateTime.now().difference(started) > const Duration(seconds: 8)) {
      _cache.reset();
      _cacheStartedAt = null;
      _appendLocalLine(_t(
          zh: '自动补全缓存构建超时，已回退固件原生补全。',
          en: 'Autocomplete cache build timed out; falling back to firmware completion.'));
    }
    if (_suggestions.isNotEmpty) {
      _acceptSuggestion(_suggestions.first);
      return;
    }
    if (_cache.isReady) {
      final typed = _input.text.trim().isEmpty
          ? _term.promptText
          : _input.text.trim();
      final hits = _cache.matches(typed);
      if (hits.isNotEmpty) {
        setState(() => _suggestions = hits);
        return;
      }
    }
    final cmd = inavCliCommandFor('${_input.text}\t', _term.buffer);
    if (cmd.isNotEmpty) _send(cmd);
    _input.clear();
    _ensureCache();
  }

  void _acceptSuggestion(String command) {
    _input.text = command;
    _input.selection =
        TextSelection(baseOffset: 0, extentOffset: command.length);
    _closeSuggestions();
    _inputFocus.requestFocus();
  }

  void _closeSuggestions() {
    if (_suggestions.isEmpty) return;
    setState(() => _suggestions = const []);
  }

  /// 官方 `js/CliAutoComplete.js:94-112`：发哨兵 + `help` 建命令名缓存。
  /// 只在第一次按 Tab 时触发（进页就灌 `help` 输出会把终端刷满）。
  void _ensureCache() {
    if (_cache.isBuilding || _cache.isReady) return;
    _cacheStartedAt = DateTime.now();
    for (final cmd in _cache.start()) {
      _send('$cmd\n');
    }
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------------ 工具条

  Future<void> _copyOutput() async {
    final text = _term.outputHistory;
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _saveOutput() async {
    if (_term.outputHistory.isEmpty) return;
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final path = await FilePicker.platform.saveFile(
      type: FileType.custom,
      allowedExtensions: const ['txt'],
      fileName: 'inav_cli_$stamp.txt',
    );
    if (path == null || path.isEmpty) return;
    final target = path.endsWith('.txt') ? path : '$path.txt';
    try {
      await File(target).writeAsString(_term.outputHistory);
      _appendLocalLine(_t(zh: '文件已保存', en: 'File saved'));
    } catch (e) {
      _appendLocalLine(
          _t(zh: '文件写入错误：$e', en: 'Error writing file: $e'));
    }
  }

  Future<void> _loadFromFile() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['cli', 'txt'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    var content = '';
    try {
      if (file.path != null) {
        content = await File(file.path!).readAsString();
      } else if (file.bytes != null) {
        content = String.fromCharCodes(file.bytes!);
      }
    } catch (e) {
      _appendLocalLine(
          _t(zh: '读取文件失败：$e', en: 'Error reading file: $e'));
      return;
    }
    if (!mounted) return;
    await _showSnippetPreview(content);
  }

  /// 官方 `cli.html:36-46` 的 `#snippetpreviewcontent`：执行前可查看/编辑。
  Future<void> _showSnippetPreview(String content) async {
    final controller = TextEditingController(text: content);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_t(zh: '查看已加载的命令', en: 'Review loaded commands')),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InavWebNoteBox(
                child: Text.rich(
                  TextSpan(
                    children: inavRichSpans(
                      _t(
                        zh: '<strong>注意</strong>: 您可以在执行前查看和编辑命令。',
                        en: '<strong>Note</strong>: You can review and edit commands before execution.',
                      ),
                      base: const TextStyle(fontSize: 11, height: 1.3),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 240,
                child: Container(
                  color: const Color(0xBF000000),
                  padding: const EdgeInsets.all(5),
                  child: TextField(
                    controller: controller,
                    maxLines: null,
                    expands: true,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: AgcType.bodySmall,
                      color: Colors.white,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppLocalizations.of(context)!.inavCancel),
          ),
          InavWebPrimaryButton(
            label: _t(zh: '执行', en: 'Execute'),
            onPressed: () {
              final text = controller.text;
              Navigator.of(dialogContext).pop();
              unawaited(_executeCommands(text));
            },
          ),
        ],
      ),
    );
    controller.dispose();
  }

  void _appendLocalLine(String text) {
    // 本地提示直接进终端，和飞控输出同一条视图（官方 GUI.log 走的就是这里）。
    _term.addLocalLine(text);
    if (mounted) setState(() {});
    _scrollToBottom();
  }

  Future<void> _openDocs() async {
    await launchUrl(Uri.parse(_docsUrl), mode: LaunchMode.externalApplication);
  }

  // -------------------------------------------------------------------- 视图

  @override
  Widget build(BuildContext context) {
    return InavWebPage(
      title: _t(zh: 'CLI 终端', en: 'CLI'),
      scroll: false,
      bottomBar: _buildToolbar(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InavWebNoteBox(child: _buildNote()),
          Expanded(child: _buildTerminal()),
          const SizedBox(height: 8),
          if (_suggestions.isNotEmpty) _buildSuggestionList(),
          _buildInputRow(),
        ],
      ),
    );
  }

  Widget _buildNote() {
    return Text.rich(
      TextSpan(
        children: inavRichSpans(
          _t(
            zh: '<strong>注意</strong>: 离开CLI界面或点击 断开连接 会<strong>自动</strong>发送 "<strong>exit</strong>" 命令到飞控板。最新固件将会<span style="color: red">重新启动</span>飞控板并且<span style="color: red">不会保存</span>你所做的更改，请使用 "<strong>save</strong>" 命令来保存你的更改！',
            en: '<strong>Note</strong>: Leaving CLI tab or pressing Disconnect will <strong>automatically</strong> send "<strong>exit</strong>" to the board.  With the latest firmware this will make the controller <span style="color: red">restart</span> and unsaved changes will be <span style="color: red">lost</span>.',
          ),
          base: const TextStyle(fontSize: 11, height: 1.35),
          strong: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  /// 官方 `.backdrop`（`cli.css:16-27`）：`rgba(0,0,0,.75)` 底、1px silver 边、
  /// radius 5、`box-shadow: inset 0 0 20px rgba(0,0,0,.8)`。
  /// Flutter 没有 inset 阴影，用 1px 内描边 + 更深底色近似。
  Widget _buildTerminal() {
    final lines = _term.lines;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xBF000000),
        border: Border.all(color: const Color(0xFFC0C0C0)),
        borderRadius: BorderRadius.circular(5),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0x66000000), width: 6),
      ),
      clipBehavior: Clip.antiAlias,
      child: Scrollbar(
        controller: _scroll,
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.all(5),
          child: SelectionArea(
            child: Text.rich(
              TextSpan(
                children: [
                  for (final line in lines)
                    TextSpan(
                      text: '${line.text}\n',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: AgcType.bodySmall,
                        height: 1.35,
                        color: line.isError
                            ? const Color(0xFFFF3B30)
                            : Colors.white,
                        fontWeight: line.isError
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 官方 `.cli-textcomplete-dropdown`（`cli.css:71-90`）：`#4f4f4f` 底、白字、
  /// 圆角 5、最多 50% 高度。这里内联在输入框上方（官方是浮层，见 dev_plan）。
  Widget _buildSuggestionList() {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xFF4F4F4F),
        border: Border.all(color: Colors.black),
        borderRadius: BorderRadius.circular(5),
      ),
      constraints: const BoxConstraints(maxHeight: 132),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < _suggestions.length; i++)
              InkWell(
                onTap: () => _acceptSuggestion(_suggestions[i]),
                child: Container(
                  color: i == 0 ? Colors.black : Colors.transparent,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Text(
                    _suggestions[i],
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: AgcType.bodySmall,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 官方 `cli.css:31-40`：textarea 高 22、1px silver 边、左内边距 5、等宽字体；
  /// 右侧 5px 处是 `a.helpicon`（`main.css:45-58`，14×14 灰色信息图标）。
  Widget _buildInputRow() {
    final building = _cache.isBuilding;
    final hint = building
        ? _t(
            zh: '正在构建自动补全缓存…',
            en: 'Building autocomplete cache…')
        : _t(
            zh: '在这里输入你的命令。按 Tab 可以进行自动填充。',
            en: 'Write your command here');

    return Row(
      children: [
        Expanded(
          child: Focus(
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              final key = event.logicalKey;
              if (key == LogicalKeyboardKey.arrowUp) {
                _input.text = _history.prev();
                _input.selection = TextSelection(
                    baseOffset: _input.text.length,
                    extentOffset: _input.text.length);
                return KeyEventResult.handled;
              }
              if (key == LogicalKeyboardKey.arrowDown) {
                _input.text = _history.next();
                _input.selection = TextSelection(
                    baseOffset: _input.text.length,
                    extentOffset: _input.text.length);
                return KeyEventResult.handled;
              }
              if (key == LogicalKeyboardKey.tab) {
                _onTab();
                return KeyEventResult.handled;
              }
              if (key == LogicalKeyboardKey.escape) {
                _closeSuggestions();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              key: const ValueKey('cli_input'),
              controller: _input,
              focusNode: _inputFocus,
              enabled: !building,
              onSubmitted: (_) => _submit(),
              style: const TextStyle(fontFamily: 'monospace', fontSize: AgcType.bodySmall),
              decoration: InputDecoration(
                isDense: true,
                hintText: hint,
                hintStyle: const TextStyle(fontSize: 11),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Color(0xFFC0C0C0)),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Color(0xFFC0C0C0)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 5),
        Tooltip(
          message: _t(
            zh: '在左侧的框中键入或粘贴命令。您可以使用向上和向下箭头键来回想以前输入的命令。输入“help”或点击此图标以获取更多信息。',
            en: "Type or paste commands in the box to the left. You can use the up and down arrow keys to recall previously typed commands. Type 'help' or click on this icon for more info.",
          ),
          child: InkWell(
            key: const ValueKey('cli_help_icon'),
            onTap: _openDocs,
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.info_outline,
                  size: 14, color: Color(0xFF9B9B9B)),
            ),
          ),
        ),
        const SizedBox(width: 5),
      ],
    );
  }

  Widget _buildToolbar() {
    return InavWebToolbar(
      leading: [
        InavWebToolbarButton(
          key: const ValueKey('cli_btn_msc'),
          label: _t(zh: 'MSC', en: 'Blackbox (MSC)'),
          onPressed: _cs.isConnected
              ? () => _send(inavCliCommandFor('msc\n', _term.buffer))
              : null,
        ),
        InavWebToolbarButton(
          key: const ValueKey('cli_btn_save'),
          label: _t(zh: '保存设置', en: 'Save Settings'),
          onPressed: _cs.isConnected
              ? () => _send(inavCliCommandFor('save\n', _term.buffer))
              : null,
        ),
        InavWebToolbarButton(
          key: const ValueKey('cli_btn_exit'),
          label: _t(zh: '退出', en: 'Exit'),
          onPressed: _cs.isConnected
              ? () => _send(inavCliCommandFor('exit\n', _term.buffer))
              : null,
        ),
      ],
      actions: [
        InavWebToolbarButton(
          key: const ValueKey('cli_btn_diffall'),
          label: _t(zh: 'Diff All', en: 'Diff All'),
          onPressed: _cs.isConnected
              ? () {
                  setState(_term.clearOutput);
                  _send(inavCliCommandFor('diff all\n', _term.buffer));
                }
              : null,
        ),
        InavWebToolbarButton(
          key: const ValueKey('cli_btn_clear'),
          label: _t(zh: '清除输出历史记录', en: 'Clear Screen'),
          onPressed: _term.lines.isEmpty ? null : () => setState(_term.clearOutput),
        ),
        InavWebToolbarButton(
          key: const ValueKey('cli_btn_copy'),
          label: _copied
              ? _t(zh: '复制成功！', en: 'Copied!')
              : _t(zh: '复制到剪贴板', en: 'Copy to Clipboard'),
          onPressed: _term.outputHistory.isEmpty ? null : _copyOutput,
        ),
        InavWebToolbarButton(
          key: const ValueKey('cli_btn_load'),
          label: _t(zh: '从文件加载', en: 'Load from File'),
          onPressed: _loadFromFile,
        ),
        InavWebToolbarButton(
          key: const ValueKey('cli_btn_savefile'),
          label: _t(zh: '保存到文件', en: 'Save to File'),
          onPressed: _term.outputHistory.isEmpty ? null : _saveOutput,
        ),
        InavWebToolbarButton(
          key: const ValueKey('cli_btn_docs'),
          label: _t(zh: 'CLI命令文档', en: 'CLI Command Docs'),
          onPressed: _openDocs,
        ),
      ],
    );
  }
}
