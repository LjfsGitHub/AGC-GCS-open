import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// iOS平台更新服务
class UpdateServiceIOS {
  /// 下载并安装更新
  /// iOS 只允许跳转 App Store。任何 `.ipa` / `itms-services` 直链都会让用户
  /// 绕过 App Store 安装新二进制，属于 Guideline 2.5.2 明确禁止的行为。
  Future<bool> downloadAndInstall(
    String downloadUrl, {
    Function(double progress)? onProgress,
  }) async {
    try {
      if (downloadUrl.contains('apps.apple.com') ||
          downloadUrl.contains('itms-apps://')) {
        return await _openAppStore(downloadUrl);
      }
      debugPrint('iOS 更新仅支持 App Store 链接，已拒绝: $downloadUrl');
      return false;
    } catch (e) {
      debugPrint('iOS更新失败: $e');
      return false;
    }
  }

  /// 打开App Store
  Future<bool> _openAppStore(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        return launched;
      }
      return false;
    } catch (e) {
      debugPrint('打开App Store失败: $e');
      return false;
    }
  }
}
