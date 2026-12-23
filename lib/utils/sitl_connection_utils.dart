import '../services/connection_service.dart';
import '../services/sitl_launcher_service.dart';
import '../services/storage_service.dart';
import '../utils/app_text.dart';

/// 是否为本地 SITL / 回环仿真链路（主地图在无 GPS 星数时仍应显示飞机）。
bool isLocalSitlOrSimulationLink(ConnectionService cs) {
  if (SitlLauncherService.instance.isRunning) return true;
  if (!cs.isConnected) return false;
  switch (cs.currentType) {
    case ConnectionType.udp:
      final s = StorageService().loadUdpSettings();
      return s['isServerMode'] == true;
    case ConnectionType.tcp:
      final s = StorageService().loadTcpSettings();
      final host = (s['host'] as String? ?? '').trim().toLowerCase();
      return host == '127.0.0.1' ||
          host == 'localhost' ||
          host == '0.0.0.0';
    default:
      return false;
  }
}

/// 是否为 USB/蓝牙/4G 等物理链路（启动 SITL 前应提示断开）。
bool isPhysicalFcConnection(ConnectionType type) {
  switch (type) {
    case ConnectionType.usb:
    case ConnectionType.bluetooth:
    case ConnectionType.dtuCloud:
    case ConnectionType.mavlinkRemote:
      return true;
    default:
      return false;
  }
}

/// 当前是否连着真机物理链路（USB/蓝牙/4G 等；本地 TCP SITL 不算）。
bool hasPhysicalFcLink(ConnectionService cs) {
  if (!cs.isConnected) return false;
  return isPhysicalFcConnection(cs.currentType);
}

/// 物理链路的简短中文描述，用于确认弹窗。
String physicalFcLinkLabel(ConnectionService cs) {
  switch (cs.currentType) {
    case ConnectionType.usb:
      return 'USB';
    case ConnectionType.bluetooth:
      return AppText.ui('蓝牙');
    case ConnectionType.dtuCloud:
      return AppText.ui('4G 数传');
    case ConnectionType.mavlinkRemote:
      return AppText.ui('远程协助');
    default:
      return cs.currentType.name;
  }
}
