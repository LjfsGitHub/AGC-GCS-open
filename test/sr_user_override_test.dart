import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agc_flutter/services/storage_service.dart';

/// 用户手动设过的 SR 参数记录（2026-12-04）。
///
/// 背景：ArduPlane 的 `persist_streamrates()` 返回 true，AGC 发
/// `REQUEST_DATA_STREAM(ALL, 50)` 会被飞控 `set_and_save_ifchanged(50)`
/// 写进 EEPROM。客户把 `SR1_RAW_SENS` 改成 10，30 秒内又被改回 50，
/// 点重启还是 50 —— 表现为"设置不生效"。
///
/// 修掉 ALL 之后，自动提频（`_checkAndSetStreamRateParametersForUsbHighRate`）
/// 仍会把 SRx_EXTRA1 顶到 50，所以需要记下"这些是用户定的，别动"。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // StorageService 是单例且缓存了 _prefs 实例，所以**不能**用
  // setMockInitialValues 在中途替换存储（换掉的是新实例，单例还指着旧的）。
  // 统一在 setUp 里把目标键清空，再用 setString 注入脏数据。
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await StorageService().setString(StorageService.srUserOverrideKey, '');
  });

  group('SR 参数名判定', () {
    test('只认 SR<数字>_ 形式', () {
      expect(StorageService.isSrRateParamName('SR1_RAW_SENS'), isTrue);
      expect(StorageService.isSrRateParamName('sr0_extra1'), isTrue,
          reason: '大小写不敏感');
      expect(StorageService.isSrRateParamName('SR10_EXTRA3'), isTrue,
          reason: '端口号可能是两位数');
      expect(StorageService.isSrRateParamName('SERIAL1_BAUD'), isFalse);
      expect(StorageService.isSrRateParamName('SRV_Channels'), isFalse);
      expect(StorageService.isSrRateParamName('SR_LOCK'), isFalse);
      expect(StorageService.isSrRateParamName(''), isFalse);
    });
  });

  group('记录与读取', () {
    test('默认空集合', () {
      expect(StorageService().loadSrUserOverrides(), isEmpty);
    });

    test('登记后能读回，且统一大写、去重', () async {
      final s = StorageService();
      await s.saveSrUserOverride('SR1_RAW_SENS');
      await s.saveSrUserOverride('sr1_raw_sens');
      await s.saveSrUserOverride('SR2_EXTRA1');

      expect(s.loadSrUserOverrides(), {'SR1_RAW_SENS', 'SR2_EXTRA1'});
    });

    test('非 SR 流率参数不登记', () async {
      final s = StorageService();
      expect(await s.saveSrUserOverride('SERIAL1_BAUD'), isFalse);
      expect(await s.saveSrUserOverride('SRV_Channels'), isFalse);
      expect(s.loadSrUserOverrides(), isEmpty);
    });

    test('脏数据里的非法项会被过滤掉', () async {
      final s = StorageService();
      await s.setString(
        StorageService.srUserOverrideKey,
        'SR1_EXTRA1,bogus,,SR2_EXTRA2',
      );
      expect(s.loadSrUserOverrides(), {'SR1_EXTRA1', 'SR2_EXTRA2'});
    });

    test('写空串等于清空', () async {
      final s = StorageService();
      await s.saveSrUserOverride('SR1_RAW_SENS');
      expect(s.loadSrUserOverrides(), isNotEmpty);

      await s.setString(StorageService.srUserOverrideKey, '');
      expect(s.loadSrUserOverrides(), isEmpty);
    });
  });
}
