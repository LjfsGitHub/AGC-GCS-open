import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/telemetry_provider.dart';
import '../utils/vehicle_type_detector.dart';
import 'flight_mode_dialog.dart';
import '../utils/app_text.dart';

class TelemetryPanel extends StatelessWidget {
  const TelemetryPanel({super.key});

  bool _isZh(BuildContext context) =>
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

  String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, _TelemetryPanelData>(
      selector: (context, provider) {
        final telemetry = provider.telemetryData;
        return _TelemetryPanelData(
          systemId: telemetry.systemId,
          componentId: telemetry.componentId,
          flightMode: telemetry.flightMode ?? '',
          systemStatus: telemetry.systemStatus,
          isArmedForDisplay: provider.isArmedForDisplay,
          latitude: telemetry.latitude,
          longitude: telemetry.longitude,
          altitudeM: telemetry.altitudeM,
          relativeAltitudeM: telemetry.relativeAltitudeM,
          gpsFixType: telemetry.gpsFixType,
          satellitesVisible: telemetry.satellitesVisible,
          airSpeed: telemetry.airSpeed,
          airSpeedKmh: telemetry.airSpeedKmh,
          speedKmh: telemetry.speedKmh,
          roll: telemetry.roll,
          pitch: telemetry.pitch,
          yaw: telemetry.yaw,
          voltage: telemetry.voltage,
          current: telemetry.current,
          batteryRemaining: telemetry.batteryRemaining,
          load: telemetry.load,
          rssi: telemetry.rssi,
          mavType: telemetry.mavType,
          firmwareVersion: telemetry.firmwareVersion ?? '',
          firmwareName: telemetry.firmwareName ?? '',
          parameters: provider.parameters,
        );
      },
      shouldRebuild: (previous, next) => previous != next,
      builder: (context, data, child) {
        return Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _t(context, zh: '遥测数据', en: 'Telemetry Data'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              _buildDataRow(_t(context, zh: '系统 ID', en: 'System ID'),
                  data.systemId.toString()),
              _buildDataRow(_t(context, zh: '组件 ID', en: 'Component ID'),
                  data.componentId.toString()),
              _buildDataRow(
                _t(context, zh: '飞行模式', en: 'Flight Mode'),
                FlightModeItem.getDisplayLabelForModeName(
                  data.flightMode,
                  context,
                  mavType: data.mavType,
                ),
              ),
              _buildDataRow(_t(context, zh: '系统状态', en: 'System Status'),
                  data.systemStatus.toString()),
              _buildDataRow(
                  _t(context, zh: '解锁状态', en: 'Armed'),
                  data.isArmedForDisplay
                      ? _t(context, zh: '是', en: 'Yes')
                      : _t(context, zh: '否', en: 'No')),
              const Divider(),
              Text(
                _t(context, zh: 'GPS 数据', en: 'GPS Data'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              _buildDataRow(_t(context, zh: '纬度', en: 'Latitude'),
                  data.latitude.toStringAsFixed(7)),
              _buildDataRow(_t(context, zh: '经度', en: 'Longitude'),
                  data.longitude.toStringAsFixed(7)),
              _buildDataRow(_t(context, zh: '高度', en: 'Altitude'),
                  '${data.altitudeM.toStringAsFixed(2)} m'),
              _buildDataRow(_t(context, zh: '相对高度', en: 'Relative Altitude'),
                  '${data.relativeAltitudeM.toStringAsFixed(2)} m'),
              _buildDataRow(_t(context, zh: 'GPS 类型', en: 'GPS Type'),
                  data.gpsFixType.toString()),
              _buildDataRow(_t(context, zh: '卫星数', en: 'Satellites'),
                  data.satellitesVisible.toString()),
              // 根据车辆类型显示不同的速度标签
              Builder(
                builder: (context) {
                  final vehicleType = VehicleTypeDetector.detectVehicleType(
                    data.parameters,
                    data.mavType,
                    firmwareVersion: data.firmwareVersion,
                    firmwareName: data.firmwareName,
                  );

                  String speedLabel;
                  String speedValue;

                  if (vehicleType == VehicleType.plane && data.airSpeed > 0) {
                    // 固定翼：如果有空速，显示空速和地面速度
                    speedLabel = _t(context, zh: '速度', en: 'Speed');
                    speedValue =
                        '${_t(context, zh: '空速', en: 'Air')}: ${data.airSpeedKmh.toStringAsFixed(2)} km/h\n'
                        '${_t(context, zh: '地速', en: 'Ground')}: ${data.speedKmh.toStringAsFixed(2)} km/h';
                  } else if (vehicleType == VehicleType.rover ||
                      vehicleType == VehicleType.boat) {
                    // ROVER/Boat：只显示地面速度
                    speedLabel = _t(context, zh: '地速', en: 'Ground Speed');
                    speedValue = '${data.speedKmh.toStringAsFixed(2)} km/h';
                  } else {
                    // 多旋翼/直升机：显示地面速度
                    speedLabel = _t(context, zh: '地速', en: 'Ground Speed');
                    speedValue = '${data.speedKmh.toStringAsFixed(2)} km/h';
                  }

                  return _buildDataRow(speedLabel, speedValue);
                },
              ),
              const Divider(),
              Text(
                _t(context, zh: '姿态数据', en: 'Attitude Data'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              _buildDataRow(_t(context, zh: '横滚', en: 'Roll'),
                  '${(data.roll * 180 / 3.14159).toStringAsFixed(2)}°'),
              _buildDataRow(_t(context, zh: '俯仰', en: 'Pitch'),
                  '${(data.pitch * 180 / 3.14159).toStringAsFixed(2)}°'),
              _buildDataRow(_t(context, zh: '偏航', en: 'Yaw'),
                  '${(data.yaw * 180 / 3.14159).toStringAsFixed(2)}°'),
              const Divider(),
              Text(
                _t(context, zh: '电池数据', en: 'Battery Data'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              _buildDataRow(_t(context, zh: '电压', en: 'Voltage'),
                  '${data.voltage.toStringAsFixed(2)} V'),
              _buildDataRow(_t(context, zh: '电流', en: 'Current'),
                  '${data.current.toStringAsFixed(2)} A'),
              _buildDataRow(_t(context, zh: '剩余电量', en: 'Battery Remaining'),
                  '${data.batteryRemaining}%'),
              _buildDataRow(_t(context, zh: '负载', en: 'Load'),
                  '${data.load}%'),
              const Divider(),
              Text(
                _t(context, zh: '遥控数据', en: 'RC Data'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              _buildDataRow('RSSI', data.rssi.toString()),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(_t(context, zh: '关闭', en: 'Close')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDataRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.grey,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

/// 遥测面板渲染所需的最小数据快照。
///
/// 用 [Selector] 提取后，只有实际显示字段变化时才重建面板，
/// 避免参数加载等无关通知触发整板重建。
@immutable
class _TelemetryPanelData {
  const _TelemetryPanelData({
    required this.systemId,
    required this.componentId,
    required this.flightMode,
    required this.systemStatus,
    required this.isArmedForDisplay,
    required this.latitude,
    required this.longitude,
    required this.altitudeM,
    required this.relativeAltitudeM,
    required this.gpsFixType,
    required this.satellitesVisible,
    required this.airSpeed,
    required this.airSpeedKmh,
    required this.speedKmh,
    required this.roll,
    required this.pitch,
    required this.yaw,
    required this.voltage,
    required this.current,
    required this.batteryRemaining,
    required this.load,
    required this.rssi,
    required this.mavType,
    required this.firmwareVersion,
    required this.firmwareName,
    required this.parameters,
  });

  final int systemId;
  final int componentId;
  final String flightMode;
  final int systemStatus;
  final bool isArmedForDisplay;
  final double latitude;
  final double longitude;
  final double altitudeM;
  final double relativeAltitudeM;
  final int gpsFixType;
  final int satellitesVisible;
  final double airSpeed;
  final double airSpeedKmh;
  final double speedKmh;
  final double roll;
  final double pitch;
  final double yaw;
  final double voltage;
  final double current;
  final int batteryRemaining;
  final int load;
  final int rssi;
  final int mavType;
  final String firmwareVersion;
  final String firmwareName;
  final Map<String, double> parameters;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is _TelemetryPanelData &&
        other.systemId == systemId &&
        other.componentId == componentId &&
        other.flightMode == flightMode &&
        other.systemStatus == systemStatus &&
        other.isArmedForDisplay == isArmedForDisplay &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.altitudeM == altitudeM &&
        other.relativeAltitudeM == relativeAltitudeM &&
        other.gpsFixType == gpsFixType &&
        other.satellitesVisible == satellitesVisible &&
        other.airSpeed == airSpeed &&
        other.airSpeedKmh == airSpeedKmh &&
        other.speedKmh == speedKmh &&
        other.roll == roll &&
        other.pitch == pitch &&
        other.yaw == yaw &&
        other.voltage == voltage &&
        other.current == current &&
        other.batteryRemaining == batteryRemaining &&
        other.load == load &&
        other.rssi == rssi &&
        other.mavType == mavType &&
        other.firmwareVersion == firmwareVersion &&
        other.firmwareName == firmwareName;
    // parameters 是 Map.unmodifiable 的副本，逐键比较成本过高；
    // 面板里只用它做 vehicleType 探测，变化不大，这里不把它放进 ==。
  }

  @override
  int get hashCode => Object.hash(
        systemId,
        componentId,
        flightMode,
        systemStatus,
        isArmedForDisplay,
        Object.hash(
          latitude,
          longitude,
          altitudeM,
          relativeAltitudeM,
          gpsFixType,
          satellitesVisible,
          airSpeed,
          airSpeedKmh,
          speedKmh,
          roll,
          pitch,
          yaw,
          voltage,
          current,
          batteryRemaining,
          load,
        ),
        rssi,
        mavType,
        firmwareVersion,
        firmwareName,
      );
}
