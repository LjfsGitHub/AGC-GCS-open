import 'package:agc_flutter/utils/reboot_outcome.dart';
import 'package:flutter_test/flutter_test.dart';

/// 模拟测试：重启命令结果判定。
///
/// 复现视频中的问题：写失败后飞控其实已经重启、链路短暂断开又快速重连，
//  旧逻辑只在 1.5s 后采样一次，若采样点落在重连之后就会误判为"发送失败"。
void main() {
  group('RebootOutcome.commandTookEffect 基本判定', () {
    test('命令写入成功即判定生效，不依赖链路采样', () {
      expect(
        RebootOutcome.commandTookEffect(
          commandSent: true,
          linkConnectedSamples: const [true, true, true],
        ),
        isTrue,
      );
      expect(
        RebootOutcome.commandTookEffect(
          commandSent: true,
          linkConnectedSamples: const [],
        ),
        isTrue,
      );
    });

    test('写入失败且窗口内链路始终连接 → 判定未生效', () {
      expect(
        RebootOutcome.commandTookEffect(
          commandSent: false,
          linkConnectedSamples:
              List<bool>.filled(RebootOutcome.observeSamples, true),
        ),
        isFalse,
      );
    });

    test('写入失败但窗口内链路曾断开 → 判定生效', () {
      expect(
        RebootOutcome.commandTookEffect(
          commandSent: false,
          linkConnectedSamples: const [true, true, false, true, true],
        ),
        isTrue,
      );
    });

    test('空采样序列且未写入成功 → 判定未生效', () {
      expect(
        RebootOutcome.commandTookEffect(
          commandSent: false,
          linkConnectedSamples: const [],
        ),
        isFalse,
      );
    });
  });

  group('模拟视频场景：飞控重启后 USB 短暂断开又快速重连', () {
    // 链路在 t=1000ms 断开、t=1200ms 重连；窗口采样在 250/500/.../2000ms。
    bool linkConnectedAt(int ms) => !(ms >= 1000 && ms < 1200);

    final newSampleTimes = List<int>.generate(
      RebootOutcome.observeSamples,
      (i) => (i + 1) * RebootOutcome.observeInterval.inMilliseconds,
    );

    test('旧逻辑：1.5s 单点采样落在重连之后，误判为发送失败', () {
      // 旧实现：await 1500ms 后只检查一次 isConnected。
      final connectedAt1500 = linkConnectedAt(1500);
      final oldVerdict = connectedAt1500; // connected==true → 判失败
      expect(connectedAt1500, isTrue, reason: '1.5s 时链路已重连');
      expect(oldVerdict, isTrue, reason: '旧逻辑因此认为"链路仍连接，命令未生效"');
    });

    test('新逻辑：窗口内捕获到断开瞬间，正确判定已重启', () {
      final samples = newSampleTimes.map(linkConnectedAt).toList();
      // 采样序列中确实出现过 false（断开被捕获）。
      expect(samples.contains(false), isTrue);
      expect(
        RebootOutcome.commandTookEffect(
          commandSent: false,
          linkConnectedSamples: samples,
        ),
        isTrue,
        reason: '新逻辑判定飞控已进入重启，不再弹"发送失败"',
      );
    });

    test('真·失败场景仍被正确识别：窗口内链路始终连接', () {
      // 命令确实没发出、飞控没重启，链路全程保持连接。
      final alwaysConnected =
          List<bool>.filled(RebootOutcome.observeSamples, true);
      expect(
        RebootOutcome.commandTookEffect(
          commandSent: false,
          linkConnectedSamples: alwaysConnected,
        ),
        isFalse,
        reason: '链路从未断开，判定命令未生效（保留安全边界）',
      );
    });
  });
}
