class MavlinkSignatureVerifier {
  const MavlinkSignatureVerifier({
    this.enabled = false,
    this.acceptUnsigned = true,
  });

  final bool enabled;
  final bool acceptUnsigned;

  // 先保留可配置签名验证入口，后续可接入 link key / timestamp replay 校验。
  bool verify({
    required bool frameSigned,
    required List<int>? signatureBytes,
    required List<int> frameWithoutSignature,
  }) {
    if (!enabled) {
      return true;
    }
    if (!frameSigned) {
      return acceptUnsigned;
    }
    return signatureBytes != null && signatureBytes.length == 13;
  }
}
