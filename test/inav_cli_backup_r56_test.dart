import 'dart:async';
import 'dart:convert';

import 'package:agc_flutter/services/inav/inav_cli_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// R56：回收 `docs/inav_deferred.md` D-37 的备份 / 恢复两条链路。
///
/// 官方依据（只读镜像）：
/// - `tabs/firmware_flasher.html` 的 `a.backup_config` / `a.restore_config`；
/// - `js/backup_restore.js`（578 行）：进 CLI → `dump` 抓全文 → 落盘；
///   恢复时逐行写回、最后 `save`；
/// - `js/cli.js:352-361`：进 CLI 只发一个 `#`；`:508-516` 见到含 `CLI` 的横幅
///   或裸提示符即认为已进入；
/// - `js/cli.js:98-104`：进 CLI 前必须先停顶栏 MSP 轮询，否则二进制帧冲乱输出。
///
/// 未做（D-47）：官方恢复前的跨版本「迁移预览」（`firmware_flasher_restore.js`），
/// 需要改名/删除规则表，我方以「逐行 `### ERROR` 如实上报」代替。
void main() {
  group('dump 正文截取', () {
    test('去掉命令回显、注释行之后的提示符与首尾空行', () {
      const raw = 'INAV CLI\r\n'
          '# dump\r\n'
          '\r\n'
          '# version\r\n'
          'INAV/MATEKF405 8.0.0\r\n'
          '\r\n'
          '# feature\r\n'
          'FEATURE GPS\r\n'
          '\r\n'
          '# ';
      final out = cleanInavCliDump(raw);
      expect(out, startsWith('# version'));
      expect(out, contains('FEATURE GPS'));
      expect(out, isNot(contains('# dump')));
      expect(out.endsWith('\r'), isFalse);
    });

    test('没有 dump 标记时返回空串', () {
      expect(cleanInavCliDump('random text\n# '), isEmpty);
    });
  });

  group('恢复命令提取', () {
    test('丢掉空行与 # / // 注释', () {
      const text = '# backup from 8.0.0\n'
          '\n'
          'feature GPS\n'
          '// comment\n'
          'set osd_units = METRIC\n'
          '\r\n';
      expect(inavCliRestoreCommands(text),
          const ['feature GPS', 'set osd_units = METRIC']);
    });

    test('全注释文件得到空列表', () {
      expect(inavCliRestoreCommands('# only\n// notes\n\n'), isEmpty);
    });
  });

  group('InavCliBackupService', () {
    InavCliBackupService build(_FakeTransport t, {Duration? timeout}) =>
        InavCliBackupService(
          transport: t,
          timeout: timeout ?? const Duration(seconds: 2),
          pollInterval: const Duration(milliseconds: 1),
        );

    test('未连接时拒绝执行', () async {
      final t = _FakeTransport()..connected = false;
      await expectLater(
        build(t).captureDump(),
        throwsA(isA<StateError>()),
      );
    });

    test('captureDump：先发 #，再发 dump，返回正文', () async {
      final t = _FakeTransport();
      final dump = await build(t).captureDump();
      expect(t.sent.first, '#');
      expect(t.sent, contains('dump\n'));
      expect(dump, contains('INAV/MATEKF405 8.0.0'));
      expect(dump, contains('FEATURE GPS'));
      expect(dump, isNot(contains('# dump')));
    });

    test('restore：逐行发送、末尾 save、收集 ### ERROR', () async {
      final t = _FakeTransport();
      final r = await build(t).restore(
        '# backup\nfeature GPS\nset broken_thing = 1\n',
      );
      expect(r.written, 2);
      expect(r.ok, isFalse);
      expect(r.errors, isNotEmpty);
      expect(r.errors.first, contains('invalid'));
      // 两行命令 + save
      expect(t.sent.where((s) => s.endsWith('\n')).toList(),
          ['feature GPS\n', 'set broken_thing = 1\n', 'save\n']);
    });

    test('restore 全成功时 ok 为真', () async {
      final t = _FakeTransport();
      final r = await build(t).restore('feature GPS\nset osd_units = METRIC\n');
      expect(r.written, 2);
      expect(r.ok, isTrue);
      expect(r.errors, isEmpty);
    });

    test('执行期间重复调用被拒（busy 保护）', () async {
      final t = _FakeTransport();
      final svc = build(t);
      final first = svc.captureDump();
      await expectLater(svc.captureDump(), throwsA(isA<StateError>()));
      await first;
    });

    test('飞控不回提示符时超时报错', () async {
      final t = _FakeTransport()..silent = true;
      await expectLater(
        build(t, timeout: const Duration(milliseconds: 120)).captureDump(),
        throwsA(isA<StateError>()),
      );
    });
  });
}

/// 假串口：收到命令后按官方 CLI 的形状回一段文本。
class _FakeTransport implements InavCliTransport {
  final StreamController<List<int>> _ctrl =
      StreamController<List<int>>.broadcast();
  final List<String> sent = <String>[];
  bool connected = true;

  /// 完全不回应（模拟飞控无响应 / 被别的程序占着串口）。
  bool silent = false;

  @override
  bool get isConnected => connected;

  @override
  Stream<List<int>>? get dataStream => _ctrl.stream;

  @override
  void sendData(List<int> data) {
    final text = String.fromCharCodes(data);
    sent.add(text);
    if (silent) return;
    _respond(text);
  }

  void _respond(String text) {
    final cmd = text.trim();
    if (text == '#') {
      // 官方横幅里含 `CLI`，随后是提示符（`cli.js:508-516`）。
      _push('INAV MATEKF405 CLI\r\n# ');
      return;
    }
    // 飞控会把命令回显一遍（屏幕上 `# dump` 的那个 `dump` 就是回显），
    // 提示符 `# ` 是上一条留下的，所以缓冲里累积成 `# <cmd>`。
    _push('$cmd\r\n');
    if (cmd == 'dump') {
      _push('# version\r\n'
          'INAV/MATEKF405 8.0.0\r\n'
          '# feature\r\n'
          'FEATURE GPS\r\n'
          '# ');
      return;
    }
    if (cmd == 'save') {
      // save 会让飞控 Rebooting，不再回提示符。
      return;
    }
    if (cmd.contains('broken_thing')) {
      _push('### ERROR: invalid name\r\n# ');
      return;
    }
    _push('# ');
  }

  void _push(String text) => _ctrl.add(utf8.encode(text));
}
