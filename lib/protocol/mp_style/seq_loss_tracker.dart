class SeqLossState {
  int? lastSeq;
  int packetsNotLost = 0;
  int packetsLost = 0;
}

class SeqLossTracker {
  final Map<String, SeqLossState> _byDevice = {};

  SeqLossState update({
    required int systemId,
    required int componentId,
    required int sequence,
  }) {
    final key = '${systemId}_$componentId';
    final state = _byDevice.putIfAbsent(key, () => SeqLossState());
    if (state.lastSeq == null) {
      state.lastSeq = sequence;
      state.packetsNotLost++;
      return state;
    }
    final expected = (state.lastSeq! + 1) & 0xFF;
    if (sequence == expected) {
      state.packetsNotLost++;
    } else {
      final loss = (sequence - expected) & 0xFF;
      state.packetsLost += loss;
      state.packetsNotLost++;
    }
    state.lastSeq = sequence;
    return state;
  }

  SeqLossState? getState(int systemId, int componentId) {
    return _byDevice['${systemId}_$componentId'];
  }

  void clear() {
    _byDevice.clear();
  }
}
