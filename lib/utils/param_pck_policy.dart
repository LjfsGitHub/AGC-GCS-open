import 'dart:math' as math;

/// 参数整包（MAVFTP `@PARAM/param.pck`）的链路策略。
///
/// 口径：**所有端、所有连接方式都优先走整包**；逐条 `PARAM_REQUEST_LIST`
/// 只在整包确实拉不下来时兜底。
///
/// 单包尺寸的推导——一次 MAVFTP `ReadFile` 往返有三层封装：
///
/// ```
///   ATT 通知          ┌───────────────────────────────┐
///   MTU-3 字节   ←    │ 4 字节 FTP 头 + readSize 数据  │
///                     └───────────────────────────────┘
///                     再包一层 MAVLink v2 帧：+12 字节
/// ```
///
/// 即 `readSize + 4 + 12 <= MTU - 3`。
///
/// 早期按「FTP 上限 251 字节数据」的最坏情况写成 `MTU >= 270` 才允许整包，
/// 把 iOS（CoreBluetooth 固定 185）和 Windows（win_ble 报不出 MTU）
/// 整条通道挡死，只剩安卓和有线在拉参数文件。
/// 现在改成「按链路给 readSize，MTU 只用于必要时收窄」，不再当准入门槛。
enum ParamPckLink {
  /// USB 串口 / TCP / UDP / 4G DTU：不经过 BLE 分片，按 FTP 上限走。
  wired,

  /// 经典蓝牙 SPP：RFCOMM 单帧 990 字节，链路自身有流控，
  /// 取 96 兼顾往返次数与模块 UART 缓冲。
  classicBt,

  /// BLE（Android / iOS / macOS / Windows win_ble）。
  ble,
}

abstract final class ParamPckPolicy {
  ParamPckPolicy._();

  /// 有线 / 网络链路的读块。FTP 协议单包数据上限 251，
  /// 留出余量取 239（历史实测值，勿改）。
  static const int wiredReadSize = 239;

  /// 经典蓝牙 SPP 的读块。
  static const int classicBtReadSize = 96;

  /// BLE 实测最优读块（小米 Pad / AET-405A-ble）。
  ///
  /// 这个值是给 **burst** 用的：burst 是飞控按串口带宽 1/3 猛推，
  /// 包越大越容易压满模块的 UART→BLE 缓冲（实测 80B 起重传暴增）。
  /// iOS 走的是客户端节奏的流水线读，不受这个限制，见
  /// [appleBlePreferredReadSize]。
  static const int blePreferredReadSize = 48;

  /// Apple BLE（iOS / macOS）走流水线读时的读块。
  ///
  /// CoreBluetooth 的 MTU 固定 185（payload 182），一帧通知的上限是
  /// `185 - 27 = 158`。这里取 96（整帧 120 字节）而不是贴着 158：
  /// 模块固件对「大于 64 字节的通知」的处理没有统一保证，先留一倍余量；
  /// 真机确认稳定后可再提到 128。
  ///
  /// 只对 [ParamPckLink.ble] + Apple 生效；Android 仍走 burst + 48。
  static const int appleBlePreferredReadSize = 96;

  /// 一次 `ReadFile` 往返里，除数据外的固定开销：
  /// 12（FTP 头：seq2 + session1 + opcode1 + size1 + req_opcode1 +
  /// burst_complete1 + padding1 + offset4）+ 12（MAVLink v2 帧）
  /// + 3（ATT 头）。
  ///
  /// 早期写成 19（把 FTP 头当成 4 字节），会**高估**一帧能装多少数据，
  /// 让读块在小 MTU 链路上超出单帧通知上限。
  static const int perFrameOverhead = 27;

  /// 低于这个读块就没有意义：一包只搬十几字节，不如逐条。
  static const int minUsefulReadSize = 16;

  /// 小于这个值就不是「协商到的 MTU」，而是插件 23/未上报的兜底值。
  ///
  /// 与 `ConnectionService.bleMeasuredMtu` 的判据保持一致。
  /// 注意它只判断「值可不可信」，不是容量门槛 —— 容量由
  /// [perFrameOverhead] 单独算。
  static const int _minMeasuredMtu = 35;

