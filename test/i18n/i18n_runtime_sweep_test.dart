import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _targetRoots = <String>[
  'lib/screens',
  'lib/widgets',
  'lib/screens/inav',
];

const _uiHints = <String>[
  'Text(',
  'SelectableText(',
  'RichText(',
  'title:',
  'subtitle:',
  'labelText:',
  'hintText:',
  'helperText:',
  'errorText:',
  'tooltip:',
  'content:',
  'SnackBar(',
  'AlertDialog(',
  'showDialog(',
  'CustomAlert.show',
  '_buildDataRow(',
];

final _stringRe = RegExp(r'''(['"])(?:(?=(\\?))\2.)*?\1''');
final _enWordRe = RegExp(r'[A-Za-z]{3,}');
final _interpolationOnlyRe = RegExp(r'^\s*(\$\{[^}]+\}|\$[A-Za-z_][A-Za-z0-9_]*)\s*$');
final _variableFormatRe = RegExp(r'^\s*[\(\)\s/$A-Za-z0-9_{}:+\-%.]+\s*$');
final _localeTextHelperRe = RegExp(
  r'''_localetext\s*\(\s*['"].+?['"]\s*,\s*['"].+?['"]\s*\)''',
  caseSensitive: false,
);
final _bilingualHelperWithContextRe = RegExp(
  r'''_[a-zA-Z0-9]+\s*\(\s*context\s*,\s*zh\s*:\s*['"].+?['"]\s*,\s*en\s*:\s*['"].+?['"]\s*\)''',
  caseSensitive: false,
);
final _bilingualHelperRe = RegExp(
  r'''_[a-zA-Z0-9]+\s*\(\s*zh\s*:\s*['"].+?['"]\s*,\s*en\s*:\s*['"].+?['"]\s*\)''',
  caseSensitive: false,
);
const _metaTerms = <String>{'name', 'value', 'label', 'message', 'title', 'content', 'allowed'};

const _technicalTerms = <String>{
  'gps',
  'rssi',
  'ekf',
  'mavlink',
  'msp',
  'udp',
  'tcp',
  'usb',
  'cli',
  'pid',
  'roll',
  'pitch',
  'yaw',
  'rth',
  'failsafe',
};

bool _isGeneratedFile(String path) =>
    path.endsWith('.g.dart') ||
    path.endsWith('.freezed.dart') ||
    path.endsWith('.gen.dart');

bool _isEnglishPhrase(String raw) {
  final text = raw.length >= 2 ? raw.substring(1, raw.length - 1) : raw;
  final stripped = text.trim();
  if (_interpolationOnlyRe.hasMatch(stripped)) return false;
  if (_metaTerms.contains(stripped.toLowerCase())) return false;
  if (stripped.contains(r'$') && _variableFormatRe.hasMatch(stripped)) return false;
  if (text.contains('localizations.')) return false;
  final words = _enWordRe
      .allMatches(text)
      .map((m) => m.group(0)!.toLowerCase())
      .toList();
  if (words.isEmpty) return false;
  return words.any((w) => !_technicalTerms.contains(w));
}

List<FileSystemEntity> _collectTargets() {
  final out = <FileSystemEntity>[];
  for (final root in _targetRoots) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    out.addAll(
      dir.listSync(recursive: true).where(
            (e) => e is File && e.path.endsWith('.dart') && !_isGeneratedFile(e.path),
          ),
    );
  }
  return out;
}

Map<String, dynamic> _scanFile(File file) {
  final lines = file.readAsLinesSync();
  final findings = <Map<String, dynamic>>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.trim().isEmpty || line.contains('i18n:ignore')) continue;
    final window = lines.sublist(i, (i + 3).clamp(0, lines.length));
    final windowText = window.join('\n');
    final lowerWindow = windowText.toLowerCase();
    if (_localeTextHelperRe.hasMatch(windowText) ||
        _bilingualHelperWithContextRe.hasMatch(windowText) ||
        _bilingualHelperRe.hasMatch(windowText)) {
      continue;
    }
    final hasBilingualHelper = (lowerWindow.contains('_t(') ||
            lowerWindow.contains('_te(') ||
            lowerWindow.contains('_tt(') ||
            lowerWindow.contains('_tg(') ||
            lowerWindow.contains('_tm(') ||
            lowerWindow.contains('_localetext(')) &&
        lowerWindow.contains('zh:') &&
        lowerWindow.contains('en:');
    if (hasBilingualHelper) continue;
    final hasHint = _uiHints.any((hint) => windowText.contains(hint));
    if (!hasHint) continue;

    final segments =
        _stringRe.allMatches(windowText).map((m) => m.group(0)!).toList();
    for (final segment in segments) {
      if (!_isEnglishPhrase(segment)) continue;
      findings.add({
        'line': i + 1,
        'segment': segment,
        'code': line.trim(),
      });
    }
  }
  return {
    'path': file.path.replaceAll('\\', '/'),
    'findings': findings,
  };
}

void main() {
  test('zh locale runtime sweep report', () {
    final entities = _collectTargets();
    final fileResults = <Map<String, dynamic>>[];
    var totalFindings = 0;
    for (final e in entities) {
      final result = _scanFile(e as File);
      final findings = (result['findings'] as List).length;
      totalFindings += findings;
      if (findings > 0) {
        fileResults.add(result);
      }
    }

    final report = <String, dynamic>{
      'type': 'i18n_runtime_sweep',
      'locale': 'zh',
      'scanned_files': entities.length,
      'files_with_findings': fileResults.length,
      'total_findings': totalFindings,
      'findings': fileResults,
    };

    final outDir = Directory('reports');
    if (!outDir.existsSync()) {
      outDir.createSync(recursive: true);
    }
    final outFile = File('reports/i18n_runtime_report.json');
    outFile.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(report),
      flush: true,
    );

    final shouldFail = Platform.environment['I18N_RUNTIME_FAIL_ON_FINDINGS'] == '1';
    if (shouldFail && totalFindings > 0) {
      fail('i18n runtime sweep found $totalFindings findings.');
    }

    expect(outFile.existsSync(), isTrue);
  });
}
