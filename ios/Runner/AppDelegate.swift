import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    // IosUsbSerialPlugin（ExternalAccessory / MFi）在 iOS 上不再注册：
    // 本 App 未在 MFi Program 登记 com.agc.serial 协议，Info.plist 也没有
    // UISupportedExternalAccessoryProtocols，EAAccessoryManager 永远枚举不到配件，
    // 保留入口只会让审核员看到「永远搜不到设备」（Guideline 2.1），
    // 并可能触发 2.5.4 的硬件问询。对应 Dart 入口已在 platform_io_usb.dart 关闭。

    if let registrar = self.registrar(forPlugin: "IosNativeVideoPlugin") {
      IosNativeVideoPlugin.register(with: registrar)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
