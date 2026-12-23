class RawMavFrame {
  RawMavFrame({
    required this.isMavlink2,
    required this.sequence,
    required this.systemId,
    required this.componentId,
    required this.messageId,
    required this.payload,
    required this.frameBytes,
    required this.crc,
    this.signatureBytes,
  });

  final bool isMavlink2;
  final int sequence;
  final int systemId;
  final int componentId;
  final int messageId;
  final List<int> payload;
  final List<int> frameBytes;
  final int crc;
  final List<int>? signatureBytes;
}

class MpStyleReaderStats {
  int totalFrames = 0;
  int validFrames = 0;
  int invalidFrames = 0;
  int crcFailures = 0;
  int signatureFailures = 0;
  int resyncCount = 0;
  int bytesDropped = 0;
}
