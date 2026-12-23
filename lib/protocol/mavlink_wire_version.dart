/// MAVLink framing version used on the current connection.
enum MavlinkWireVersion {
  unknown,
  v1,
  v2,
}

/// Tracks the most recently observed valid MAVLink frame version.
///
/// A new connection starts unknown, but v1 is used as the compatibility
/// default until a valid inbound MAVLink frame establishes the wire version.
class MavlinkWireVersionTracker {
  MavlinkWireVersion _current = MavlinkWireVersion.unknown;

  MavlinkWireVersion get current => _current;

  MavlinkWireVersion get effective =>
      _current == MavlinkWireVersion.v2
          ? MavlinkWireVersion.v2
          : MavlinkWireVersion.v1;

  void observe(MavlinkWireVersion version) {
    if (version == MavlinkWireVersion.v1 ||
        version == MavlinkWireVersion.v2) {
      _current = version;
    }
  }

  void reset() {
    _current = MavlinkWireVersion.unknown;
  }
}
