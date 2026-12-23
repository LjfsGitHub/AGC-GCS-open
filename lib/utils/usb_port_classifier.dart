/// USB 串口的物理类型判定。
///
/// ## 为什么需要分类
///
/// `ConnectionType.usb` 这个名字会骗人：它同时覆盖两种完全不同的链路。
///
/// 1. **飞控原生 USB CDC**（STM32 / RP2040 / pid.codes）—— 瓶颈是 USB 全速，
///    与“波特率”这个数字无关（CDC 忽略它），可以跑 50Hz 全流。
/// 2. **USB 转串口桥 + 数传/外设**（CP210x / CH340 / FTDI / PL2303）——
///    瓶颈是 UART，再往后还有 900M 空中链路。57600 只有约 50 帧/s 的容量。
///
/// 旧实现不区分，一律按 1 处理并发送 `REQUEST_DATA_STREAM(ALL, 50)`：
/// ArduPilot 会把每个 SR 组都重置成 50Hz（RAW_SENS 一组十几条消息），
/// 链路瞬间饱和 —— 姿态延迟 9~10 秒、MAVFTP 拉参抢不到带宽而回退逐条。
/// 2026-12-01 现场视频（COM8 @57600，微空 900 数传）完整复现。
///
/// ## 判据顺序
///
/// **VID 优先于描述**。FTDI 在 Windows 上的友好名是 “USB Serial Port”，
/// 只看描述会把它误判成 CDC；而 VID_0403 是确定无疑的 FTDI 桥。
///
/// 描述关键字只在拿不到 VID 时兜底（部分虚拟串口 / 驱动未装好）。
enum UsbPortKind {
  /// 拿不到 VID 也认不出描述：按波特率保守处理。
  unknown,

  /// 飞控原生 USB CDC：带宽充足，按高速链路处理。
  nativeCdc,

  /// USB 转串口桥：后面可能是数传，按低速链路处理。
  uartBridge,
}

abstract final class UsbPortClassifier {
  UsbPortClassifier._();

  /// USB-UART 桥芯片厂商。命中即判 [UsbPortKind.uartBridge]。
  ///
  /// 这些 VID 只会出现在“USB 转串口”芯片上，芯片后面接什么（飞控 UART、
  /// 900M 电台、GPS）无法从 USB 侧看出，按最窄的假设处理。
  static const Map<int, String> bridgeVendors = {
    0x10C4: 'Silicon Labs CP210x',
    0x1A86: 'WCH CH340/CH343/CH9102',
    0x0403: 'FTDI FT232/FT2232',
    0x067B: 'Prolific PL2303',
    0x04E2: 'Exar XR21V1410',
    0x1A61: 'QinHeng',
  };

  /// 飞控/开发板原生 USB CDC 的常见厂商。
  static const Map<int, String> nativeCdcVendors = {
    0x0483: 'STMicroelectronics STM32 VCP',
    0x1209: 'pid.codes（ArduPilot / PX4）',
    0x26AC: '3DR / Pixhawk',
    0x3162: 'Holybro',
    0x2DAE: 'Hex / ProfiCNC',
    0x2E8A: 'Raspberry Pi RP2040',
    0x1FC9: 'NXP',
    0x2B04: 'DJI',
  };

  /// 桥芯片的友好名关键字（小写匹配）。
  static const List<String> _bridgeKeywords = [
    'cp210',
    'ch340',
    'ch341',
    'ch343',
    'ch910',
    'ft232',
    'ft2232',
    'ftdi',
    'pl2303',
    'usb to uart',
    'usb-to-uart',
    'silicon labs',
    'prolific',
    'wch ',
  ];

  /// 原生 CDC 的友好名关键字（小写匹配）。
  ///
  /// “USB 串行设备”是 Windows usbser.sys 给通用 CDC 的默认名；
  /// 飞控厂商还会写 ArduPilot / PX4 / FMU / MAVLink。
  static const List<String> _nativeCdcKeywords = [
    'usb 串行设备',
    'usb serial device',
    'ardupilot',
    'px4',
    'mavlink',
    'fmu',
    'stm32',
    'virtual com port',
  ];

  /// 判定端口类型。
  ///
  /// [vendorId] / [productId] 为 0 表示没取到；[description] 是系统友好名。
  static UsbPortKind classify({
    required int vendorId,
    required int productId,
    required String description,
  }) {
    // 1) VID 最可靠：桥芯片一定是桥，飞控 CDC 一定是 CDC。
    if (vendorId > 0) {
      if (bridgeVendors.containsKey(vendorId)) {
        return UsbPortKind.uartBridge;
      }
      if (nativeCdcVendors.containsKey(vendorId)) {
        return UsbPortKind.nativeCdc;
      }
    }

    // 2) 描述兜底。桥的关键字先判，避免 “USB Serial Port” 这类
    //    FTDI 风格命名被误认成 CDC。
    final desc = description.toLowerCase();
    if (desc.isNotEmpty) {
      for (final keyword in _bridgeKeywords) {
        if (desc.contains(keyword)) return UsbPortKind.uartBridge;
      }
      for (final keyword in _nativeCdcKeywords) {
        if (desc.contains(keyword)) return UsbPortKind.nativeCdc;
      }
    }

    return UsbPortKind.unknown;
  }

  /// 从 Windows `HardwareID` / `PNPDeviceID` 里解析 VID/PID。
  ///
  /// 真实样本（开发机 2026-12-01，`Get-CimInstance Win32_PnPEntity`）：
  ///
  /// ```
  /// USB\VID_1A86&PID_7523&REV_8134   → CH340 数传（0x1A86/0x7523）
  /// USB\VID_1209&PID_5741&REV_0200   → ArduPilot 直连（0x1209/0x5741）
  /// BTHENUM\{00001101-...}           → 蓝牙串口，没有 VID/PID
  /// ```
  ///
  /// 蓝牙串口（BTHENUM）解析不到 VID/PID，返回 (0,0) —— 上层按 unknown
  /// 处理，再由波特率兜底，不会误判成飞控直连。
  static (int, int) vidPidFromHardwareIds(List<String> hardwareIds) {
    final re = RegExp(r'VID[_&]([0-9A-Fa-f]{4}).*PID[_&]([0-9A-Fa-f]{4})');
    for (final id in hardwareIds) {
      final m = re.firstMatch(id);
      if (m == null) continue;
      final vid = int.tryParse(m.group(1)!, radix: 16) ?? 0;
      final pid = int.tryParse(m.group(2)!, radix: 16) ?? 0;
      if (vid > 0 && pid > 0) return (vid, pid);
    }
    return (0, 0);
  }

  /// 日志/诊断用的可读名。
  static String labelOf(UsbPortKind kind) {
    switch (kind) {
      case UsbPortKind.nativeCdc:
        return '飞控 USB 直连';
      case UsbPortKind.uartBridge:
        return 'USB 转串口（数传/外设）';
      case UsbPortKind.unknown:
        return '未知（按波特率保守处理）';
    }
  }
}
