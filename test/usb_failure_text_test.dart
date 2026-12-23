import 'package:agc_flutter/screens/connection_settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';

/// 串口失败提示只展示第一句（原因），处置建议与原生错误码只进日志。
/// 依据：连接页 SnackBar 单行显示，短文案才能完整呈现。
void main() {
  group('firstSentenceOf', () {
    test('中文：截到第一个句号（含）', () {
      expect(
        firstSentenceOf('端口 COM5 被其它程序占用或无权限访问。'
            '请关闭 HiMOS、官方 INAV 配置器、串口助手等占用该口的程序后重试。'),
        '端口 COM5 被其它程序占用或无权限访问。',
      );
    });

    test('英文：截到句号 + 空格之前（含句号）', () {
      expect(
        firstSentenceOf('Port COM5 is busy or access is denied. '
            'Close HiMOS / iNav Configurator / serial monitors holding the '
            'port, then retry.'),
        'Port COM5 is busy or access is denied.',
      );
    });

    test('只有一句且带句号：原样返回', () {
      expect(
        firstSentenceOf('打开 COM3 超时（>10s）。'),
        '打开 COM3 超时（>10s）。',
      );
    });

    test('没有句号：原样返回并去掉首尾空白', () {
      expect(firstSentenceOf('  OPEN_FAILED  '), 'OPEN_FAILED');
    });

    test('数字中的小数点不当作句末', () {
      expect(
        firstSentenceOf('端口 COM1 打开失败（v1.2）。请检查线缆。'),
        '端口 COM1 打开失败（v1.2）。',
      );
      expect(
        firstSentenceOf('Baud 57600 set. Retry now.'),
        'Baud 57600 set.',
      );
    });
  });
}
