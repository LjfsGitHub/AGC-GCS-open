import 'dart:io';

import 'package:agc_flutter/models/feidan_doc_catalog.dart';
import 'package:agc_flutter/services/tutorial_catalog_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final validRaw =
      File('assets/data/feidan_doc_catalog.json').readAsStringSync();

  test('parseCatalogOrNull 遇到整串 0 的坏内容返回 null', () {
    expect(parseCatalogOrNull('0' * 4096), isNull);
  });

  test('parseCatalogOrNull 能解析正常目录', () {
    expect(parseCatalogOrNull(validRaw), isA<FeidanDocCatalog>());
  });

  test('缓存被 0 填充时回退到内置目录且不把异常抛给界面', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'flutter.tutorial_catalog.raw.v1': '0' * 4096,
      'flutter.tutorial_catalog.signature.v1': 'bad-signature',
    });

    final catalog = await TutorialCatalogService.instance.loadCatalog();

    expect(catalog.books, isNotEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('flutter.tutorial_catalog.raw.v1') == '0' * 4096,
      isFalse,
      reason: '坏缓存必须被丢弃，不能留到下次启动',
    );
  });
}