  /// 单次 `ReadFile` 的 size。
  ///
  /// [mtu] 为 null 表示这条链路报不出协商值（Windows win_ble 未上报，
  /// 或 BLE 刚连上还没收到 MTU 事件）。此时按已验证的 48 走：
  /// 64 字节的帧由模块按协商 MTU 自行分片，BLE-UART 是字节流，不会丢数据。
  ///
  /// [appleBle]：iOS / macOS 的 CoreBluetooth 链路。MTU 已知时按
  /// 「一帧通知装得下」放大到 [appleBlePreferredReadSize]（实测最优 48
  /// 对 Apple 太保守：iOS 每次写都要等一个连接事件，往返次数就是成本）。
  static int readSizeFor(
    ParamPckLink link, {
    int? mtu,
    bool appleBle = false,
  }) {
    switch (link) {
      case ParamPckLink.wired:
        return wiredReadSize;
      case ParamPckLink.classicBt:
        return classicBtReadSize;
      case ParamPckLink.ble:
        final preferred =
            appleBle ? appleBlePreferredReadSize : blePreferredReadSize;
        if (mtu == null || mtu < _minMeasuredMtu) {
          // 拿不到 / 不可信的 MTU：按已验证值走，不再拒绝整包。
          return blePreferredReadSize;
        }
        final capacity = mtu - perFrameOverhead;
        if (capacity <= minUsefulReadSize) return minUsefulReadSize;
        return math.min(preferred, capacity);
    }
  }

  /// 逐次重试时的读块序列。
  ///
  /// **BLE 一律给「由大到小」的降级序列**，不再区分 MTU 是否已知：
  /// 第一次按最优值试，失败就缩小。理由来自现场：客户的 H743 模块
  /// （Android，MTU 协商正常）在 48B 下推到 42% 就彻底不推进，
  /// 换同尺寸重试只会撞同一堵墙；把包缩小让飞控自己放慢推送，
  /// 模块的 UART→BLE 桥才排得空。只有失败（attempt ≥ 2）才会用到后几档，
  /// 正常链路的第一档行为完全不变。
  ///
  /// Apple 的降级档按 96 / 64 走：它不走 burst，缩包只是为了
  /// 兼容「模块处理不了大通知」的情况。
  static List<int> readSizeTiersFor(
    ParamPckLink link, {
    int? mtu,
    bool appleBle = false,
  }) {
    final base = readSizeFor(link, mtu: mtu, appleBle: appleBle);
    if (link != ParamPckLink.ble) {
      return <int>[base];
    }
    if (appleBle) {
      return <int>[
        base,
        math.min(64, base),
        math.min(48, base),
      ];
    }
    return <int>[
      base,
      math.min(32, base),
      math.min(24, base),
    ];
  }

  /// 整包下载的总预算。
  ///
  /// 实测口径（AET-405A-ble / ArduPlane 4.6.1 / 小米 Pad，2026-12-08）：
  /// `@PARAM/param.pck?withdefaults=1` 是 **13188 字节**，BLE 上 FTP 回包
  /// 每秒只到 2~4 个 251 字节包（≈700B/s，模块 UART→BLE 桥的节拍），
  /// 单次拉完就要 **19~25s**。原来给 25s 等于零余量：只要连上时的
  /// 511 预算补发占掉几秒，或重试一轮，就必然踩线判失败
  ///（现场表现「一直转圈 → 参数文件下载失败：超过 25s 总时限」）。
  ///
  /// 2026-12-18：H743 的 param.pck 比 F405 大、BLE 丢一次响应要经过
  /// 8s 超时 + 重开 session（Reset+Open 3~6s）+ 从断点续传，45s 在
  /// 「中途丢一次」时仍然紧。提到 60s，给一次完整恢复留足余量；
  /// 真失败还有逐条兜底（有界完成，不会卡住）。
  ///
  /// [slowSerial]：USB 转串口接第三方数传（57600 及以下）。半双工 +
  /// 模块内部重传会让单包往返从 44ms 涨到 150ms 以上，13KB 整包
  /// 在 26s 内很容易踩线（现场表现就是"参数文件读取失败，已切换逐条"）。
  static Duration budgetFor(
    ParamPckLink link, {
    bool appleBle = false,
    bool slowSerial = false,
  }) {
    if (slowSerial && link == ParamPckLink.wired) {
      return const Duration(seconds: 45);
    }
    switch (link) {
      case ParamPckLink.wired:
        return const Duration(seconds: 26);
      case ParamPckLink.classicBt:
        return const Duration(seconds: 25);
      case ParamPckLink.ble:
        return const Duration(seconds: 60);
    }
  }

