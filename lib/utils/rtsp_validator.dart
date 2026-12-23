import 'video_uri_validator.dart';

/// RTSP URL 校验工具（兼容旧名；新代码请用 [VideoUriValidator]）。
class RtspValidator {
  static String? validate(String? url) => VideoUriValidator.validate(url);

  static bool isValid(String? url) => VideoUriValidator.isValid(url);
}
