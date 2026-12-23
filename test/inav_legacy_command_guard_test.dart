import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/msp/msp_client.dart';

/// INAV 7.x/8.x 的「危险命令」门禁。
///
/// 实测 INAV 7.1.2（AETH743Basic）：对 `MSP2_INAV_LOGIC_CONDITIONS`(0x2022)
/// 发一条空载荷请求，飞控立刻停止回任何 MSP（USB 设备仍在，中断还活着），
/// 只能断电恢复；随即 Windows 侧 `WriteFile` 报 121，整条链路卡死，
/// 表现为「配置页全部不支持、顶栏没有数据」。
///
/// 所以 MspClient 在 firmwareMajor < 9 时必须**直接拦截、不发帧**。
void main() {
  test('INAV 7.x 拦截 0x2022 / 0x2023，且不进入发送队列', () async {
    final client = MspClient()..firmwareMajor = 7;

    await expectLater(
      client.request(code: 0x2022),
      throwsA(isA<MspException>()),
    );
    await expectLater(
      client.request(code: 0x2023),
      throwsA(isA<MspException>()),
    );
    // 被拦截的请求不应占用队列/在途槽位
    expect(client.pendingRequestCount, 0);
  });

  test('INAV 9.x 不拦截（会以未连接失败，而不是拦截错误）', () async {
    final client = MspClient()..firmwareMajor = 9;

    await expectLater(
      client.request(code: 0x2022, retries: 0),
      throwsA(predicate((e) => e.toString().contains('未连接'))),
    );
  });
}
