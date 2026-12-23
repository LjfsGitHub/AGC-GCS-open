class InavModeRange {
  final int slotIndex; // 固件内部槽位索引（MSP_SET_MODE_RANGE 的第1字节）
  final int id; // mode id from BOXIDS
  final int auxChannelIndex; // 0 = CH5
  final int start; // 900..2100
  final int end; // 900..2100

  const InavModeRange({
    required this.slotIndex,
    required this.id,
    required this.auxChannelIndex,
    required this.start,
    required this.end,
  });

  /// 空槽位判定。**不能只看 id==0**：ARM 的永久 ID 恰好就是 0
  /// （rc_modes.h / fc_msp_box.c:60），配置了 ARM 范围的槽位 id 也是 0。
  /// 固件与官方（tabs/auxiliary.js:267）判定「未使用」的依据是区间退化为 900~900。
  bool get isEmpty => id == 0 && start >= end;

  InavModeRange copyWith(
      {int? slotIndex, int? id, int? auxChannelIndex, int? start, int? end}) {
    return InavModeRange(
      slotIndex: slotIndex ?? this.slotIndex,
      id: id ?? this.id,
      auxChannelIndex: auxChannelIndex ?? this.auxChannelIndex,
      start: start ?? this.start,
      end: end ?? this.end,
    );
  }
}
