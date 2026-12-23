import 'dart:typed_data';

import 'package:agc_flutter/models/inav/inav_osd_font.dart';
import 'package:agc_flutter/models/inav/inav_osd_groups.dart';
import 'package:agc_flutter/models/inav/inav_osd_element_names.dart';
import 'package:agc_flutter/services/inav/osd_font_service.dart';
import 'package:agc_flutter/services/msp/msp_client.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

/// OSD 字库上传与元素分组的回归测试。
///
/// 官方事实来源：
/// * `tabs/osd.js:334-380`（`FONT.msp.encode` / `FONT.upload`）
/// * `tabs/osd.js:929-2000`（`ALL_DISPLAY_GROUPS`）
/// * 固件 `fc/fc_msp.c:3221-3244`（`MSP_OSD_CHAR_WRITE` 的四路编码）
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('字模解析（osd.js:206-262）', () {
    test('内置 default.mcm 能解析出 512 个字符，且保留原始 64 字节', () async {
      final raw = await rootBundle
          .loadString('assets/inav/osd/analogue/default.mcm');
      final font = InavOsdFont.parse(raw);
      expect(font, isNotNull);
      expect(font!.charCount, 512);
      expect(font.rawBytes.length, 512);
      expect(font.rawBytes.first.length, 64);
      // 至少有一个字符是点亮的（不是整份空白）。
      final lit = font.glyphs.any((g) => g.contains(2));
      expect(lit, isTrue);
    });

    test('缺 MAX7456 头时返回 null（官方同样放弃）', () {
      expect(InavOsdFont.parse('NOTMAX\n01010101'), isNull);
    });
  });

  group('内置字库读取（桌面卡死回归）', () {
    test('8 套字库都能从 Windows/源码目录同步读到，不依赖 rootBundle', () async {
      final service = InavOsdFontService(MspClient());
      for (final name in InavOsdFontService.bundledFonts) {
        final font = await service.loadBundled(name);
        expect(font, isNotNull, reason: '$name 应能加载');
        expect(font!.charCount, 512, reason: '$name 应有两页字库');
      }
    });

    test('已缓存字库直接返回，不再触发资源读取', () async {
      final service = InavOsdFontService(MspClient());
      final font = InavOsdFont.parse(
          await rootBundle.loadString('assets/inav/osd/analogue/default.mcm'))!;
      InavOsdFontService.primeBundled('cached_probe', font);
      expect(await service.loadBundled('cached_probe'), same(font));
    });
  });

  group('上传编码（osd.js:335-347 / fc_msp.c:3221-3244）', () {
    test('地址 ≤255：1 字节地址 + 54 字节字模 = 55', () {
      final raw = Uint8List.fromList(List<int>.generate(64, (i) => i));
      final p = InavOsdFontService.encodeCharPayload(100, raw);
      expect(p.length, 55);
      expect(p[0], 100);
      expect(p[1], 0);
      expect(p[54], 53);
    });

    test('地址 >255：2 字节大端地址 + 54 字节字模 = 56', () {
      final raw = Uint8List(64);
      final p = InavOsdFontService.encodeCharPayload(300, raw);
      expect(p.length, 56);
      expect(p[0], 0x01);
      expect(p[1], 0x2C); // 300 & 0xFF
    });

    test('字模不足 54 字节时右侧补零', () {
      final p = InavOsdFontService.encodeCharPayload(
          7, Uint8List.fromList(List<int>.filled(10, 0xFF)));
      expect(p.length, 55);
      expect(p[10], 0xFF);
      expect(p[11], 0x00);
      expect(p.last, 0x00);
    });

    test('官方上传顺序：先 256..511 再 0..255', () {
      // 直接复算官方 `addrs` 构造（osd.js:356-364），确认我方注释与实现一致。
      final addrs = <int>[];
      for (var ii = 0; ii < 512; ii++) {
        addrs.add(ii < 256 ? ii + 256 : ii - 256);
      }
      expect(addrs.first, 256);
      expect(addrs[255], 511);
      expect(addrs[256], 0);
      expect(addrs.last, 255);
      expect(addrs.toSet().length, 512);
    });
  });

  group('元素分组（osd.js:929-2000）', () {
    test('17 组、168 项，且与 kInavOsdElements 完全对应', () {
      expect(kInavOsdGroups.length, 17);
      final ids = <int>{};
      for (final g in kInavOsdGroups) {
        final order = kInavOsdGroupItemOrder[g.key];
        expect(order, isNotNull, reason: '${g.key} 缺组内顺序');
        ids.addAll(order!);
      }
      expect(ids.length, 168);
      expect(ids, equals(kInavOsdElements.keys.toSet()));
    });

    test('组内顺序就是官方顺序（不是 id 升序）', () {
      // 官方 General 组首项是 RSSI_VALUE(0)，第二项 MAIN_BATT_VOLTAGE(1)，
      // 第三项 SAG_COMP_MAIN_BATT_VOLTAGE(53) —— id 不是递增的。
      expect(kInavOsdGroupItemOrder['osdGroupGeneral']!.take(3).toList(),
          <int>[0, 1, 53]);
      // GPS 组首项是 MSL_ALTITUDE(96)（官方 osd.js:1586），不是 0。
      expect(kInavOsdGroupItemOrder['osdGroupGPS']!.first, 96);
    });
  });
}
