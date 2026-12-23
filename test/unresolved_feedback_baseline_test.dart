import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 用户未解决工单的产品基线（非 UI 点按，扫描代码确认功能未交付）。
void main() {
  late String allDart;

  setUpAll(() {
    final libDir = Directory('lib');
    if (!libDir.existsSync()) {
      fail('lib 目录不存在，请在仓库根目录运行 flutter test');
    }
    allDart = libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.readAsStringSync())
        .join('\n');
  });

  test('FB20261030-J6LM 地图尺子：lib 内无尺子功能入口', () {
    expect(allDart.contains('地图尺子'), isFalse);
    expect(allDart.contains('mapRuler'), isFalse);
    expect(allDart.contains('MapRuler'), isFalse);
  });

  test('FB20261030-UZOY 借弯：lib 内无借弯功能文案', () {
    expect(allDart.contains('借弯'), isFalse);
  });
}
