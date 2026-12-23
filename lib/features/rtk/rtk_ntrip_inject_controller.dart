import '../../services/connection_service.dart';
import '../../services/storage_service.dart';
import 'base_station/base_station_repository.dart';
import 'rtk_inject_controller.dart';
import 'rtk_settings_store.dart';

@Deprecated('Use RtkInjectController instead')
class RtkNtripInjectController extends RtkInjectController {
  RtkNtripInjectController(ConnectionService service)
      : super(
          service,
          RtkSettingsStore(StorageService()),
          BaseStationRepository(StorageService()),
        );
}
