import 'package:agc_flutter/features/rtk/base_station/base_station_repository.dart';
import 'package:agc_flutter/features/rtk/rtk_models.dart';
import 'package:agc_flutter/features/rtk/rtk_settings_store.dart';
import 'package:agc_flutter/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('RtkSettingsStore saves and loads source/inject/receiver configs', () async {
    final storage = StorageService();
    final store = RtkSettingsStore(storage);
    await store.init();

    const config = RtkSourceConfig(
      type: RtkDataSourceType.tcpClient,
      host: '127.0.0.1',
      port: 9000,
      ggaSource: RtkGgaSource.manual,
      manualLat: 30.123,
      manualLon: 120.456,
      manualAlt: 12.3,
    );
    await store.saveSourceConfig(config);
    await store.saveInjectMode(RtkInjectMode.gpsInjectData);
    await store.saveReceiverType(RtkReceiverType.septentrio);
    await store.saveAutoConfigEnabled(true);
    await store.saveRtcmMessageEnabled(false);
    await store.saveSurveyDuration(300);
    await store.saveSurveyAccuracy(0.8);
    await store.saveAckRetryCount(4);
    await store.saveAckTimeoutMs(2600);

    final loaded = store.loadSourceConfig();
    expect(loaded.type, RtkDataSourceType.tcpClient);
    expect(loaded.host, '127.0.0.1');
    expect(loaded.port, 9000);
    expect(loaded.ggaSource, RtkGgaSource.manual);
    expect(loaded.manualLat, closeTo(30.123, 1e-9));
    expect(store.loadInjectMode(), RtkInjectMode.gpsInjectData);
    expect(store.loadReceiverType(), RtkReceiverType.septentrio);
    expect(store.loadAutoConfigEnabled(), isTrue);
    expect(store.loadRtcmMessageEnabled(), isFalse);
    expect(store.loadSurveyDuration(), 300);
    expect(store.loadSurveyAccuracy(), closeTo(0.8, 1e-9));
    expect(store.loadAckRetryCount(), 4);
    expect(store.loadAckTimeoutMs(), 2600);
  });

  test('BaseStationRepository upsert/saveCurrent/remove works', () async {
    final storage = StorageService();
    final repo = BaseStationRepository(storage);
    await repo.init();

    final a = BasePosition(
      lat: 30.0,
      lon: 120.0,
      alt: 10.0,
      name: 'A',
      updatedAtIso: DateTime.now().toIso8601String(),
    );
    final b = BasePosition(
      lat: 31.0,
      lon: 121.0,
      alt: 11.0,
      name: 'B',
      updatedAtIso: DateTime.now().toIso8601String(),
    );

    await repo.upsert(a);
    await repo.upsert(b);
    await repo.saveCurrent(b);

    final list = repo.loadAll();
    expect(list.length, 2);
    expect(list.any((e) => e.name == 'A'), isTrue);
    expect(repo.loadCurrent()!.name, 'B');

    await repo.removeByName('A');
    final list2 = repo.loadAll();
    expect(list2.length, 1);
    expect(list2.first.name, 'B');
  });
}
