import 'dart:typed_data';

import '../../models/inav/inav_led_colors.dart';
import '../../models/inav/inav_led_strip.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavLedStripService {
  final MspClient _client;
  InavLedStripService(this._client);

  Future<List<InavLedStripLed>> loadLedStripConfigEx() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavLedStripConfigEx,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
    final d = resp.payload;
    if (d.isEmpty) return const <InavLedStripLed>[];
    if (d.length % 5 != 0) {
      throw StateError(
          'LED_STRIP_CONFIG_EX: invalid payload length=${d.length}');
    }
    final ledCount = d.length ~/ 5;
    final bd = ByteData.sublistView(d);
    final out = <InavLedStripLed>[];
    for (var i = 0; i < ledCount; i++) {
      final base = i * 5;
      final mask = bd.getUint32(base, Endian.little);
      final extra = bd.getUint8(base + 4);
      out.add(InavLedStripLed.decode(index: i, mask: mask, extra: extra));
    }
    return out;
  }

  /// 读固件的可配置颜色表（官方 `MSP_LED_COLORS`=46，V1 码，见
  /// `tabs/led_strip.js:37` 与 `inav/src/main/fc/fc_msp.c:1294-1302`）。
  ///
  /// 每项 4 字节：`h(u16 LE)` + `s(u8)` + `v(u8)`。**注意 `s` 是反向饱和度**
  /// （0 = 最饱和，255 = 全白），官方 `HsvToColor()` 先做 `1 - s/255`
  /// （`tabs/led_strip.js:1197`）。上一版这里直接 `s/255`，红色会被画成全白。
  ///
  /// 必须用 V1 帧：46 是 `msp_protocol.h:145` 的 V1 命令号，发成 V2 飞控不认。
  Future<List<InavLedHsvColor>> readLedColors({int count = 16}) async {
    final resp = await _client.request(
      code: MspCodes.mspLedColors,
      version: MspProtocolVersion.v1,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
    final d = resp.payload;
    const per = 4;
    final n = (d.length ~/ per).clamp(0, count);
    final out = <InavLedHsvColor>[];
    for (var i = 0; i < n; i++) {
      final o = i * per;
      out.add(InavLedHsvColor(
        h: (d[o] | (d[o + 1] << 8)) % 360,
        s: d[o + 2],
        v: d[o + 3],
      ));
    }
    return out;
  }

  /// 写回整张颜色表（`MSP_SET_LED_COLORS`=47，`fc_msp.c:3613-3622`）。
  ///
  /// 固件要求一次收满 `LED_CONFIGURABLE_COLOR_COUNT * 4` = 64 字节，
  /// 少一个字节就 `MSP_RESULT_ERROR`，所以不足 16 项要补齐。
  Future<void> writeLedColors(List<InavLedHsvColor> colors) async {
    final list = <InavLedHsvColor>[
      ...colors.take(16),
    ];
    while (list.length < 16) {
      list.add(InavLedHsvColor.black);
    }
    final bd = ByteData(64);
    for (var i = 0; i < 16; i++) {
      bd.setUint16(i * 4, list[i].h.clamp(0, 359), Endian.little);
      bd.setUint8(i * 4 + 2, list[i].s.clamp(0, 255));
      bd.setUint8(i * 4 + 3, list[i].v.clamp(0, 255));
    }
    await _client.request(
      code: MspCodes.mspSetLedColors,
      payload: bd.buffer.asUint8List(),
      version: MspProtocolVersion.v1,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  /// 读模式颜色表（`MSP_LED_STRIP_MODECOLOR`=127，V1 码）。
  ///
  /// 固件按 `LED_MODE_COUNT(7)×LED_DIRECTION_COUNT(6)` 再 `9` 条特殊色发送，
  /// 共 51 条 × 3 字节（`fc_msp.c:1331-1346`）。条目顺序即数据，不假设个数。
  Future<List<InavLedModeColor>> readModeColors() async {
    final resp = await _client.request(
      code: MspCodes.mspLedStripModeColor,
      version: MspProtocolVersion.v1,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
    final d = resp.payload;
    const per = 3;
    final n = d.length ~/ per;
    final out = <InavLedModeColor>[];
    for (var i = 0; i < n; i++) {
      final o = i * per;
      out.add(InavLedModeColor(
        mode: d[o],
        direction: d[o + 1],
        color: d[o + 2].clamp(0, 15),
      ));
    }
    return out;
  }

  /// 写模式颜色（`MSP_SET_LED_STRIP_MODECOLOR`=**221**，不是 128；
  /// 见 `inav/src/main/msp/msp_protocol.h:278`）。
  ///
  /// 固件一次只收 3 字节 `mode + funIdx + color`（`fc_msp.c:3660-3670`），
  /// 官方也是逐条发送（`MSPHelper.js:2932-2955`），这里保持一致。
  ///
  /// 越界调色板下标的处置（R49）：**跳过，不写**。
  ///
  /// 固件 `inav/src/main/io/ledstrip.c:1089-1090` 对
  /// `colorIndex < 0 || colorIndex >= LED_CONFIGURABLE_COLOR_COUNT(16)` 直接
  /// `return false`，`fc_msp.c:3660-3670` 把它翻成 `MSP_RESULT_ERROR`。
  /// 官方 `MSPHelper.js:2932-2955` 是**原值直发**：这条被固件丢掉，配置里
  /// 那条模式颜色保持原样。上一版把值 `clamp(0, 15)`，等于把越界值静默写成
  /// 「15 号色」（`led_strip.html:196` 的 `color-15`），与官方结果不同。
  Future<void> writeModeColors(List<InavLedModeColor> colors) async {
    for (final mc in colors) {
      if (mc.color < 0 || mc.color > 15) continue;
      await _client.request(
        code: MspCodes.mspSetLedStripModeColor,
        payload: Uint8List.fromList([mc.mode, mc.direction, mc.color]),
        version: MspProtocolVersion.v1,
        timeout: const Duration(milliseconds: 1200),
        retries: 2,
      );
    }
  }

  Future<void> setLedStripEntry(InavLedStripLed led) async {
    await _client.request(
      code: MspCodes.msp2InavSetLedStripConfigEx,
      payload: led.encodeForSet(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
  }

  Future<void> saveAll(List<InavLedStripLed> leds) async {
    for (final led in leds) {
      await setLedStripEntry(led);
    }
  }

  Future<void> commit() => _client
      .request(
        code: MspCodes.mspEepromWrite,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});

  Future<void> reboot() => _client
      .request(
        code: MspCodes.mspSetReboot,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});
}
