import 'app_version.dart';

class AppConfig {
  // Apply配置
  static const String appName = 'AGC GCS';
  // 单一版本来源：与 pubspec.yaml / ios Generated.xcconfig 保持一致，
  // 避免界面显示 3.0.46、安装包却是 3.0.47（Guideline 2.3 元数据不准确）。
  static const String appVersion = AppVersion.version;

  // ===== 服务端地址 =====
  //
  // 部署时把下面的 example.com 占位域名替换为自己的服务地址；
  // 使用 HTTPS 可满足 Apple ATS 与 IPv6-only 网络要求。
  static const bool useTlsApi = true;
  static const bool useTlsDtu = true;

  static const String _apiHost = 'api.example.com';
  static const String _afterSalesHost = 'after.example.com';
  static const String _dtuHost = 'dtu.example.com';

  // 服务器基地址（仅 scheme + host + port，不含 path；用于登录、用户 API、刷新 token 等）
  static const String baseUrl =
      useTlsApi ? 'https://$_apiHost' : 'http://your-api-server-ip:3000';
  // 售后服务独立地址（现为 3001；HTTPS 后由独立子域反代到 3001）
  static const String afterSalesBaseUrl = useTlsApi
      ? 'https://$_afterSalesHost'
      : 'http://your-api-server-ip:3001';

  // 4G 数传云（独立新服，登录仍走 baseUrl）
  static const String dtuCloudBaseUrl =
      useTlsDtu ? 'https://$_dtuHost' : 'http://your-dtu-server-ip';
  // TCP 中继不走 HTTP/ATS，保持 IP 直连（HTTPS 迁移不影响该通道）。
  static const String dtuRelayHost = 'your-dtu-server-ip';
  static const int dtuRelayPort = 5003;
  /// 旧版独立 :5004 中继；客户端优先走 [dtuRelayPort] 复用，保留作回退。
  static const int mavlinkRemoteRelayPort = 5004;

  static const Duration connectTimeout = Duration(seconds: 30);
  static const Duration receiveTimeout = Duration(seconds: 30);
  // UOM 网络式报送配置
  static const String uomRidEndpoint = 'https://uom.receive.caacic.cn/ridData';
  static const Duration uomSendTimeout = Duration(seconds: 5);

  // 本地存储 Key（登录相关）
  static const String keyToken = 'user_token';
  static const String keyRefreshToken = 'user_refresh_token';
  static const String keyUserInfo = 'user_info';
  static const String keyTokenExpiry = 'user_token_expiry';

  /// 未登录时使用元气 API 的匿名访客 id（持久化，与账号无关；clearAuth 不删除）
  static const String keyYuanqiAnonymousVisitorBizId =
      'yuanqi_anonymous_visitor_biz_id';
  static const String keyTheme = 'theme_mode';

  // 天地图配置
  // 天地图密钥 - 与原 Android 工程保持一致
  // 申请地址：https://lbs.tianditu.gov.cn/home.html
  // 详细步骤请查看：docs/TIANDITU_KEY_GUIDE.md
  static const String tiandituKey = 'YOUR_TIANDITU_KEY';

  // 地图图层类型：0=影像图, 1=矢量图
  static const int defaultMapLayerType = 0; // 默认使用天地图影像图（主界面 2D/3D 一致）

  /// 在线瓦片源原生最大级别（天地图/高德/谷歌一般为 18）。
  static const int mapTileNativeMaxZoom = 18;

  /// 地图交互允许的最大缩放（超过 [mapTileNativeMaxZoom] 时拉伸最高级瓦片，便于精细查看/编辑航点）。
  static const double mapInteractionMaxZoom = 22.0;

  // Google Maps 配置
  // 注意：当前实现使用公开的瓦片服务，不需要 API key 也能工作
  // 但如果需要更稳定的服务，建议申请 Google Maps API key
  // 申请地址：https://console.cloud.google.com/google/maps-apis
  // 详细申请步骤请查看：GOOGLE_MAPS_API_KEY_GUIDE.md
  // 需要启用 "Maps Static API" 或使用官方 Maps SDK
  // 当前使用的瓦片 URL 格式不需要 API key，但如果 Google 改变政策可能需要调整
  static const String? googleMapsApiKey = null; // 可以在这里填入您的 API key（如果需要）

  // Apply更新配置
  // 使用UpdateInfo_平台.json文件检查更新
  // 格式参考：docs/UpdateInfo.json格式说明.md
  // 各平台UpdateInfo.json文件路径（文件名包含平台标识）
  static const String updateInfoUrlAndroid =
      'https://download.example.com/AGC/Android/UpdateInfo_Android.json';
  static const String updateInfoUrlWindows =
      'https://download.example.com/AGC/Windows/UpdateInfo_Windows.json';
  static const String updateInfoUrlIOS =
      'https://download.example.com/AGC/IOS/UpdateInfo_IOS.json';

  /// 飞蛋文档中心书籍列表入口（App 后台直接抓取，不经 CDN）
  static const String docCenterBooksUrl =
      'https://doc.example.com/books';

  // 获取当前平台的UpdateInfo.json URL
  static String getUpdateInfoUrl(String platform) {
    switch (platform) {
      case 'android':
        return updateInfoUrlAndroid;
      case 'windows':
        return updateInfoUrlWindows;
      case 'ios':
        return updateInfoUrlIOS;
      default:
        return updateInfoUrlAndroid; // 默认使用Android
    }
  }

  // 是否启用自动更新检查（每次启动时检查）
  static const bool enableAutoUpdateCheck = true;

  // 腾讯云智能体开发平台API配置
  // 注意：当前配置在 yuanqi_api_service.dart 中直接定义
  // 如需修改，请编辑 lib/services/ai_assistant/yuanqi_api_service.dart
  static const String yuanqiApiUrl =
      'https://wss.lke.cloud.tencent.com/v1/qbot/chat/sse';
  static const String yuanqiBotAppKey = 'YOUR_YUANQI_BOT_APP_KEY';

  // Parameter configuration云端分享：与 baseUrl 同源，配置 API 基地址为 baseUrl + /config
  // 配置存储逻辑路径：用于拼出请求 path（如 AET/Config/固定翼/...），非服务器 URL 路径，也非后端磁盘路径
  static const String paramConfigUploadPath = 'AET/Config';

  /// 配置分享接口的应用标识：部署时与服务端约定一致，请求头 X-AGC-App-Key
  static const String paramConfigAppKey = 'YOUR_PARAM_CONFIG_APP_KEY';
}
