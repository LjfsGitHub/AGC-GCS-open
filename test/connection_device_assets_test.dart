import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 守门测试：设备演示动图必须是「按显示尺寸压过的动画 WebP」。
///
/// 背景：这些图在 `connection_settings_screen` 里只按 148px 渲染，但历史素材
/// 是 1080×1080 的 GIF（6 张合计 30MB，且 GIF 已压缩、APK 里一分都压不掉）。
/// 2026-11-11 统一转成 540 宽动画 WebP（合计约 4.9MB）。原始 GIF 备份在
/// `backups/connection-devices-gif1080-20261111/`，不进包。
void main() {
  final dir = Directory('assets/images/connection_devices');

  const expected = <String>[
    'WYNH-MLRS-SPP.57.webp',
    'aet_405a_spp.webp',
    'aet_h743_air.webp',
    'aet_h743_spp.webp',
    'aet_u7.webp',
  ];

  test('设备演示动图齐全且为 webp', () {
    expect(dir.existsSync(), isTrue);
    for (final name in expected) {
      final file = File('${dir.path}/$name');
      expect(file.existsSync(), isTrue, reason: '缺少 $name');
      expect(file.lengthSync(), greaterThan(0), reason: '$name 为空');
    }
  });

  test('单张动图不超过 1.5MB（防止再塞回 1080 大图）', () {
    for (final name in expected) {
      final sizeMb = File('${dir.path}/$name').lengthSync() / 1024 / 1024;
      expect(sizeMb, lessThan(1.5), reason: '$name 为 ${sizeMb.toStringAsFixed(2)}MB');
    }
  });

  test('目录内不再残留 GIF（GIF 无法被 APK 压缩）', () {
    final gifs = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.gif'))
        .map((f) => f.path)
        .toList();
    expect(gifs, isEmpty, reason: '请改用 540 动画 WebP，原图放 backups/');
  });
}
