import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/inav/inav_js_examples.dart';
import '../../../models/inav/inav_logic_condition_meta.dart';
import '../../../models/inav/inav_mixer_models.dart';
import '../../../providers/inav/programming_provider.dart';
import '../../../utils/app_text.dart';
import '../widgets/inav_web_metrics.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 官方 `getDefaultCode()`（`tabs/javascript_programming.js:137-148`）。
///
/// 代码不是界面文案，按官方原文保留英文注释，不做本地化。
const String inavJsDefaultCode = '''// INAV JavaScript Programming
// Write JavaScript, get INAV logic conditions!

// Example: Increase VTX power far from home
if (inav.flight.homeDistance > 100) {
  inav.override.vtx.power = 3;
}

// Add your code here...
''';

/// 转译/检查结果里的一条消息。官方每条带可选行号（`javascript_programming.js:433`）。
class InavJsMessage {
  const InavJsMessage(this.text, {this.line});

  final String text;
  final int? line;

  @override
  bool operator ==(Object other) =>
      other is InavJsMessage && other.text == text && other.line == line;

  @override
  int get hashCode => Object.hash(text, line);
}

/// JavaScript 编程页（对应官方 `tabs/javascript_programming.html`，259 行 +
/// `tabs/javascript_programming.js`，965 行）。
///
/// 官方 4 个 `gui_box`：
/// 1. 说明（`tabJavaScriptProgramming` + 两段 `.note`：描述 + Beta 警告）
/// 2. 编辑器（Monaco 400px，标题条右侧示例下拉，4 个等宽按钮 + 警告区）
/// 3. 转译输出（标题条右侧 `n/64 LCs` 徽标，只读 200px + 优化统计）
/// 4. API 参考（可折叠）
///
/// ## 能力边界（必须如实告知用户）
///
/// 官方的 JS → 逻辑条件（LC）转译器在 `js/transpiler/`，**13602 行**（含 Babel
/// 解析、变量处理、优化器），`Decompiler` 另有数千行。完整移植不现实，盲目实现
/// 一个"半吊子"转译器会生成错误的 LC 并直接影响飞行安全。因此本页：
/// - **做**：示例库（22 个，与官方 `js/transpiler/examples/index.js` 逐条同源）、
///   结构检查（括号/LC 上限/非法 API）、从飞控读取现有 LC 并反向渲染为可读文本、
///   API 参考全文
/// - **不做**：JS → LC 转译、写回飞控（按钮置灰并说明原因）
///
/// 想真正配置逻辑条件，请用「编程」页（`programming_page.dart`），
/// 那里的 8 列表格就是 LC 的官方等价实现。
class InavJsProgrammingPage extends StatefulWidget {
  const InavJsProgrammingPage({super.key});

  @override
  State<InavJsProgrammingPage> createState() => _InavJsProgrammingPageState();
}

class _InavJsProgrammingPageState extends State<InavJsProgrammingPage> {
  final _codeCtrl = TextEditingController();

  /// 官方 `isDirty`：进页/从飞控读取后为 false，改动代码后为 true。
  /// 官方用它决定「保存到 FC」是否可点（`javascript_programming.js:310-324`）；
  /// 我方转译器未移植，保存永远置灰，但仍用它决定示例切换/清空是否要二次确认。
  bool _dirty = false;

  String? _selectedExampleId;
  String _output = '';
  List<InavJsMessage> _errors = const [];
  List<InavJsMessage> _warnings = const [];
  int _lcCount = 0;
  List<String> _optimizations = const [];
  bool _apiExpanded = false;

  @override
  void initState() {
    super.initState();
    // 官方进页先 `loadFromFC()`，飞控上没有 LC 时才填 `getDefaultCode()`
    // （`javascript_programming.js:86-103`、`:520-533`）。这里同样以默认代码起步。
    _codeCtrl.text = inavJsDefaultCode;
    _codeCtrl.addListener(_onCodeChanged);
  }

  @override
  void dispose() {
    _codeCtrl.removeListener(_onCodeChanged);
    _codeCtrl.dispose();
    super.dispose();
  }

