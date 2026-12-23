// Stub file for flutter_tts on Windows (not supported)
class FlutterTts {
  Future<void> setCompletionHandler(Function() handler) async {}
  Future<void> setErrorHandler(Function(String) handler) async {}
  Future<String?> get getDefaultEngine async => null;
  Future<List<dynamic>> get getLanguages async => [];
  Future<int> setLanguage(String language) async => 0;
  Future<int> isLanguageAvailable(String language) async => 0;
  Future<void> setSpeechRate(double rate) async {}
  Future<void> setVolume(double volume) async {}
  Future<void> setPitch(double pitch) async {}
  Future<void> awaitSpeakCompletion(bool await) async {}
  Future<int> speak(String text) async => 0;
  Future<int> stop() async => 0;
}
