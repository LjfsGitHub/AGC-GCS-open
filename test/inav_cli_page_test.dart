import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/cli_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:agc_flutter/utils/inav_cli_terminal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// CLI 页（对齐官方 `tabs/cli.html` / `tabs/cli.js`）的回归测试。
///
/// 分两块：
/// 1. 纯逻辑（终端行缓冲、命令增量、历史回溯、补全缓存）——直接对着
///    `cli.js` 的行号逐条断言；
/// 2. 三端版面（390×844 / 834×1112 / 1280×800）：说明 note、终端窗、
///    输入行、九个工具条按钮必须同时在位。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('命令增量（cli.js:25-46）', () {
    test('缓冲区是命令前缀时只发剩余部分', () {
      expect(inavCliCommandFor('save\n', '# sa'), 've\n');
      expect(inavCliCommandFor('save\n', '# save'), '\n');
    });

    test('前缀不匹配时先发 DEL 再发剩余部分', () {
      // 缓冲区 `# set foo`，命令 `set bar\n` → 公共前缀 `set ` → 删 3 个字符。
      final out = inavCliCommandFor('set bar\n', '# set foo');
      expect(out, '${String.fromCharCode(127) * 3}bar\n');
    });

    test('空缓冲区原样发出', () {
      expect(inavCliCommandFor('msc\n', ''), 'msc\n');
      expect(inavCliCommandFor('msc\n', '# '), 'msc\n');
    });

    test('cls / clear 是本地清屏命令，不发给飞控', () {
      expect(inavCliIsClearCommand('cls'), isTrue);
      expect(inavCliIsClearCommand('  CLEAR '), isTrue);
      expect(inavCliIsClearCommand('clearsettings'), isFalse);
    });
  });

  group('终端行缓冲（cli.js:436-540）', () {
    /// 已进入 CLI 模式的终端（先喂一段带 `CLI` 的横幅，再清掉横幅行）。
    InavCliTerminal active() {
      final t = InavCliTerminal();
      t.feedBytes('Entering CLI Mode, type exit or CTRL-D\n'.codeUnits);
      t.clearOutput();
      return t;
    }

    test('Windows 用 LF 断行，CR 忽略', () {
      final t = InavCliTerminal(lfTerminatesLine: true);
      t.feedBytes('CLI\n'.codeUnits);
      t.clearOutput();
      t.feedBytes('# \r'.codeUnits);
      expect(t.lines, isEmpty);
      t.feedBytes('set x\n'.codeUnits);
      expect(t.lines.single.text, '# set x');
      expect(t.buffer, isEmpty);
    });

    test('非 Windows 用 CR 断行，LF 忽略', () {
      final t = InavCliTerminal(lfTerminatesLine: false);
      t.feedBytes('CLI\n'.codeUnits);
      t.clearOutput();
      t.feedBytes('# hi\n'.codeUnits);
      expect(t.lines, isEmpty);
      t.feedBytes('\r'.codeUnits);
      expect(t.lines.single.text, '# hi');
    });

    test('`### ERROR: ` 前缀的行标红（cli.js:523）', () {
      final t = active();
      t.feedBytes('### ERROR: invalid name\n'.codeUnits);
      expect(t.lines.single.isError, isTrue);
      t.feedBytes('save\n'.codeUnits);
      expect(t.lines.last.isError, isFalse);
    });

    test('退格 8 / 127 都从行缓冲删一个字符', () {
      final t = active();
      t.feedBytes('ab'.codeUnits);
      t.feed(8);
      expect(t.buffer, 'a');
      t.feedBytes('bc'.codeUnits);
      expect(t.buffer, 'abc');
      t.feed(127);
      expect(t.buffer, 'ab');
    });

    test('ESC 起头的 3 字节序列整体丢弃（cli.js:452-459）', () {
      final t = active();
      t.feedBytes([27, 91, 65]); // ESC [ A
      t.feedBytes('ok'.codeUnits);
      expect(t.buffer, 'ok');
    });

    test('提示符 `# ` 计数并可 await', () async {
      final t = active();
      t.feedBytes('# '.codeUnits);
      expect(t.promptCount, 1);
      expect(t.promptText, isEmpty);
      final waiter = t.prompts.first;
      t.feedBytes('abc\n# '.codeUnits);
      await waiter.timeout(const Duration(seconds: 1));
      expect(t.promptCount, 2);
      await t.dispose();
    });

    test('Rebooting 触发重启标记（cli.js:505-510）', () {
      final t = active();
      t.feedBytes('Rebooting'.codeUnits);
      expect(t.rebootDetected, isTrue);
    });

    test('清屏同时清掉输出历史', () {
      final t = active();
      t.feedBytes('save\n'.codeUnits);
      expect(t.outputHistory, contains('save'));
      t.clearOutput();
      expect(t.lines, isEmpty);
      expect(t.outputHistory, isEmpty);
    });

    test('本地提示行进终端但不进行缓冲', () {
      final t = active();
      t.addLocalLine('文件已保存');
      expect(t.lines.single.text, '文件已保存');
      expect(t.buffer, isEmpty);
    });

    test('进 CLI 前的横幅不进行缓冲，识别到 CLI 后 cliValid 为 true', () {
      final t = InavCliTerminal();
      t.feedBytes('Entering command line mode\n'.codeUnits);
      expect(t.buffer, isEmpty);
      expect(t.lines.single.text, 'Entering command line mode');
      // 横幅里没有 CLI 这个记号，还没进入 CLI 模式。
      expect(t.cliValid, isFalse);
      t.feedBytes('CLI\n'.codeUnits);
      expect(t.cliValid, isTrue);
    });
  });

  group('历史回溯（cli.js:376-404）', () {
    test('↑ 逐条回退，↓ 前移，越过末尾停在最后一条', () {
      final h = InavCliHistory();
      h.add('one');
      h.add('two');
      expect(h.prev(), 'two');
      expect(h.prev(), 'one');
      expect(h.prev(), 'one');
      expect(h.next(), 'one');
      expect(h.next(), 'two');
      expect(h.next(), 'two');
    });

    test('空行不污染历史', () {
      final h = InavCliHistory();
      h.add('one');
      h.add('   ');
      expect(h.length, 1);
    });
  });

  group('补全缓存（CliAutoComplete.js:94-196）', () {
    test('哨兵 → help → 哨兵 → 完成，并按前缀匹配', () {
      final c = InavCliCompletionCache(sentinel: '# 42');
      expect(c.start(), ['# 42']);
      expect(c.isBuilding, isTrue);

      // 哨兵回显 → 发 help + 哨兵
      expect(c.acceptLine('# 42'), ['help', '# 42']);
      // help 输出逐行解析命令名
      c.acceptLine('set');
      c.acceptLine('save');
      c.acceptLine('serialpassthrough');
      c.acceptLine('set');
      expect(c.isReady, isFalse);

      // 第二个哨兵 → 完成
      expect(c.acceptLine('# 42'), isEmpty);
      expect(c.isReady, isTrue);
      expect(c.commands, ['save', 'serialpassthrough', 'set']);

      expect(c.matches('sa'), ['save']);
      expect(c.matches('se').first, 'serialpassthrough');
      expect(c.matches('zzz'), isEmpty);
      expect(c.matches(''), isEmpty);
    });

    test('未开始时 acceptLine 不影响状态', () {
      final c = InavCliCompletionCache(sentinel: '# 7');
      expect(c.acceptLine('anything'), isEmpty);
      expect(c.isBuilding, isFalse);
    });
  });

  group('CLI 页三端版面', () {
    Future<void> pumpPage(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavCliPage(manageTopBarPolling: false)),
          ),
        ),
      );
      // initState 里 250ms 后发 '#'，跑掉这个定时器再断言。
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    const sizes = <String, Size>{
      '手机 390×844': Size(390, 844),
      '平板 834×1112': Size(834, 1112),
      '桌面 1280×800': Size(1280, 800),
    };

    for (final entry in sizes.entries) {
      testWidgets('${entry.key}：note + 终端 + 输入行 + 九个按钮在位',
          (tester) async {
        await pumpPage(tester, entry.value);

        // 官方 cliInfo 全文（含 `<strong>注意</strong>` 与红字 span）
        expect(find.textContaining('命令到飞控板'), findsOneWidget);

        // 终端窗（黑底）与输入行
        expect(find.byKey(const ValueKey('cli_input')), findsOneWidget);
        expect(find.byKey(const ValueKey('cli_help_icon')), findsOneWidget);

        // 九个工具条按钮（cl i.html:22-32）
        for (final key in const [
          'cli_btn_msc',
          'cli_btn_save',
          'cli_btn_exit',
          'cli_btn_diffall',
          'cli_btn_clear',
          'cli_btn_copy',
          'cli_btn_load',
          'cli_btn_savefile',
          'cli_btn_docs',
        ]) {
          expect(find.byKey(ValueKey(key)), findsOneWidget,
              reason: '$key 在 ${entry.key} 下缺失');
        }

        expect(find.byType(InavWebToolbar), findsOneWidget);
      });
    }

    testWidgets('红字 span 在说明里生效（cliInfo 的「重新启动 / 不会保存」）',
        (tester) async {
      await pumpPage(tester, const Size(1280, 900));
      final note = tester.widget<Text>(find.byWidgetPredicate((w) =>
          w is Text &&
          w.textSpan is TextSpan &&
          (w.textSpan as TextSpan).children != null &&
          (w.textSpan as TextSpan).children!.any((c) =>
              c is TextSpan && (c.text ?? '').contains('不会保存'))));
      final spans = (note.textSpan as TextSpan).children!.cast<TextSpan>();
      final red = spans.where((s) => (s.text ?? '').contains('不会保存'));
      expect(red.single.style?.color, const Color(0xFFC00000));
    });

    testWidgets('未连接时发送类按钮置灰、复制/清屏按钮也置灰', (tester) async {
      await pumpPage(tester, const Size(1280, 900));
      for (final key in const [
        'cli_btn_msc',
        'cli_btn_save',
        'cli_btn_exit',
        'cli_btn_diffall',
        'cli_btn_clear',
        'cli_btn_copy',
        'cli_btn_savefile',
      ]) {
        final button = tester.widget<TextButton>(find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(TextButton),
        ));
        expect(button.onPressed, isNull, reason: '$key 未连接时应置灰');
      }
      // 载入与文档是纯本地动作，始终可用。
      for (final key in const ['cli_btn_load', 'cli_btn_docs']) {
        final button = tester.widget<TextButton>(find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(TextButton),
        ));
        expect(button.onPressed, isNotNull, reason: '$key 应始终可用');
      }
    });

    testWidgets('↑ 键回溯历史输入（cli.js:333-345）', (tester) async {
      await pumpPage(tester, const Size(1280, 900));
      final field = find.byKey(const ValueKey('cli_input'));

      await tester.enterText(field, 'set align_mag default');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      await tester.enterText(field, '');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();

      expect(tester.widget<TextField>(field).controller!.text,
          'set align_mag default');
    });
  });
}
