class InavDataflashSummary {
  final bool ready;
  final bool supported;
  final int sectors;
  final int totalSize;
  final int usedSize;

  const InavDataflashSummary({
    required this.ready,
    required this.supported,
    required this.sectors,
    required this.totalSize,
    required this.usedSize,
  });
}

class InavSdcardSummary {
  final bool supported;
  final int state;
  final int filesystemLastError;
  final int freeSizeKb;
  final int totalSizeKb;

  const InavSdcardSummary({
    required this.supported,
    required this.state,
    required this.filesystemLastError,
    required this.freeSizeKb,
    required this.totalSizeKb,
  });
}

class InavBlackboxConfig {
  final bool supported;
  final int device;
  final int rateNum;
  final int rateDenom;
  final int includeFlags; // u32 bitmask

  const InavBlackboxConfig({
    required this.supported,
    required this.device,
    required this.rateNum,
    required this.rateDenom,
    required this.includeFlags,
  });

  InavBlackboxConfig copyWith(
      {bool? supported,
      int? device,
      int? rateNum,
      int? rateDenom,
      int? includeFlags}) {
    return InavBlackboxConfig(
      supported: supported ?? this.supported,
      device: device ?? this.device,
      rateNum: rateNum ?? this.rateNum,
      rateDenom: rateDenom ?? this.rateDenom,
      includeFlags: includeFlags ?? this.includeFlags,
    );
  }
}
