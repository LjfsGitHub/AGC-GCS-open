import 'package:agc_flutter/services/msp/msp_setting_info_cache.dart';
import 'package:agc_flutter/services/msp/msp_settings_models.dart';
import 'package:flutter_test/flutter_test.dart';

/// setting 元信息持久化缓存的语义回归。
///
/// 对齐官方 `js/settingsCache.js`：缓存的是「固件不变就不会变的元信息」
/// （index / min / max / lookup / 类型 / 页组），并且**允许负缓存**——
/// 固件上不存在的 setting 记成 null，后续不再重复发 INFO 命令。
void main() {
  setUp(() {
    MspSettingInfoCache.clear();
  });

  test('元信息序列化可往返，且丢掉读到的值', () {
    const info = MspSettingInfo(
      name: 'pid_roll_p',
      pgId: 4,
      type: MspSettingType.uint8,
      mode: 1,
      min: 0,
      max: 200,
      index: 37,
      lookupValues: null,
    );
    final restored = MspSettingInfo.fromJson(info.toJson());
    expect(restored, isNotNull);
    expect(restored!.name, 'pid_roll_p');
    expect(restored.pgId, 4);
    expect(restored.type, MspSettingType.uint8);
    expect(restored.min, 0);
    expect(restored.max, 200);
    expect(restored.index, 37);
    expect(restored.isLookup, isFalse);
  });

  test('lookup 类型保留候选值顺序', () {
    const info = MspSettingInfo(
      name: 'align_mag',
      pgId: 12,
      type: MspSettingType.uint8,
      mode: 0,
      min: 0,
      max: 8,
      index: 210,
      lookupValues: ['DEFAULT', 'CW0', 'CW90'],
    );
    final restored = MspSettingInfo.fromJson(info.toJson())!;
    expect(restored.isLookup, isTrue);
    expect(restored.lookupValues, ['DEFAULT', 'CW0', 'CW90']);
  });

  test('损坏的 json 不会抛出，按未命中处理', () {
    expect(MspSettingInfo.fromJson(null), isNull);
    expect(MspSettingInfo.fromJson({'n': ''}), isNull);
    expect(MspSettingInfo.fromJson({'n': 'x', 't': 'not_a_type'}), isNull);
  });

  test('内存命中短路：put 之后 contains/get 一致', () {
    expect(MspSettingInfoCache.contains('foo'), isFalse);
    MspSettingInfoCache.put(
      'foo',
      const MspSettingInfo(
        name: 'foo',
        pgId: 1,
        type: MspSettingType.int16,
        mode: 0,
        min: -100,
        max: 100,
        index: 5,
      ),
    );
    expect(MspSettingInfoCache.contains('foo'), isTrue);
    expect(MspSettingInfoCache.get('foo')!.index, 5);
  });

  test('负缓存：put null 也算命中，避免重复发 INFO', () {
    MspSettingInfoCache.put('not_on_this_fw', null);
    expect(MspSettingInfoCache.contains('not_on_this_fw'), isTrue);
    expect(MspSettingInfoCache.get('not_on_this_fw'), isNull);
  });

  test('clear 清空内存且作用域归零', () {
    MspSettingInfoCache.put('a', null);
    expect(MspSettingInfoCache.size, 1);
    MspSettingInfoCache.clear();
    expect(MspSettingInfoCache.size, 0);
    expect(MspSettingInfoCache.scope, isNull);
  });
}
