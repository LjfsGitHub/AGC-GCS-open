import '../../models/inav/inav_pid_tuning_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavPidTuningService {
  final MspClient _client;
  InavPidTuningService(this._client);

  Future<InavPidData> readPid() async {
    final resp = await _client.request(
      code: MspCodes.msp2Pid,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    return InavPidData.decode(resp.payload);
  }

  Future<void> writePid(InavPidData data) async {
    await _client.request(
      code: MspCodes.msp2SetPid,
      payload: data.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<InavRateProfile> readRateProfile() async {
    final resp = await _client.request(
      code: MspCodes.mspv2InavRateProfile,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    return InavRateProfile.decode(resp.payload);
  }

  Future<void> writeRateProfile(InavRateProfile profile) async {
    await _client.request(
      code: MspCodes.mspv2InavSetRateProfile,
      payload: profile.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<InavRateDynamics> readRateDynamics() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavRateDynamics,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    return InavRateDynamics.decode(resp.payload);
  }

  Future<void> writeRateDynamics(InavRateDynamics d) async {
    await _client.request(
      code: MspCodes.msp2InavSetRateDynamics,
      payload: d.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<InavEzTune> readEzTune() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavEzTune,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    return InavEzTune.decode(resp.payload);
  }

  Future<void> writeEzTune(InavEzTune ez) async {
    await _client.request(
      code: MspCodes.msp2InavEzTuneSet,
      payload: ez.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<void> resetCurrentPidProfile() async {
    await _client.request(
      code: MspCodes.mspSetResetCurrPid,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 1,
    );
  }

  Future<void> commitToEeprom() async {
    await _client.request(
      code: MspCodes.mspEepromWrite,
      version: MspProtocolVersion.v2,
      timeout: const Duration(seconds: 5),
      retries: 1,
    );
  }

  Future<void> reboot() async {
    await _client.request(
      code: MspCodes.mspSetReboot,
      version: MspProtocolVersion.v2,
      timeout: const Duration(seconds: 5),
      retries: 1,
    );
  }
}
