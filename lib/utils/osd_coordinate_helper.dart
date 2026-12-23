/// ArduPilot OSD 坐标辅助（与 Mission Planner OSDConfigurator 对齐）。
///
/// 飞控参数 X/Y 为「锚点坐标」；GCS 预览需按 [getXOffset] 换算视觉左边缘：
/// `visualX = paramX - xOffset`，保存时 `paramX = visualX + xOffset`。
class OsdCoordinateHelper {
  OsdCoordinateHelper._();

  /// 与 MP `ConfigOSD.OsdItemCaptionProvider.DoGetCaption` 中的 xOffset 一致。
  static int getXOffset(String itemKey) {
    switch (itemKey) {
      case 'ALTITUDE':
      case 'THROTTLE':
        return -2;
      case 'BATUSED':
      case 'BAT2USED':
      case 'HEADING':
        return -1;
      case 'HORIZON':
      case 'COMPASS':
        return 4;
      case 'SIDEBARS':
        return -4;
      default:
        return 0;
    }
  }

  static int paramToVisualX(int paramX, String itemKey) =>
      paramX - getXOffset(itemKey);

  static int visualToParamX(int visualX, String itemKey) =>
      visualX + getXOffset(itemKey);

  static String cacheKey(int screenNum, String itemKey) =>
      '$screenNum:$itemKey';

  static ({int screenNum, String itemKey})? parseCacheKey(String cacheKey) {
    final idx = cacheKey.indexOf(':');
    if (idx <= 0) return null;
    final screen = int.tryParse(cacheKey.substring(0, idx));
    if (screen == null) return null;
    return (screenNum: screen, itemKey: cacheKey.substring(idx + 1));
  }
}
