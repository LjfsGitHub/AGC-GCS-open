// INAV 大版本支持判定回归测试。
//
// 背景：能力协商里曾用闭区间 `major >= 9 && major < 10`，
// 导致 INAV 10.x 一律落「兼容模式只读」，Mission 不可写。
// 这些测试锁住「9.x 及以上开区间」的行为，防止升级固件大版本时回归。

import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';

void main() {
  group('InavCapabilitiesProvider.isInVerifiedRange', () {
    test('7.x / 8.x 不在已验证范围', () {
      expect(InavCapabilitiesProvider.isInVerifiedRange('7.1.2'), isFalse);
      expect(InavCapabilitiesProvider.isInVerifiedRange('8.0.1'), isFalse);
    });

    test('9.x 在已验证范围', () {
      expect(InavCapabilitiesProvider.isInVerifiedRange('9.0.0'), isTrue);
      expect(InavCapabilitiesProvider.isInVerifiedRange('9.1.0'), isTrue);
    });

    test('10.x / 11.x 也在已验证范围（开区间，不再只读）', () {
      expect(InavCapabilitiesProvider.isInVerifiedRange('10.0.0'), isTrue);
      expect(InavCapabilitiesProvider.isInVerifiedRange('10.0.0-rc2'), isTrue);
      expect(InavCapabilitiesProvider.isInVerifiedRange('11.0.0'), isTrue);
    });

    test('空值 / 无法解析的版本不在已验证范围', () {
      expect(InavCapabilitiesProvider.isInVerifiedRange(null), isFalse);
      expect(InavCapabilitiesProvider.isInVerifiedRange(''), isFalse);
      expect(InavCapabilitiesProvider.isInVerifiedRange('abc'), isFalse);
    });
  });
}