  /// 整包最多重下几次（丢包自愈已下沉到 burst 层，这里只兜 Open/基线失败）。
  static int fetchAttemptsFor(ParamPckLink link) {
    switch (link) {
      case ParamPckLink.wired:
        return 2;
      case ParamPckLink.classicBt:
        return 3;
      case ParamPckLink.ble:
        return 3;
    }
  }

  /// 一个字节都没收到时是否立刻放弃重试。
  ///
  /// 只有 BLE 有这个实证：AET-405A-ble 的模块在整包时会「连 ResetSessions
  /// 都不回包」，再试一次只是白等一个 requestTimeout。
  /// SPP / 有线没有这个结论，仍按 [fetchAttemptsFor] 的次数重试
  /// （SPP 首次 Open 可能受 RFCOMM 建链抖动影响，一次失败不代表不支持）。
  static bool givesUpWithoutBytes(ParamPckLink link) =>
      link == ParamPckLink.ble || link == ParamPckLink.wired;

  /// 从开始到「进入读取」的看门狗窗口。
  ///
  /// 这段包含 `ResetSessions`（无回包时最多 2×1.5s）和 `Open`（虚拟文件
  /// `@PARAM/param.pck` 要飞控现场生成，F405 上 3~6s）。
  ///
  /// 有线按现场口径收紧到 **5s**（2026-12-11 客户要求）：这批 USB 数传上
  /// 飞控压根不回 FTP，11s 的空等纯损耗；真正能跑整包的有线链路（H743 直连）
  /// 实测 564ms 就完成，5s 有十倍余量，不会误杀。
  /// 慢速串口（半双工 + 模块重传）仍给 8s，第三方便宜数传的 Open 会明显更慢。
  static Duration openGraceFor(ParamPckLink link, {bool slowSerial = false}) {
    switch (link) {
      case ParamPckLink.wired:
        return Duration(seconds: slowSerial ? 8 : 5);
      case ParamPckLink.classicBt:
        return const Duration(seconds: 14);
      case ParamPckLink.ble:
        return const Duration(seconds: 18);
    }
  }

  /// 已经开始读之后，进度停滞多久判死。
  ///
  /// 链路正常时包间隔是几十毫秒级（burst）或一个往返（流水线），连续几秒
  /// 一个字节都不涨只可能是模块 UART 缓冲打满、半双工重传卡住、或飞控那边
  /// 的 FTP 服务已经不回包。旧逻辑要等整条预算（26~45s）耗尽才回退，现场
  /// 体感就是「卡在某个百分比不动」。
  ///
  /// 2026-12-18：BLE 的判定窗口必须大于协议自身的恢复时间，否则会把正常
  /// 自愈误杀：单包 8s 超时 × 2 次重试 = 16s；响应丢了之后还要
  /// Reset(0.3s) + Open(param.pck 现场生成 3~6s) 才能从断点续传。
  /// 原来 12s 比 8s×2 还短，丢一个响应/补一个洞就会被判死。现提到 25s。
  static Duration stallGraceFor(ParamPckLink link, {bool slowSerial = false}) {
    switch (link) {
      case ParamPckLink.wired:
        return Duration(seconds: slowSerial ? 8 : 5);
      case ParamPckLink.classicBt:
        return const Duration(seconds: 9);
      case ParamPckLink.ble:
        return const Duration(seconds: 25);
    }
  }
}
