import Flutter
import UIKit
import ExternalAccessory

/// iOS USB 串口插件：基于 External Accessory（MFi）与 Flutter com.agc.groundcontrol/usb_serial 通道对齐。
/// 仅支持已在 Info.plist UISupportedExternalAccessoryProtocols 中声明且配件支持的协议。
class IosUsbSerialPlugin: NSObject, StreamDelegate {
  private var channel: FlutterMethodChannel?
  private var session: EASession?
  private var accessory: EAAccessory?
  private var inputStream: InputStream?
  private var outputStream: OutputStream?
  private let sessionQueue = DispatchQueue(label: "com.agc.ios.usb_serial.session")

  /// 协议字符串，需与 Info.plist 中 UISupportedExternalAccessoryProtocols 及 MFi 配件一致
  static let supportedProtocol = "com.agc.serial"

  /// 在 AppDelegate 中调用，注册 com.agc.groundcontrol/usb_serial 通道
  static func register(with binaryMessenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "com.agc.groundcontrol/usb_serial", binaryMessenger: binaryMessenger)
    let instance = IosUsbSerialPlugin()
    instance.channel = channel
    channel.setMethodCallHandler { call, result in
      instance.handle(call, result: result)
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getDevices":
      result(getDevices())
    case "connect":
      guard let args = call.arguments as? [String: Any],
            let deviceName = args["deviceName"] as? String else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "需要 deviceName", details: nil))
        return
      }
      let baudrate = (args["baudrate"] as? Int) ?? 57600
      connect(deviceName: deviceName, baudrate: baudrate, result: result)
    case "disconnect":
      disconnect()
      result(true)
    case "write":
      guard let args = call.arguments as? [String: Any],
            let data = args["data"] as? [Int] else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "需要 data: [Int]", details: nil))
        return
      }
      result(write(data: data))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func getDevices() -> [[String: Any]] {
    let accessories = EAAccessoryManager.shared().connectedAccessories
    var list: [[String: Any]] = []
    for acc in accessories {
      guard acc.protocolStrings.contains(IosUsbSerialPlugin.supportedProtocol) else { continue }
      list.append([
        "name": acc.name,
        "deviceId": "\(acc.connectionID)",
        "manufacturerName": acc.manufacturer,
        "productName": acc.name,
        "description": "\(acc.name) (MFi)"
      ])
    }
    return list
  }

  private func connect(deviceName: String, baudrate: Int, result: @escaping FlutterResult) {
    sessionQueue.async { [weak self] in
      guard let self = self else {
        DispatchQueue.main.async { result(FlutterError(code: "INTERNAL", message: "plugin dealloc", details: nil)) }
        return
      }
      self.disconnect()

      let accessories = EAAccessoryManager.shared().connectedAccessories
      guard let acc = accessories.first(where: { $0.name == deviceName && $0.protocolStrings.contains(IosUsbSerialPlugin.supportedProtocol) }) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "DEVICE_NOT_FOUND", message: "未找到 MFi 设备: \(deviceName)", details: nil))
        }
        return
      }

      guard let sess = EASession(accessory: acc, forProtocol: IosUsbSerialPlugin.supportedProtocol) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "CONNECTION_FAILED", message: "无法创建 EASession", details: nil))
        }
        return
      }

      self.accessory = acc
      self.session = sess
      self.inputStream = sess.inputStream
      self.outputStream = sess.outputStream

      self.inputStream?.delegate = self
      self.outputStream?.delegate = self
      self.inputStream?.schedule(in: .main, forMode: .default)
      self.outputStream?.schedule(in: .main, forMode: .default)
      self.inputStream?.open()
      self.outputStream?.open()

      DispatchQueue.main.async {
        self.channel?.invokeMethod("onConnectionStateChanged", arguments: true)
        result(true)
      }
    }
  }

  private func disconnect() {
    sessionQueue.sync {
      inputStream?.close()
      inputStream?.remove(from: .main, forMode: .default)
      inputStream?.delegate = nil
      outputStream?.close()
      outputStream?.remove(from: .main, forMode: .default)
      outputStream?.delegate = nil
      inputStream = nil
      outputStream = nil
      session = nil
      accessory = nil
    }
    DispatchQueue.main.async { [weak self] in
      self?.channel?.invokeMethod("onConnectionStateChanged", arguments: false)
    }
  }

  private func write(data: [Int]) -> Bool {
    guard let out = outputStream, out.hasSpaceAvailable else { return false }
    let bytes = data.map { UInt8($0 & 0xFF) }
    let written = bytes.withUnsafeBufferPointer { out.write($0.baseAddress!, maxLength: bytes.count) }
    return written >= 0
  }

  func stream(_ aStream: Stream, handle eventCode: Stream.Event) {
    guard aStream == inputStream else { return }
    switch eventCode {
    case .hasBytesAvailable:
      readAvailable()
    case .errorOccurred, .endEncountered:
      disconnect()
    default:
      break
    }
  }

  private func readAvailable() {
    guard let input = inputStream, input.hasBytesAvailable else { return }
    var buf = [UInt8](repeating: 0, count: 4096)
    let n = input.read(&buf, maxLength: buf.count)
    guard n > 0 else { return }
    let data = buf.prefix(n).map { Int($0) }
    DispatchQueue.main.async { [weak self] in
      self?.channel?.invokeMethod("onDataReceived", arguments: data)
    }
  }
}
