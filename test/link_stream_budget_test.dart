import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/providers/link_stream_budget.dart';

/// 消息预算的回归测试。
///
/// 这些数字不是随便定的，每一条都对应一次真机排查：
/// - BLE 20Hz 是 AET-405A-ble 实测能稳定跑到的上限（总率 42.4Hz）；
/// - iOS 的 MTU 固定 185，旧代码拿 270 当门槛，导致苹果端一直停在 4Hz；
/// - INAV 只认固定表里的 13 类消息，超出会回 UNSUPPORTED。
void main() {
  group('链路姿态频率', () {
    test('BLE payload ≥ 64 给 20Hz', () {
      expect(
        LinkStreamBudget.defaultAttitudeHz(LinkKind.ble, 512),
        20.0,
      );
      expect(
        LinkStreamBudget.defaultAttitudeHz(LinkKind.ble, 185),
        20.0,
        reason: 'iOS 固定 185，旧门槛 270 会把它误判成窄带',
      );
    });

    test('BLE payload < 64 降到 6Hz', () {
      expect(LinkStreamBudget.defaultAttitudeHz(LinkKind.ble, 23), 6.0);
    });

    test('iOS BLE 姿态封顶 10Hz，心跳 1Hz', () {
      final b = LinkStreamBudget.resolve(
        kind: LinkKind.ble,
        autopilot: 3,
        mtu: 185,
        mavType: 1,
        appleBle: true,
      );
      expect(b.plan[30], 10.0);
      expect(b.attitudeHz, 10.0);
      expect(b.plan[0], 1.0);
      expect(b.plan[33], lessThanOrEqualTo(1.0));
      expect(b.plan[74], lessThanOrEqualTo(1.0));
      expect(b.plan[62], 0.0, reason: 'NAV_CONTROLLER_OUTPUT 在 iPhone 上约 6Hz');
      expect(b.plan[87], 0.0, reason: 'POSITION_TARGET_GLOBAL_INT 同样约 6Hz');
      final loud = b.plan.entries
          .where((e) => e.key != 30 && e.value > 2)
          .map((e) => e.key)
          .toList();
      expect(loud, isEmpty, reason: 'iOS 上除姿态外不能再有高于 2Hz 的流');
    });

    test('SPP / 4G / 网络 各自档位', () {
      expect(LinkStreamBudget.defaultAttitudeHz(LinkKind.spp, 512), 12.0);
      expect(LinkStreamBudget.defaultAttitudeHz(LinkKind.dtuCloud, 512), 8.0);
      expect(LinkStreamBudget.defaultAttitudeHz(LinkKind.network, 512), 20.0);
      expect(LinkStreamBudget.defaultAttitudeHz(LinkKind.usb, 512), 50.0);
    });
  });

  group('REQUEST_DATA_STREAM 的准入', () {
    // 2026-12-04 起：任何链路都不许发。
    //
    // ArduPlane 覆盖了 persist_streamrates()=true（基类是 false），
    // handle_request_data_stream() 走的是 streamRates[i].set_and_save_ifchanged()，
    // **直接写 EEPROM**。现场：客户把 SR1_RAW_SENS 改成 10，AGC 30 秒内发
    // ALL=50 又写回 EEPROM，点重启还是 50，看起来像"设置不生效"。
    test('所有链路一律禁止（ArduPlane 会存 EEPROM）', () {
      for (final kind in [
        LinkKind.usb,
        LinkKind.ble,
        LinkKind.spp,
        LinkKind.dtuCloud,
        LinkKind.network,
      ]) {
        final b = LinkStreamBudget.resolve(kind: kind, autopilot: 3);
        expect(
          b.allowRequestDataStream,
          isFalse,
          reason: '$kind 发 ALL 会把 SR 参数写进 EEPROM，覆盖用户设置',
        );
      }
    });

    test('固定翼尤其危险：persist_streamrates 只对 ArduPlane 为 true', () {
      // 这条不是测代码分支，是把源码事实钉在测试里，防止有人"优化"回去。
      // ArduPlane/GCS_MAVLink_Plane.h: bool persist_streamrates() const override { return true; }
      // libs/GCS_MAVLink/GCS.h:        virtual bool persist_streamrates() const { return false; }
      final plane = LinkStreamBudget.resolve(
        kind: LinkKind.usb,
        autopilot: 3,
        mavType: 1,
      );
      expect(plane.allowRequestDataStream, isFalse);
    });
  });

  group('ArduPilot 计划表', () {
    final b = LinkStreamBudget.resolve(
      kind: LinkKind.ble,
      autopilot: 3,
      mtu: 512,
    );

    test('姿态用链路档位，HEARTBEAT 固定 5Hz', () {
      expect(b.plan[30], 20.0);
      expect(b.plan[0], 5.0);
    });

    test('表外的持续报文要关掉，回包不动', () {
      expect(LinkStreamBudget.shouldSilenceUnlisted(b.plan, 116), isTrue);
      expect(LinkStreamBudget.shouldSilenceUnlisted(b.plan, 62), isTrue);
      expect(LinkStreamBudget.shouldSilenceUnlisted(b.plan, 30), isFalse);
      expect(LinkStreamBudget.shouldSilenceUnlisted(b.plan, 22), isFalse);
      expect(LinkStreamBudget.shouldSilenceUnlisted(b.plan, 110), isFalse);
    });

    test('六条吃带宽的杂项必须显式关闭', () {
      for (final id in [2, 27, 29, 168, 193, 241]) {
        expect(b.plan[id], 0.0, reason: 'msgId $id 默认 12~14Hz，界面不显示');
      }
    });

    test('不能出现 110（CAMERA_TRIGGER）', () {
      expect(
        b.plan.containsKey(110),
        isFalse,
        reason: 'ArduPilot 没有 110 的 ap_message，会刷 STATUSTEXT 报错',
      );
    });
  });

  group('INAV 计划表', () {
    final b = LinkStreamBudget.resolve(
      kind: LinkKind.ble,
      autopilot: 26,
      mtu: 512,
    );

    test('裁剪掉 INAV 不认的消息', () {
      final plan = b.effectivePlan;
      expect(plan.containsKey(11020), isFalse, reason: 'AOA_SSA 是 ArduPilot 私有');
      expect(plan.containsKey(241), isFalse, reason: 'INAV 无 VIBRATION 周期消息');
      expect(plan.containsKey(193), isFalse, reason: 'INAV 无 EKF_STATUS_REPORT');
      expect(plan.containsKey(168), isFalse, reason: 'INAV 无 WIND');
    });

    test('保留 INAV 确实支持的核心消息', () {
      final plan = b.effectivePlan;
      for (final id in [0, 1, 24, 30, 33, 65, 74, 147]) {
        expect(plan.containsKey(id), isTrue, reason: 'INAV 支持 msgId $id');
      }
      expect(plan[30], 20.0);
    });

    test('acceptsMessageId 与裁剪结果一致', () {
      expect(b.acceptsMessageId(30), isTrue);
      expect(b.acceptsMessageId(11020), isFalse);
    });
  });

  group('PX4 计划表', () {
    test('不关闭私有 ID，只做轻量裁剪', () {
      final b = LinkStreamBudget.resolve(
        kind: LinkKind.ble,
        autopilot: 12,
        mtu: 512,
      );
      expect(b.plan.containsKey(11020), isFalse);
      expect(b.plan[30], 20.0);
      expect(b.plan[0], 5.0);
    });
  });

  group('ArduPilot 机型私有消息', () {
    LinkStreamBudget of(int autopilot, int mavType) =>
        LinkStreamBudget.resolve(
          kind: LinkKind.ble,
          autopilot: autopilot,
          mavType: mavType,
          mtu: 512,
        );

    test('AOA_SSA 只在固定翼/垂起下发', () {
      expect(of(3, 1).plan.containsKey(11020), isTrue,
          reason: 'MAV_TYPE_FIXED_WING 上有映射');
      expect(of(3, 19).plan.containsKey(11020), isTrue,
          reason: 'VTOL_QUADROTOR 仍走 ArduPlane 编译');
      expect(of(3, 2).plan.containsKey(11020), isFalse,
          reason: 'QUADROTOR 的 ap_message 表里没有 AOA_SSA');
      expect(of(3, 0).plan.containsKey(11020), isFalse,
          reason: '机型未知时宁可不发');
    });

    test('不含 ap_message 表里没有的 ID', () {
      final plan = of(3, 1).plan;
      for (final id in [105, 110, 111]) {
        expect(plan.containsKey(id), isFalse,
            reason: 'msgId $id 会让飞控回 No ap_message');
      }
    });
  });

  group('未知飞控', () {
    test('按 ArduPilot 处理但去掉私有 ID', () {
      final b = LinkStreamBudget.resolve(
        kind: LinkKind.ble,
        autopilot: 8, // MAV_AUTOPILOT_INVALID
      );
      expect(b.plan[30], 20.0);
      expect(b.plan.containsKey(11020), isFalse);
      expect(b.plan[241], 0.0);
      // ArduPilot 的 ap_message 表里没有这两个，下发会被回
      // 「No ap_message for mavlink id (105)/(111)」。
      expect(b.plan.containsKey(105), isFalse, reason: 'HIGHRES_IMU 不在 ap_message 表');
      expect(b.plan.containsKey(111), isFalse, reason: 'ALTITUDE 已废弃，ap_message 表无此项');
    });
  });

  group('拉参模式', () {
    test('拉参期关掉基准表里的遥测，只留 1Hz 心跳', () {
      final b = LinkStreamBudget.resolve(
        kind: LinkKind.ble,
        autopilot: 3,
        mavType: 1,
        paramLoading: true,
      );
      expect(b.plan[0], 1.0);
      expect(b.plan[30], 0.0, reason: '姿态在拉参期必须关掉');
      expect(b.plan[33], 0.0, reason: '位置不能继续按上一轮速率灌');
      expect(b.plan[74], 0.0);
      expect(b.attitudeHz, 0.0);
      expect(b.allowRequestDataStream, isFalse);
      expect(
        b.plan.values.where((hz) => hz > 0).length,
        1,
        reason: '除心跳外不应再有正向流率',
      );
    });
  });

  group('用户手动改过的 SR 参数', () {
    // 2026-12-04 李闯现场：AGC 自动把 SRx_EXTRA1 提到 50，覆盖了用户设的 10。
    test('只有 SR<数字>_ 形式的参数才算流率参数', () {
      // 光用 startsWith('SR') 不够严谨：SERVO*, SRV_* 之类并不存在，
      // 但 SR 组本身一定是 SR + 数字 + 下划线，用正则才不会误伤。
      final re = RegExp(r'^SR\d+_');
      expect(re.hasMatch('SR1_RAW_SENS'), isTrue);
      expect(re.hasMatch('SR0_EXTRA1'), isTrue);
      expect(re.hasMatch('SR10_EXTRA3'), isTrue);
      expect(re.hasMatch('SERIAL1_BAUD'), isFalse);
      expect(re.hasMatch('SRV_Channels'), isFalse);
      expect(re.hasMatch('SR_LOCK'), isFalse);
    });
  });

  group('用户手动限速', () {
    test('覆盖自动档位', () {
      final b = LinkStreamBudget.resolve(
        kind: LinkKind.ble,
        autopilot: 3,
        mtu: 512,
        overrideAttitudeHz: 10,
      );
      expect(b.attitudeHz, 10.0);
      expect(b.plan[30], 10.0);
    });
  });

  group('慢速串口（USB 转串口 + 第三方数传）', () {
    // 2026-12-01 现场：COM8 @57600 的 900M 数传被当成 USB 直连，
    // 发 REQUEST_DATA_STREAM(ALL, 50) 把链路灌满，姿态延迟 9~10s，
    // MAVFTP 26s 预算内拉不完 13KB 参数包，回退逐条后 54s 只到 16%。
    test('57600 / 115200 判为慢速，460800 与未知不算', () {
      expect(LinkStreamBudget.isSlowSerialBaud(57600), isTrue);
      expect(LinkStreamBudget.isSlowSerialBaud(115200), isTrue);
      expect(LinkStreamBudget.isSlowSerialBaud(9600), isTrue);
      expect(
        LinkStreamBudget.isSlowSerialBaud(460800),
        isFalse,
        reason: '高速口不应降频',
      );
      expect(
        LinkStreamBudget.isSlowSerialBaud(null),
        isFalse,
        reason: '拿不到波特率时按 USB CDC 直连处理，避免误伤',
      );
      expect(LinkStreamBudget.isSlowSerialBaud(0), isFalse);
    });

    test('20Hz 预算的总消息率必须落在 57600 的承载范围内', () {
      final b = LinkStreamBudget.resolve(
        kind: LinkKind.usb,
        autopilot: 3,
        mavType: 1,
        overrideAttitudeHz: 20,
      );
      final total = b.plan.values.fold<double>(0, (sum, hz) => sum + hz);
      expect(b.plan[30], 20.0);
      // 57600 8N1 ≈ 5760 B/s，一帧按 40B 估，约 144 帧/s；
      // 留出 MAVFTP 与上行的余量，预算必须压在 40 帧/s 以内。
      expect(
        total,
        lessThanOrEqualTo(40),
        reason: '总率 $total Hz 会再次把 57600 数传灌满',
      );
    });

    test('拉参期关掉基准表里的遥测，只留 1Hz 心跳', () {
      final b = LinkStreamBudget.resolve(
        kind: LinkKind.usb,
        autopilot: 3,
        mavType: 1,
        paramLoading: true,
      );
      expect(b.plan[0], 1.0);
      expect(b.plan[30], 0.0);
      expect(b.attitudeHz, 0.0);
      expect(b.plan.values.where((hz) => hz > 0).length, 1);
    });
  });
}
