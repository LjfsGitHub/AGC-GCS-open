/// USB / UVC 本地采集 URI（Windows DirectShow / Android ahcsrc 或 usb-direct）。
class UvcVideoUri {
  UvcVideoUri._();

  static const String scheme = 'uvc';
  static const String directPlaybackPrefix = 'usb-direct:';

  static bool isDirectCaptureDeviceId(String? deviceId) {
    if (deviceId == null) return false;
    return deviceId.trim().startsWith(directPlaybackPrefix);
  }

  static bool isDirectCaptureUrl(String? url) {
    return isDirectCaptureDeviceId(parseDeviceId(url));
  }

  static String build(String deviceId) {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) {
      return '$scheme://';
    }
    return '$scheme://${Uri.encodeComponent(trimmed)}';
  }

  static String? parseDeviceId(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final trimmed = url.trim();
    if (!trimmed.toLowerCase().startsWith('$scheme://')) return null;
    final encoded = trimmed.substring('$scheme://'.length);
    if (encoded.isEmpty) return null;
    return Uri.decodeComponent(encoded);
  }

  static bool isUvcUrl(String? url) {
    if (url == null || url.trim().isEmpty) return false;
    return url.trim().toLowerCase().startsWith('$scheme://');
  }
}
