/// One adjustment range row (INAV MSP_ADJUSTMENT_RANGES / MSP_SET_ADJUSTMENT_RANGE).
class InavAdjustmentRange {
  final int slotIndex;
  final int auxChannelIndex;
  final int start;
  final int end;
  final int adjustmentFunction;
  final int auxSwitchChannelIndex;

  const InavAdjustmentRange({
    required this.slotIndex,
    required this.auxChannelIndex,
    required this.start,
    required this.end,
    required this.adjustmentFunction,
    required this.auxSwitchChannelIndex,
  });

  bool get isEnabled => start != end;

  InavAdjustmentRange copyWith({
    int? slotIndex,
    int? auxChannelIndex,
    int? start,
    int? end,
    int? adjustmentFunction,
    int? auxSwitchChannelIndex,
  }) {
    return InavAdjustmentRange(
      slotIndex: slotIndex ?? this.slotIndex,
      auxChannelIndex: auxChannelIndex ?? this.auxChannelIndex,
      start: start ?? this.start,
      end: end ?? this.end,
      adjustmentFunction: adjustmentFunction ?? this.adjustmentFunction,
      auxSwitchChannelIndex:
          auxSwitchChannelIndex ?? this.auxSwitchChannelIndex,
    );
  }
}
