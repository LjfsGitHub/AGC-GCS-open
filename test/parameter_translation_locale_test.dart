import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/parameter_translation_service.dart';

/// 回归：翻译文件按界面语言懒加载。
///
/// 简繁两份各 ~1.3 MB，旧实现启动就把三份全解析进内存，手机端容易触发
/// LMK。现在只加载当前语言；未就绪时先返回英文，加载完成后 revision +1
/// 让界面重建。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = ParameterTranslationService.instance;

  test('繁体语言包能按需加载并返回繁体译文', () async {
    await service.ensureLoadedFor(const Locale('zh', 'TW'));
    await service.ensureLoadedFor(const Locale('zh', 'CN'));
    expect(service.isLoadedFor(const Locale('zh', 'TW')), isTrue);

    final text = service.getTranslation(
      'ACCEL_Z_D',
      'Throttle acceleration controller D gain',
      const Locale('zh', 'TW'),
      isDisplayName: true,
    );
    expect(text, isNotNull);
    expect(text, contains('增益'));
    // 简繁必须真的不同，否则等于没做繁体
    final simplified = service.getTranslation(
      'ACCEL_Z_D',
      'Throttle acceleration controller D gain',
      const Locale('zh', 'CN'),
      isDisplayName: true,
    );
    expect(simplified, isNotNull);
    expect(text, isNot(simplified));
  });

  test('同一份语言包不会重复加载', () async {
    await service.ensureLoadedFor(const Locale('zh', 'TW'));
    await service.ensureLoadedFor(const Locale('zh', 'CN'));
    final before = service.revision.value;
    await service.ensureLoadedFor(const Locale('zh', 'TW'));
    expect(service.revision.value, before);
  });

  test('英文不需要翻译文件，直接回落到 XML 原文', () async {
    expect(service.isLoadedFor(const Locale('en')), isFalse);
    final text = service.getTranslation(
      'ACCEL_Z_D',
      'Throttle acceleration controller D gain',
      const Locale('en'),
      isDisplayName: true,
    );
    expect(text, isNull);
  });

  test('zh_HK 复用简体语言包，不重复解析', () async {
    await service.ensureLoadedFor(const Locale('zh', 'CN'));
    final before = service.revision.value;

    await service.ensureLoadedFor(const Locale('zh', 'HK'));
    expect(service.revision.value, before, reason: '同一份文件不应解析两次');
    expect(
      service.getTranslation('ACCEL_Z_D', 'Throttle acceleration controller D gain',
          const Locale('zh', 'HK'),
          isDisplayName: true),
      isNotNull,
    );
  });
}
