class UvcDeviceSelection {
  const UvcDeviceSelection({
    required this.playbackId,
    this.playbackCandidates = const [],
  });

  final String playbackId;
  final List<String> playbackCandidates;
}
