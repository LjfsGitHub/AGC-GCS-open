import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'uom_config.dart';
import 'uom_flight_checklist.dart';
import 'uom_runtime_state.dart';
import 'uom_testcase_profile.dart';
import '../../utils/app_text.dart';

class UomReportExportService {
  Future<String> exportJson({
    required UomConfig config,
    required UomTestcaseProfile profile,
    required UomRuntimeState runtime,
  }) async {
    final dir = await _ensureDir('reports');
    final timestamp = DateTime.now();
    final fileName = 'uom_joint_report_${_tsFile(timestamp)}.json';
    final file = File(p.join(dir.path, fileName));
    final payload = <String, dynamic>{
      'generatedAt': timestamp.toIso8601String(),
      'config': <String, dynamic>{
        'appId': config.appId,
        'appKeyMasked': _maskSecret(config.appKey),
        'source': config.source,
        'uasModel': config.uasModel,
        'uscCode': config.uscCode,
        'platform': config.platform,
      },
      'testcaseProfile': profile.toJson(),
      'runtime': <String, dynamic>{
        'isRunning': runtime.isRunning,
        'lastOrderId': runtime.lastOrderId,
        'successCount': runtime.successCount,
        'failedCount': runtime.failedCount,
        'consecutiveFailures': runtime.consecutiveFailures,
        'queueDepth': runtime.queueDepth,
        'lastError': runtime.lastError,
        'lastResponseCode': runtime.lastResponseCode,
        'averageSendIntervalMs': runtime.averageSendIntervalMs,
        'unknownValueRatio': runtime.unknownValueRatio,
        'maxRealtimeLagMs': runtime.maxRealtimeLagMs,
        'lastPacketHex': runtime.lastPacketHex,
        'lastSignHex': runtime.lastSignHex,
      },
    };
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      flush: true,
    );
    return file.path;
  }

  Future<String> exportMarkdown({
    required UomConfig config,
    required UomTestcaseProfile profile,
    required UomRuntimeState runtime,
  }) async {
    final dir = await _ensureDir('reports');
    final timestamp = DateTime.now();
    final fileName = 'uom_joint_report_${_tsFile(timestamp)}.md';
    final file = File(p.join(dir.path, fileName));
    final b = StringBuffer();
    b.writeln(AppText.ui('# UOM联调报告'));
    b.writeln();
    b.writeln('${AppText.ui('- 生成时间: ')}${timestamp.toIso8601String()}');
    b.writeln(
        '${AppText.ui('- 最近orderId: ')}${runtime.lastOrderId.isEmpty ? '-' : runtime.lastOrderId}');
    b.writeln('${AppText.ui('- 成功/失败: ')}${runtime.successCount}${'/'}${runtime.failedCount}');
    b.writeln('${AppText.ui('- 连续失败: ')}${runtime.consecutiveFailures}');
    b.writeln('${AppText.ui('- 补发队列深度: ')}${runtime.queueDepth}');
    b.writeln(
        '${AppText.ui('- 平均发送间隔(ms): ')}${runtime.averageSendIntervalMs.toStringAsFixed(1)}');
    b.writeln(
        '${AppText.ui('- 未知值占比: ')}${(runtime.unknownValueRatio * 100).toStringAsFixed(2)}${'%'}');
    b.writeln('${AppText.ui('- 最大实时延迟(ms): ')}${runtime.maxRealtimeLagMs}');
    b.writeln();
    b.writeln(AppText.ui('## 配置摘要'));
    b.writeln();
    b.writeln('- appId: `${config.appId}`');
    b.writeln('${AppText.ui('- appKey(掩码): `')}${_maskSecret(config.appKey)}${'`'}');
    b.writeln('- source: `${config.source}`');
    b.writeln('- uasModel: `${config.uasModel}`');
    b.writeln('- uscCode: `${config.uscCode}`');
    b.writeln('- platform: `${config.platform}`');
    b.writeln();
    b.writeln(AppText.ui('## 联调样例'));
    b.writeln();
    b.writeln('${AppText.ui('- 样例名称: `')}${profile.caseName}${'`'}');
    b.writeln('${AppText.ui('- 允许未知值占比: `')}${profile.maxUnknownRatio}${'`'}');
    b.writeln('${AppText.ui('- 允许最大发送间隔(ms): `')}${profile.maxSendIntervalMs}${'`'}');
    b.writeln('${AppText.ui('- 实时性阈值(ms): `')}${profile.maxRealtimeLagMs}${'`'}');
    b.writeln('${AppText.ui('- 单次最小航迹点数: `')}${profile.minTrackPointsPerFlight}${'`'}');
    b.writeln();
    b.writeln(AppText.ui('## 最近报文样本'));
    b.writeln();
    b.writeln(
        '- sign: `${runtime.lastSignHex.isEmpty ? '-' : runtime.lastSignHex}`');
    b.writeln();
    b.writeln('```text');
    b.writeln(
        runtime.lastPacketHex.isEmpty ? '-' : _splitHex(runtime.lastPacketHex));
    b.writeln('```');
    if (runtime.lastError.isNotEmpty) {
      b.writeln();
      b.writeln(AppText.ui('## 最近错误'));
      b.writeln();
      b.writeln('${AppText.ui('- 响应码: `')}${runtime.lastResponseCode}${'`'}');
      b.writeln('${AppText.ui('- 错误信息: `')}${runtime.lastError}${'`'}');
    }
    await file.writeAsString(b.toString(), flush: true);
    return file.path;
  }

  Future<String> exportChecklistMarkdown() async {
    final dir = await _ensureDir('checklists');
    final timestamp = DateTime.now();
    final fileName = 'uom_flight_checklist_${_tsFile(timestamp)}.md';
    final file = File(p.join(dir.path, fileName));
    await file.writeAsString(UomFlightChecklist.toMarkdown(), flush: true);
    return file.path;
  }

  Future<Directory> _ensureDir(String leaf) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'AGC', 'uom', leaf));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _maskSecret(String value) {
    final s = value.trim();
    if (s.isEmpty) return '';
    if (s.length <= 6) return '${s[0]}***${s[s.length - 1]}';
    return '${s.substring(0, 3)}***${s.substring(s.length - 3)}';
  }

  String _tsFile(DateTime t) {
    final y = t.year.toString().padLeft(4, '0');
    final m = t.month.toString().padLeft(2, '0');
    final d = t.day.toString().padLeft(2, '0');
    final h = t.hour.toString().padLeft(2, '0');
    final n = t.minute.toString().padLeft(2, '0');
    final s = t.second.toString().padLeft(2, '0');
    return '$y$m${d}_$h$n$s';
  }

  String _splitHex(String hex) {
    final cleaned = hex.replaceAll(' ', '');
    if (cleaned.isEmpty) return '';
    final out = <String>[];
    for (int i = 0; i < cleaned.length; i += 2) {
      final end = (i + 2 <= cleaned.length) ? i + 2 : cleaned.length;
      out.add(cleaned.substring(i, end));
    }
    final chunks = <String>[];
    for (int i = 0; i < out.length; i += 16) {
      final end = (i + 16 <= out.length) ? i + 16 : out.length;
      chunks.add(out.sublist(i, end).join(' '));
    }
    return chunks.join('\n');
  }
}
