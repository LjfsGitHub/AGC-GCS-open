import 'package:agc_flutter/utils/param_pck_policy.dart';
import 'package:flutter_test/flutter_test.dart';

/// 参数整包（`@PARAM/param.pck`）链路策略回归。
///
/// 口径：**所有端、所有连接方式都优先走整包**，逐条 PARAM_REQUEST_LIST
/// 只在整包确实拉不下来时兜底。
///
/// 历史：早期按「FTP 最多 251 字节数据」的最坏情况写成 `MTU >= 270` 才允许整包，
/// iOS（CoreBluetooth 固定 185）与 Windows（win_ble 报不出 MTU）被整条挡死，
/// 经典蓝牙则被直接跳过。现在 MTU 只用于「必要时收窄读块」。
void main() {
  group('readSizeFor', () {
    test('有线 / 网络按 FTP 上限取 239', () {
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.wired), 239);
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.wired, mtu: 23), 239);
    });

    test('经典蓝牙 SPP 取 96（不再跳过整包）', () {
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.classicBt), 96);
    });

    test('BLE 正常协商值都取最优 48', () {
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 185), 48);
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 247), 48);
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 512), 48);
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 517), 48);
    });

    test('BLE MTU 偏小时按 MTU 收窄读块，而不是放弃', () {
      // 真实开销 27（FTP 12 + MAVLink v2 12 + ATT 3）：
      // mtu 67 → 容量 64，读块 40（40+24=64）；
      // mtu 60 → 容量 57，读块 33；mtu 35 → 容量 8，退到最小可用 16。
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 67), 40);
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 60), 33);
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 35), 16);
    });

    test('BLE 报不出 MTU 时按已验证的 48 走，不再返回 0', () {
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble), 48);
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 23), 48);
      expect(ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 0), 48);
    });

    test('Apple BLE（MTU 185）取 96，一帧通知装得下', () {
      expect(
        ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 185, appleBle: true),
        96,
      );
      expect(
        ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 247, appleBle: true),
        96,
      );
      expect(
        ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 512, appleBle: true),
        96,
      );
      // 小 MTU 仍按容量收窄：67-27=40，40+24=64 <= 67-3。
      expect(
        ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 67, appleBle: true),
        40,
      );
      // MTU 不可信时回到已验证值，不硬上 96。
      expect(
        ParamPckPolicy.readSizeFor(ParamPckLink.ble, appleBle: true),
        48,
      );
      expect(
        ParamPckPolicy.readSizeFor(ParamPckLink.ble, mtu: 23, appleBle: true),
        48,
      );
    });
  });

  group('readSizeTiersFor', () {
    test('BLE 且 MTU 未知 → 48/32/24 逐级降级', () {
      expect(
        ParamPckPolicy.readSizeTiersFor(ParamPckLink.ble),
        <int>[48, 32, 24],
      );
      expect(
        ParamPckPolicy.readSizeTiersFor(ParamPckLink.ble, mtu: 23),
        <int>[48, 32, 24],
      );
    });

    test('BLE 即使测到真实 MTU 也给降级序列（失败后缩包自愈）', () {
      expect(ParamPckPolicy.readSizeTiersFor(ParamPckLink.ble, mtu: 185),
          <int>[48, 32, 24]);
      expect(ParamPckPolicy.readSizeTiersFor(ParamPckLink.ble, mtu: 512),
          <int>[48, 32, 24]);
      // 非 BLE 链路仍是单一读块（SPP/有线不存在 BLE 那套分片缓冲问题）。
      expect(ParamPckPolicy.readSizeTiersFor(ParamPckLink.wired), <int>[239]);
      expect(ParamPckPolicy.readSizeTiersFor(ParamPckLink.classicBt), <int>[96]);
    });

    test('Apple BLE 的第一档是 96，失败再缩到 64 / 48', () {
      expect(
        ParamPckPolicy.readSizeTiersFor(
          ParamPckLink.ble,
          mtu: 185,
          appleBle: true,
        ),
        <int>[96, 64, 48],
      );
      expect(
        ParamPckPolicy.readSizeTiersFor(
          ParamPckLink.ble,
          mtu: 67,
          appleBle: true,
        ),
        <int>[40, 40, 40],
      );
    });
  });

  group('预算与重试', () {
    test('BLE（含 Apple）预算 60s，SPP 25s，有线 26s', () {
      expect(
        ParamPckPolicy.budgetFor(ParamPckLink.ble, appleBle: true).inSeconds,
        60,
      );
      // 2026-12-18：H743 的 param.pck 更大，BLE 中途丢一次响应要
      // 8s 超时 + Reset/Open(3~6s) + 从断点续传，45s 不够一次完整恢复。
      expect(ParamPckPolicy.budgetFor(ParamPckLink.ble).inSeconds, 60);
      expect(ParamPckPolicy.budgetFor(ParamPckLink.classicBt).inSeconds, 25);
      expect(ParamPckPolicy.budgetFor(ParamPckLink.wired).inSeconds, 26);
    });

    test('慢链路多给一次重下机会', () {
      expect(ParamPckPolicy.fetchAttemptsFor(ParamPckLink.ble), 3);
      expect(ParamPckPolicy.fetchAttemptsFor(ParamPckLink.classicBt), 3);
      expect(ParamPckPolicy.fetchAttemptsFor(ParamPckLink.wired), 2);
    });

    test('一个字节都没收到时，BLE 与有线都提前判死', () {
      expect(ParamPckPolicy.givesUpWithoutBytes(ParamPckLink.ble), isTrue);
      // 有线/网络：逐条回退本身只要几十秒，与其再花一个窗口重试整包，
      // 不如首次零回包就切（2026-12-10 现场口径：首次失败即切）。
      expect(ParamPckPolicy.givesUpWithoutBytes(ParamPckLink.wired), isTrue);
      // SPP 仍有「首次 Open 受 RFCOMM 建链抖动影响」的结论，保留重试。
      expect(ParamPckPolicy.givesUpWithoutBytes(ParamPckLink.classicBt), isFalse);
    });

    test('看门狗窗口：有线最短，BLE 最宽松', () {
      expect(
        ParamPckPolicy.stallGraceFor(ParamPckLink.wired),
        lessThan(ParamPckPolicy.stallGraceFor(ParamPckLink.classicBt)!),
      );
      expect(
        ParamPckPolicy.stallGraceFor(ParamPckLink.classicBt)!,
        lessThan(ParamPckPolicy.stallGraceFor(ParamPckLink.ble)!),
      );
      // BLE 停滞窗口必须大于「单包 8s 超时 × 2 次重试 = 16s」并覆盖
      // Reset + Open(3~6s) 的重开续传，否则一次丢响应就被看门狗误杀。
      expect(
        ParamPckPolicy.stallGraceFor(ParamPckLink.ble)!,
        greaterThanOrEqualTo(const Duration(seconds: 20)),
      );
      // 慢速串口（半双工 + 模块重传）必须比高速口宽松，否则会误杀。
      expect(
        ParamPckPolicy.stallGraceFor(ParamPckLink.wired, slowSerial: true)! >
            ParamPckPolicy.stallGraceFor(ParamPckLink.wired)!,
        isTrue,
      );
      // 有线按现场口径：5s 没有任何 FTP 回包就直接切逐条（客户 2026-12-11 要求）。
      expect(
        ParamPckPolicy.openGraceFor(ParamPckLink.wired),
        const Duration(seconds: 5),
      );
      // 慢速串口（半双工 + 模块重传）必须比高速口宽松，否则会误杀。
      expect(
        ParamPckPolicy.openGraceFor(ParamPckLink.wired, slowSerial: true)! >
            ParamPckPolicy.openGraceFor(ParamPckLink.wired)!,
        isTrue,
      );
    });
  });
}
