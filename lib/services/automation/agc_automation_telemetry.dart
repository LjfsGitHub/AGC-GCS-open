import '../../providers/telemetry_provider.dart';
import '../aet_datalink_service.dart';
import '../connection_service.dart';

/// HTTP 自动化桥：主链路遥测与飞蛋数传维护探针。
class AgcAutomationTelemetry {
  AgcAutomationTelemetry._();

  static TelemetryProvider? _telemetry;

  static void register(TelemetryProvider telemetry) {
    _telemetry ??= telemetry;
  }

  static Map<String, dynamic> mavlinkSnapshot(ConnectionService connection) {
    final tp = _telemetry;
    final td = tp?.telemetryData;
    return {
      'telemetryRegistered': tp != null,
      'connected': connection.isConnected,
      'usbDevice': connection.currentUsbDeviceName,
      'usbBaud': connection.currentUsbBaudrate,
      'connectionType': connection.currentType.toString(),
      'isClassicBluetooth': connection.isClassicBluetooth,
      'systemId': td?.systemId ?? 0,
      'componentId': td?.componentId ?? 0,
      'mavType': td?.mavType ?? 0,
      'autopilotType': td?.autopilotType ?? 0,
      'linkQualityGcs': td?.linkQualityGcs ?? 0,
      'rcChannelCount': td?.rcChannelCount ?? 0,
      'hasLikelyHeartbeat':
          (td != null && td.systemId > 0 && td.componentId > 0),
      'isLoadingParameters': tp?.isLoadingParameters ?? false,
      'parameterCount': tp?.parameterSyncTotalCount ?? 0,
      'parameterLoaded': tp?.parameterSyncLoadedCount ?? 0,
      'parametersCached': tp?.parameters.length ?? 0,
      'connectionStatus': connection.status.toString(),
    };
  }

  static Map<String, dynamic> requestParameters({bool force = true}) {
    final tp = _telemetry;
    if (tp == null) {
      return {'requested': false, 'reason': 'telemetry_not_registered'};
    }
    tp.requestParameterList(force: force);
    return {
      'requested': true,
      'isLoadingParameters': tp.isLoadingParameters,
      'parameterCount': tp.parameterSyncTotalCount ?? 0,
      'parameterLoaded': tp.parameterSyncLoadedCount ?? 0,
      'parametersCached': tp.parameters.length,
    };
  }

  static Future<Map<String, dynamic>> aetDatalinkProbe(
    ConnectionService connection, {
    bool includePeers = true,
    bool includePing = true,
  }) async {
    final svc = AetDatalinkService(connection);
    svc.setActive(true);
    final out = <String, dynamic>{
      'connected': connection.isConnected,
    };
    try {
      out['statusOk'] = await svc.refreshStatus();
      final st = svc.status;
      out['firmwareVersion'] = st?.firmwareVersion;
      out['loraMode'] = st?.loraMode;
      out['rawStatus'] = st?.rawStatusLine;
      out['lastError'] = svc.lastError;

      if (includePeers) {
        out['peersOk'] = await svc.peers();
        out['peersSummary'] = svc.status?.peersSummary;
      }
      if (includePing) {
        out['pingOk'] = await svc.ping();
        out['lastAction'] = svc.lastActionMessage;
      }
    } finally {
      svc.setActive(false);
      svc.dispose();
    }
    return out;
  }
}
