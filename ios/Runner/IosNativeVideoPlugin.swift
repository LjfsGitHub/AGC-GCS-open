import Flutter
import UIKit

/// 注册 iOS RTSP PlatformView 与 MethodChannel（com.agc.groundcontrol/ios_native_video）。
final class IosNativeVideoPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.agc.groundcontrol/ios_native_video",
      binaryMessenger: registrar.messenger()
    )
    let instance = IosNativeVideoPlugin()
    instance.channel = channel
    IosNativeVideoSession.shared.eventChannel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.register(
      IosNativeVideoViewFactory(messenger: registrar.messenger()),
      withId: "ios_native_video_view"
    )
  }

  private var channel: FlutterMethodChannel?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "start 需要参数", details: nil))
        return
      }
      if let view = IosNativeVideoSession.shared.currentView {
        view.applyConfig(args)
      } else {
        IosNativeVideoSession.shared.pendingArgs = args
      }
      result(nil)

    case "stop":
      IosNativeVideoSession.shared.pendingArgs = nil
      IosNativeVideoSession.shared.currentView?.stop()
      result(nil)

    case "startRecording":
      guard let args = call.arguments as? [String: Any],
            let path = args["path"] as? String else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "startRecording 需要 path", details: nil))
        return
      }
      let ok = IosNativeVideoSession.shared.currentView?.startRecording(path: path) ?? false
      result(ok)

    case "stopRecording":
      IosNativeVideoSession.shared.currentView?.stopRecording { success in
        result(success)
      }

    case "captureSnapshot":
      result(IosNativeVideoSession.shared.currentView?.captureSnapshot())

    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
