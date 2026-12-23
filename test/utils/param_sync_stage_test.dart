import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/utils/param_sync_stage.dart';

void main() {
  group('mapFtpProgressToParamProgress', () {
    test('无进度与非法值归零', () {
      expect(mapFtpProgressToParamProgress(-1), 0.0);
      expect(mapFtpProgressToParamProgress(-100), 0.0);
      expect(mapFtpProgressToParamProgress(0), 0.0);
    });

    test('按 0.95 上限线性映射', () {
      expect(mapFtpProgressToParamProgress(1), closeTo(0.0095, 1e-9));
      expect(mapFtpProgressToParamProgress(50), closeTo(0.475, 1e-9));
      expect(mapFtpProgressToParamProgress(100), closeTo(0.95, 1e-9));
    });

    test('溢出被钳到上限', () {
      expect(mapFtpProgressToParamProgress(200), 0.95);
      expect(mapFtpProgressToParamProgress(65535), 0.95);
    });

    test('映射结果恒在 0..0.95，不会误判为「已完成」', () {
      for (var percent = -5; percent <= 120; percent++) {
        final value = mapFtpProgressToParamProgress(percent);
        expect(value, greaterThanOrEqualTo(0.0));
        expect(value, lessThan(1.0));
      }
    });
  });

  group('ftpProgressPercent', () {
    test('文案百分比被钳在 0..100', () {
      expect(ftpProgressPercent(-1), 0);
      expect(ftpProgressPercent(0), 0);
      expect(ftpProgressPercent(37), 37);
      expect(ftpProgressPercent(100), 100);
      expect(ftpProgressPercent(130), 100);
    });
  });

  group('sameParamPckPayload', () {
    test('首次下载（无历史）不判定为重复', () {
      expect(sameParamPckPayload(null, Uint8List.fromList([1, 2, 3])), isFalse);
    });

    test('长度不同必然不是同一份文件', () {
      expect(
        sameParamPckPayload(
          Uint8List.fromList([1, 2]),
          Uint8List.fromList([1, 2, 3]),
        ),
        isFalse,
      );
    });

    test('逐字节一致判定为重复，早停重试', () {
      expect(
        sameParamPckPayload(
          Uint8List.fromList([0x1b, 0x67, 3, 0, 9]),
          Uint8List.fromList([0x1b, 0x67, 3, 0, 9]),
        ),
        isTrue,
      );
    });

    test('只差一个字节也要继续重试（可能是丢包空洞）', () {
      expect(
        sameParamPckPayload(
          Uint8List.fromList([1, 2, 3]),
          Uint8List.fromList([1, 0, 3]),
        ),
        isFalse,
      );
    });
  });

  group('compactParamPckError', () {
    test('空错误给出可读占位', () {
      expect(compactParamPckError(null), 'unknown error');
      expect(compactParamPckError(''), 'unknown error');
    });

    test('空白压平，便于单行告警', () {
      expect(
        compactParamPckError(StateError('FTP  burst\n  timed   out')),
        contains('FTP burst timed out'),
      );
    });

    test('超长错误截断且带省略号', () {
      final text = compactParamPckError('x' * 300, maxChars: 20);
      expect(text.length, 20);
      expect(text.endsWith('…'), isTrue);
    });
  });

  group('shouldUseFtpParamProgress', () {
    test('仅 FTP 阶段且加载中才生效', () {
      expect(
        shouldUseFtpParamProgress(ParamSyncStage.ftpDownload, true),
        isTrue,
      );
    });

    test('完成/取消后即使阶段未清也不生效', () {
      expect(
        shouldUseFtpParamProgress(ParamSyncStage.ftpDownload, false),
        isFalse,
      );
    });

    test('传统 PARAM 与空闲阶段走原逻辑', () {
      expect(shouldUseFtpParamProgress(ParamSyncStage.paramList, true), isFalse);
      expect(shouldUseFtpParamProgress(ParamSyncStage.idle, true), isFalse);
      expect(shouldUseFtpParamProgress(ParamSyncStage.idle, false), isFalse);
    });
  });
}