  void _onCodeChanged() {
    if (!_dirty) {
      setState(() => _dirty = true);
      return;
    }
    setState(() {});
  }

  int get _lineCount {
    final t = _codeCtrl.text;
    if (t.isEmpty) return 0;
    return t.split('\n').length;
  }

  @override
  Widget build(BuildContext context) {
    return InavWebPage(
      title: AppText.tr('JS 编程', 'JavaScript Programming'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _descriptionSection(),
          const SizedBox(height: InavWebMetrics.sectionGap),
          _editorSection(context),
          const SizedBox(height: InavWebMetrics.sectionGap),
          _outputSection(),
          const SizedBox(height: InavWebMetrics.sectionGap),
          _apiSection(),
        ],
      ),
    );
  }

  // ---------------- 1. 说明 ----------------
  Widget _descriptionSection() {
    return InavWebSection(
      title: AppText.tr('JavaScript编程', 'JavaScript Programming'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 官方 `javascriptProgrammingDescription` + `javascriptBetaWarning`，
          // 两条都放在同一个 `.note` 里（`javascript_programming.html:17-22`）。
          const _Note(
            paragraphs: [
              '编写JavaScript代码来控制您的飞行器。转译器会将您的代码转换为INAV逻辑条件。',
            ],
            enParagraphs: [
              'Write JavaScript to control your aircraft. The transpiler turns '
                  'your code into INAV logic conditions.',
            ],
          ),
          const SizedBox(height: 6),
          _Note.rich(
            spans: [
              _Span(
                  AppText.tr('编写JavaScript，获取INAV逻辑条件！',
                      'Write JavaScript, get INAV logic conditions!'),
                  bold: true),
              _Span(AppText.tr(
                  '使用熟悉的JavaScript语法，具有完整的自动补全和错误检查功能。',
                  'Familiar JavaScript syntax with full autocompletion and '
                      'error checking.')),
              _Span(
                  AppText.tr('目前处于测试阶段，请勿用于安全关键应用！',
                      'Currently in beta — do not use for safety-critical '
                          'applications!'),
                  bold: true),
            ],
          ),
          const SizedBox(height: 6),
          // 官方没有这一段：官方转译器可用，我方未移植。缺了它用户会以为
          // 「转译为 INAV」真的在干活，故如实标注（见 docs/inav_deferred.md D-42）。
          const _Note(
            kind: _NoteKind.error,
            paragraphs: [
              '本应用未移植官方转译器（js/transpiler，13602 行），因此「转译为 INAV」'
                  '只做结构检查（括号、逻辑条件上限、非法 API），不会生成逻辑条件，'
                  '也不会写入飞控。需要实际配置请使用「编程」页的逻辑条件表格。',
            ],
            enParagraphs: [
              'This app does not port the official transpiler (js/transpiler, '
                  '13602 lines). "Transpile to INAV" therefore only performs a '
                  'structural check (braces, LC limit, illegal APIs); it generates '
                  'no logic conditions and writes nothing to the FC. Use the '
                  'logic-condition table on the Programming tab instead.',
            ],
          ),
        ],
      ),
    );
  }

  // ---------------- 2. 编辑器 ----------------
  Widget _editorSection(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return InavWebSection(
      // 官方标题带「（shift-ctrl-v粘贴，右键单击变量可重命名）」，那两项是
      // Monaco 的能力，普通文本框没有，故不写（见 D-43）。
      title: AppText.tr('JavaScript编辑器', 'JavaScript Editor'),
      trailing: _ExamplePicker(
        wide: wide,
        value: _selectedExampleId,
        onSelected: _loadExample,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            // 官方 `#monaco-editor { height: 400px; border: 1px solid #ccc }`
            // （`javascript_programming.html:44`）。
            height: 400,
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              border: Border.all(color: const Color(0xFFCCCCCC)),
              borderRadius: BorderRadius.circular(InavWebMetrics.radius),
            ),
            padding: const EdgeInsets.all(8),
            child: TextField(
              key: const ValueKey('inav-js-editor'),
              controller: _codeCtrl,
              maxLines: null,
              expands: true,
              style: const TextStyle(
                  fontSize: AgcType.bodySmall,
                  height: 1.5,
                  fontFamily: 'monospace',
                  color: Color(0xFFD4D4D4)),
              cursorColor: Colors.white,
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '// if (inav.flight.homeDistance > 100) {\n'
                    '//   inav.override.vtx.power = 3;\n'
                    '// }',
                hintStyle: TextStyle(
                    fontSize: AgcType.bodySmall,
                    fontFamily: 'monospace',
                    color: Color(0xFF6A6A6A)),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                AppText.tr('$_lineCount 行 · ${_codeCtrl.text.length} 字符',
                    '$_lineCount lines · ${_codeCtrl.text.length} chars'),
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textSecondary),
              ),
              const Spacer(),
              Text(
                AppText.tr('上限 64 个逻辑条件', 'Limit: 64 logic conditions'),
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 官方四个 `<a>` 在 `.btn` 里各 `flex: 1`（`javascript_programming.html:49-54`
          // + 页内 `<style>` 的 `.default_btn .btn a { flex: 1 }`），等宽一行。
          Row(
            children: [
              Expanded(
                child: _btn(AppText.tr('转译为INAV', 'Transpile to INAV'), _transpile),
              ),
              const SizedBox(width: 10),
              Expanded(
                child:
                    _btn(AppText.tr('从FC加载', 'Load from FC'), _loadFromFc),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _btn(
                  AppText.tr('保存到FC', 'Save to FC'),
                  null,
                  tooltip: AppText.tr(
                    '转译器未移植，无法生成逻辑条件',
                    'Transpiler not ported; cannot generate logic conditions',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _btn(AppText.tr('清空编辑器', 'Clear'), _confirmClear),
              ),
            ],
          ),
          if (_errors.isNotEmpty || _warnings.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (_errors.isNotEmpty)
              _Note(
                kind: _NoteKind.error,
                title: AppText.tr('错误：', 'Errors:'),
                bullets: [for (final e in _errors) _msgLabel(e)],
              ),
            if (_warnings.isNotEmpty) ...[
              if (_errors.isNotEmpty) const SizedBox(height: 6),
              _Note(
                kind: _NoteKind.warning,
                title: AppText.tr('警告：', 'Warnings:'),
                bullets: [for (final w in _warnings) _msgLabel(w)],
              ),
            ],
          ],
        ],
      ),
    );
  }

  String _msgLabel(InavJsMessage m) => m.line == null
      ? m.text
      : '${m.text}${AppText.tr('（第 ${m.line} 行）', ' (line ${m.line})')}';

  // ---------------- 3. 转译输出 ----------------
  Widget _outputSection() {
    return InavWebSection(
      title: AppText.tr('INAV逻辑条件输出', 'INAV Logic Conditions Output'),
      trailing: _LcBadge(count: _lcCount),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            // 官方 `#transpiler-output { height: 200px; padding: 10px;
            // background: #1e1e1e; color: #d4d4d4; border: 1px solid #ccc }`
            // （`javascript_programming.html:75-78` + 页内 `<style>`）。
            height: 200,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              border: Border.all(color: const Color(0xFFCCCCCC)),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                _output.isEmpty
                    ? AppText.tr('（尚未转译）', '(not transpiled yet)')
                    : _output,
                style: TextStyle(
                  fontSize: AgcType.bodySmall,
                  height: 1.5,
                  fontFamily: 'monospace',
                  color: _output.isEmpty
                      ? const Color(0xFF6A6A6A)
                      : const Color(0xFFD4D4D4),
                ),
              ),
            ),
          ),
          if (_optimizations.isNotEmpty) ...[
            const SizedBox(height: 10),
            // 官方 `#optimization-stats .note { background: #e7f5e7;
            // border-left: 4px solid #4caf50 }`（页内 `<style>`）。
            _Note(
              kind: _NoteKind.success,
              title: AppText.tr('已应用的优化：', 'Optimizations applied:'),
              bullets: _optimizations,
            ),
          ],
        ],
      ),
    );
  }

  // ---------------- 4. API 参考 ----------------
  Widget _apiSection() {
    return InavWebSection(
      title: AppText.tr('API参考和示例', 'API Reference & Examples'),
      trailing: InkWell(
        onTap: () => setState(() => _apiExpanded = !_apiExpanded),
        child: SizedBox(
          width: 22,
          height: 22,
          child: Icon(
            _apiExpanded ? Icons.expand_more : Icons.chevron_right,
            size: 16,
            color: InavWebColors.textSecondary,
          ),
        ),
      ),
      child: _apiExpanded
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 官方 `javascriptQuickReference` 是 `.note` 里的 `<h4>`，
                // 五个 `<h5>` 各跟一段 `<pre>`（`javascript_programming.html:104-137`）。
                Text(
                  AppText.tr('快速参考', 'Quick Reference'),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                _apiGroup(AppText.tr('飞行参数（只读）', 'Flight Parameters'),
                    const [
                      'inav.flight.homeDistance  // meters',
                      'inav.flight.altitude      // cm',
                      'inav.flight.vbat          // centivolts',
                      'inav.flight.cellVoltage   // centivolts',
                      'inav.flight.rssi          // 0-99',
                      'inav.flight.mode.failsafe // boolean',
                    ]),
                _apiGroup(AppText.tr('RC通道', 'RC Channels'), const [
                  'inav.rc[5].high   // boolean',
                  'inav.rc[5].mid    // boolean',
                  'inav.rc[5].low    // boolean',
                  'inav.rc[5].value  // 1000-2000',
                ]),
                _apiGroup(AppText.tr('覆盖（写入）', 'Overrides'), const [
                  'inav.override.vtx.power = 3;           // 0-4',
                  'inav.override.throttleScale = 50;      // 0-100%',
                  'inav.override.yaw.angle = 180;         // degrees',
                  'inav.override.rcChannel[8] = 2000;     // trigger switch',
                ]),
                _apiGroup(AppText.tr('全局变量', 'Global Variables'), const [
                  'inav.gvar[0] = 100;        // write',
                  'const x = inav.gvar[0];    // read',
                ]),
                _apiGroup(AppText.tr('完整示例', 'Complete Example'), const [
                  'if (inav.flight.homeDistance > 100) {',
                  '  inav.override.vtx.power = 3;',
                  '}',
                ]),
              ],
            )
          : Text(
              AppText.tr('点击右侧箭头展开 API 速查表。',
                  'Click the arrow to expand the API quick reference.'),
              style: _bodyStyle,
            ),
    );
  }

  Widget _apiGroup(String title, List<String> lines) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: AgcType.bodySmall, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(6),
            color: InavWebColors.infoBg,
            child: SelectableText(
              lines.join('\n'),
              style: const TextStyle(
                  fontSize: 11, height: 1.5, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- 行为 ----------------
  /// 结构检查（**不生成 LC**）。
  ///
  /// 官方在这里调 `Transpiler.transpile()`（`javascript_programming.js:341`），
  /// 返回 `commands` / `logicConditionCount` / `warnings` / `optimizations`。
  /// 我方没有转译器，只做能确定的静态检查，并**明确说明**没有生成 LC。
  void _transpile() {
    final code = _codeCtrl.text;
    final errors = <InavJsMessage>[];
    final warnings = <InavJsMessage>[];
    final out = StringBuffer();

    if (code.trim().isEmpty) {
      setState(() {
        _errors = [
          InavJsMessage(AppText.tr('代码为空，没有可检查的内容', 'Code is empty'))
        ];
        _warnings = const [];
        _output = '';
        _lcCount = 0;
        _optimizations = const [];
      });
      return;
    }

    final lines = code.split('\n');

    // 1) 括号配对（官方解析器直接报语法错，这里先做能定位到行的粗检）
    final braceLine = _unbalancedLine(lines, '{', '}');
    if (braceLine != null) {
      errors.add(InavJsMessage(
          AppText.tr('花括号不配对', 'Unbalanced braces'),
          line: braceLine));
    }
    final parenLine = _unbalancedLine(lines, '(', ')');
    if (parenLine != null) {
      errors.add(InavJsMessage(
          AppText.tr('圆括号不配对', 'Unbalanced parentheses'),
          line: parenLine));
    }
    final bracketLine = _unbalancedLine(lines, '[', ']');
    if (bracketLine != null) {
      errors.add(InavJsMessage(
          AppText.tr('方括号不配对', 'Unbalanced brackets'),
          line: bracketLine));
    }

    // 2) 条件块数量（与官方「一个 if 块约一个 LC」的量级一致）
    final ifCount = RegExp(r'\bif\s*\(').allMatches(code).length;
    final edgeCount =
        RegExp(r'inav\.events\.(edge|debounce|sticky|threshold)\s*\(')
            .allMatches(code)
            .length;
    final lc = ifCount + edgeCount;

    if (lc > 64) {
      errors.add(InavJsMessage(
          AppText.tr('$lc 个逻辑条件，超过固件上限 64',
              '$lc logic conditions exceed the firmware limit of 64')));
    }

    // 3) 明显不属于 INAV JS API 的调用（官方转译器同样拒绝）
    for (final bad in const ['document.', 'window.', 'fetch(', 'require(']) {
      final idx = code.indexOf(bad);
      if (idx >= 0) {
        warnings.add(InavJsMessage(
          AppText.tr('`$bad` 不属于 INAV JS API，官方转译器也会拒绝',
              '`$bad` is not part of the INAV JS API'),
          line: '\n'.allMatches(code.substring(0, idx)).length + 1,
        ));
      }
    }

    // 4) 结构预览（每行一个条件块）
    out.writeln(AppText.tr(
        '// 结构预览：识别到 $lc 个条件块（未生成逻辑条件）',
        '// Structure preview: $lc condition blocks found (no LC generated)'));
    out.writeln('//');
    var idx = 0;
    for (final m in RegExp(r'if\s*\(([^)]*)\)').allMatches(code)) {
      out.writeln('LC$idx: if (${m.group(1)!.trim()})');
      idx++;
    }

    setState(() {
      _errors = errors;
      _warnings = warnings;
      _output = out.toString();
      _lcCount = lc;
      _optimizations = const [];
    });
  }

  /// 返回第一处「多出来的」开括号所在行号（1-based），配对正常返回 null。
  int? _unbalancedLine(List<String> lines, String open, String close) {
    var depth = 0;
    var lastOpenLine = 0;
    for (var i = 0; i < lines.length; i++) {
      // 粗略跳过行尾注释，避免 `// }` 干扰配对。
      final line = lines[i].split('//').first;
      for (var j = 0; j < line.length; j++) {
        final ch = line[j];
        if (ch == open) {
          depth++;
          lastOpenLine = i + 1;
        } else if (ch == close) {
          depth--;
          if (depth < 0) return i + 1;
        }
      }
    }
    return depth > 0 ? lastOpenLine : null;
  }

  /// 官方 `loadExample()`（`javascript_programming.js:209-244`）：有未保存改动时
  /// 先确认，加载后重置下拉（`:185` 的 `$(this).val('')`）。
  Future<void> _loadExample(String id) async {
    final ex = inavJsExamples.firstWhere((e) => e.id == id);
    if (_dirty && _codeCtrl.text != inavJsDefaultCode) {
      final ok = await _confirm(
        AppText.tr('编辑器里有未保存的改动，仍要载入示例吗？',
            'You have unsaved changes. Load the example anyway?'),
        AppText.tr('载入', 'Load'),
      );
      if (!ok) return;
    }
    if (!mounted) return;
    // 先写文本（会同步触发 `_onCodeChanged`），再统一 setState，避免嵌套 setState。
    _codeCtrl.text = ex.code;
    setState(() {
      _selectedExampleId = null; // 官方载入后把下拉复位
      _output = '';
      _errors = const [];
      _warnings = const [];
      _lcCount = 0;
      _optimizations = const [];
      _dirty = true;
    });
  }

  /// 官方 `confirm('Clear editor? This cannot be undone.')`，
  /// 确认后把编辑器填回 `getDefaultCode()`（`javascript_programming.js:172-178`）。
  Future<void> _confirmClear() async {
    final ok = await _confirm(
      AppText.tr('清空编辑器？此操作无法撤销。',
          'Clear editor? This cannot be undone.'),
      AppText.tr('清空', 'Clear'),
    );
    if (!ok || !mounted) return;
    _codeCtrl.text = inavJsDefaultCode;
    setState(() {
      _selectedExampleId = null;
      _output = '';
      _errors = const [];
      _warnings = const [];
      _lcCount = 0;
      _optimizations = const [];
      _dirty = false;
    });
  }

  Future<bool> _confirm(String message, String okLabel) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(message, style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            key: const ValueKey('inav-js-confirm-cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppText.tr('取消', 'Cancel')),
          ),
          FilledButton(
            key: const ValueKey('inav-js-confirm-ok'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(okLabel),
          ),
        ],
      ),
    );
    return r ?? false;
  }

  /// 从飞控读现有 LC 并反向渲染为可读伪代码。
  ///
  /// 走的是和「编程」页完全相同的 `MSP2_INAV_LOGIC_CONDITIONS`（0x2034），
  /// 只是方向反过来：数字 → 可读文本。官方这里把它解编译回**编辑器**
  /// （`javascript_programming.js:555-560`，Decompiler 数千行），我方没有
  /// Decompiler，只渲染到输出框（见 D-44）。
  Future<void> _loadFromFc() async {
    final p = context.read<InavProgrammingProvider>();
    setState(() {
      _errors = const [];
      _warnings = const [];
    });
    await p.load();
    // 本页只做一次性读取，不需要编程页那种 100ms 状态轮询
    // （MSP 是单队列"有问才答"，持续轮询会挤占切页后的其它请求）。
    p.stopPolling();
    if (!mounted) return;
    if (p.error != null) {
      setState(() => _errors = [
            InavJsMessage(AppText.tr('读取失败：${p.error}',
                'Load failed: ${p.error}'))
          ]);
      return;
    }
    final buf = StringBuffer();
    var n = 0;
    for (var i = 0; i < p.logicConditions.length; i++) {
      final c = p.logicConditions[i];
      if (!c.enabled) continue;
      n++;
      buf.writeln('// LC$i  ${_describe(c)}');
    }
    if (n == 0) {
      buf.writeln(AppText.tr('// 飞控上没有启用的逻辑条件',
          '// No enabled logic conditions on the FC'));
    }
    setState(() {
      _output = buf.toString();
      _lcCount = n;
      _dirty = false; // 官方读取后清脏标记（`:583-586`）
      _warnings = [
        InavJsMessage(AppText.tr(
          '已从飞控读取 $n 个启用的逻辑条件，仅作展示（不覆盖编辑器中的代码）',
          'Loaded $n enabled logic conditions from the FC (display only; your '
              'code in the editor is unchanged)',
        )),
      ];
    });
  }

  /// 把一个 LC 渲染成一行可读文本。
  String _describe(InavLogicCondition c) {
    final op = _operatorName(c.operation);
    final a = _operandText(c.operandAType, c.operandAValue);
    final b = _operandText(c.operandBType, c.operandBValue);
    // 激活器后缀：官方 `js/logicCondition.js:238-248` 只渲染操作数与比较，没有这一段
    // （官方的激活器信息只在表格的「激活器」单元格里）；我方在只读输出里补一句说明，
    // 故必须走双语，否则英文界面会冒出中文。
    final act = c.activatorId < 0
        ? ''
        : AppText.tr(' [激活器 LC${c.activatorId}]',
            ' [activator LC${c.activatorId}]');
    if (op.isEmpty) return '$a ? $b$act';
    return '$a $op $b$act';
  }

  String _operatorName(int id) {
    for (final op in inavLogicOperators) {
      if (op.id == id) return op.name;
    }
    return '';
  }

  String _operandText(int type, int value) {
    final t = inavOperandTypes[type];
    if (t == null) return '$value';
    if (t.isDictionary) {
      final name = t.values[value];
      return name ?? '${t.name}($value)';
    }
    return value.toString();
  }

  // ---------------- 小工具 ----------------
  static const _bodyStyle = TextStyle(
      fontSize: AgcType.bodySmall, height: 1.6, color: InavWebColors.textSecondary);

  Widget _btn(String label, VoidCallback? onTap, {String? tooltip}) {
    final enabled = onTap != null;
    final btn = SizedBox(
      height: 28,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          side: const BorderSide(color: InavWebColors.panelBorder),
          foregroundColor:
              enabled ? InavWebColors.textPrimary : InavWebColors.textSecondary,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(InavWebMetrics.radius)),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: AgcType.bodySmall),
        ),
      ),
    );
    if (tooltip == null) return btn;
    return Tooltip(message: tooltip, child: btn);
  }
}

/// 官方 `.gui_box_titlebar` 右侧的示例下拉（`javascript_programming.html:32-40`）。
///
/// 官方按 `example.category` 分 `<optgroup>`（`javascript_programming.js:267-291`），
/// 选项文本是示例名、`title` 是描述。Flutter 的 `DropdownButton` 没有 optgroup，
/// 用不可选中的分组标题项承载（与 R37 逻辑条件操作符下拉同一手法）。
class _ExamplePicker extends StatelessWidget {
  const _ExamplePicker({
    required this.wide,
    required this.value,
    required this.onSelected,
  });

  final bool wide;
  final String? value;
  final ValueChanged<String> onSelected;

  static const _groupBase = -1000;

  List<DropdownMenuItem<String>> _items() {
    // 官方按 `example.category` 建 `categories` 字典再逐组输出
    // （`javascript_programming.js:268-291`）：组序 = 分类**首次出现**的顺序，
    // 组内保持示例原序。示例库本身是交错的（Basic/VTX/Safety/VTX/…），
    // 所以不能「见分类变就开新组」，否则同一个分类会冒出好几个组标题。
    final groups = <String, List<InavJsExample>>{};
    for (final e in inavJsExamples) {
      groups.putIfAbsent(e.category, () => <InavJsExample>[]).add(e);
    }
    final items = <DropdownMenuItem<String>>[];
    var groupId = _groupBase;
    for (final entry in groups.entries) {
      items.add(DropdownMenuItem<String>(
        value: '#g${groupId++}',
        enabled: false,
        child: Text(
          '** ${entry.key} **',
          style: const TextStyle(
              fontSize: 11,
              fontStyle: FontStyle.italic,
              color: InavWebColors.textSecondary),
        ),
      ));
      for (final e in entry.value) {
        items.add(DropdownMenuItem<String>(
          value: e.id,
          child: Text(e.name, style: const TextStyle(fontSize: AgcType.bodySmall)),
        ));
      }
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (wide) ...[
          Text(
            AppText.tr('加载示例：', 'Load example:'),
            style: const TextStyle(fontSize: 11, color: InavWebColors.textSecondary),
          ),
          const SizedBox(width: 4),
        ],
        SizedBox(
          width: wide ? 200 : 150,
          // 标题条只有 27px（官方 `.gui_box_titlebar`），官方条内只放 22px 的
          // `.btn` / select。`isDense` 让按钮固定 24 高（`_kDenseButtonHeight`），
          // 外层 [InavWebSection] 再给 23 的统一上限，正好压进标题条。
          height: 22,
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              key: const ValueKey('inav-js-example-select'),
              value: value,
              isExpanded: true,
              isDense: true,
              iconSize: 16,
              icon: const Icon(Icons.arrow_drop_down, size: 16),
              padding: EdgeInsets.zero,
              hint: Text(AppText.tr('-- 选择示例 --', '-- Select Example --'),
                  style: const TextStyle(fontSize: 11)),
              style: const TextStyle(fontSize: 11, color: InavWebColors.textPrimary),
              items: _items(),
              onChanged: (v) {
                if (v == null || v.startsWith('#')) return;
                onSelected(v);
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// 官方 `n/64 LCs` 徽标（`javascript_programming.html:70` + 页内 `<style>`）。
///
/// `updateLCCount()` 三档：`>64` 红、`>50` 橙、其余灰（`javascript_programming.js:393-404`）。
class _LcBadge extends StatelessWidget {
  const _LcBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    if (count > 64) {
      bg = const Color(0xFFF44336);
      fg = Colors.white;
    } else if (count > 50) {
      bg = const Color(0xFFFF9800);
      fg = Colors.white;
    } else {
      bg = const Color(0xFFE8E8E8);
      fg = InavWebColors.textPrimary;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        '$count/64 LCs',
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

enum _NoteKind { normal, warning, error, success }

/// 官方 `.note`（`src/css/main.css:1293-1301`：`#fff7cd` 底 + `#ffe55f` 边框），
/// 以及本页 `<style>` 里的三个变体（warning/error/success 只改底色与左边框）。
class _Note extends StatelessWidget {
  const _Note({
    this.paragraphs = const [],
    this.enParagraphs = const [],
    this.kind = _NoteKind.normal,
    this.title,
    this.bullets,
  }) : spans = null;

  const _Note.rich({required this.spans})
      : paragraphs = const [],
        enParagraphs = const [],
        kind = _NoteKind.normal,
        title = null,
        bullets = null;

  final List<String> paragraphs;
  final List<String> enParagraphs;
  final List<_Span>? spans;
  final _NoteKind kind;
  final String? title;
  final List<String>? bullets;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color left;
    switch (kind) {
      case _NoteKind.normal:
        bg = const Color(0xFFFFF7CD);
        left = const Color(0xFFFFE55F);
        break;
      case _NoteKind.warning:
        bg = const Color(0xFFFFF3CD);
        left = const Color(0xFFFF9800);
        break;
      case _NoteKind.error:
        bg = const Color(0xFFF8D7DA);
        left = const Color(0xFFF44336);
        break;
      case _NoteKind.success:
        bg = const Color(0xFFE7F5E7);
        left = const Color(0xFF4CAF50);
        break;
    }
    final isVariant = kind != _NoteKind.normal;

    return Container(
      margin: const EdgeInsets.only(top: 3, bottom: 7),
      padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          top: const BorderSide(color: Color(0xFFFFE55F)),
          right: const BorderSide(color: Color(0xFFFFE55F)),
          bottom: const BorderSide(color: Color(0xFFFFE55F)),
          left: BorderSide(color: left, width: isVariant ? 4 : 1),
        ),
        // Flutter 不允许「圆角 + 四边颜色不一致」；官方这三个变体本来就是
        // 「1px 细框 + 4px 左侧色条」，直角反而更接近。
        borderRadius: isVariant ? null : BorderRadius.circular(3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Text(title!,
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w700)),
          if (spans != null)
            Text.rich(TextSpan(children: [
              for (final s in spans!)
                TextSpan(
                  text: s.text,
                  style: TextStyle(
                      fontWeight: s.bold ? FontWeight.w700 : FontWeight.w400),
                ),
            ]), style: const TextStyle(fontSize: 11, height: 1.5))
          else
            for (var i = 0; i < paragraphs.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  AppText.tr(paragraphs[i],
                      i < enParagraphs.length ? enParagraphs[i] : paragraphs[i]),
                  style: const TextStyle(fontSize: 11, height: 1.5),
                ),
              ),
          if (bullets != null)
            for (final b in bullets!)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('• ',
                        style: TextStyle(fontSize: 11, height: 1.5)),
                    Expanded(
                      child: Text(b,
                          style: const TextStyle(fontSize: 11, height: 1.5)),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// `_Note.rich` 的一段（官方 `javascriptBetaWarning` 里有两处 `<strong>`）。
class _Span {
  const _Span(this.text, {this.bold = false});

  final String text;
  final bool bold;
}
