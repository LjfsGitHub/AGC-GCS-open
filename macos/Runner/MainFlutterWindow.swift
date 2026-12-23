import Cocoa
import FlutterMacOS
import IOBluetooth

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // 初始化经典蓝牙MethodChannel
    setupBluetoothChannel(controller: flutterViewController)
    setupDfuChannel(controller: flutterViewController)
    setupNativeVideoChannel(controller: flutterViewController)

    super.awakeFromNib()
  }

  private func setupNativeVideoChannel(controller: FlutterViewController) {
    let registrar = controller.registrar(forPlugin: "MacNativeVideoPlugin")
    MacNativeVideoPlugin.register(with: registrar)
    print("✅ [macOS视频] AVFoundation RTSP 插件已注册")
  }

  private func setupDfuChannel(controller: FlutterViewController) {
    let dfuChannel = FlutterMethodChannel(
      name: "com.agc.groundcontrol/dfu",
      binaryMessenger: controller.engine.binaryMessenger
    )

    dfuChannel.setMethodCallHandler { (call: FlutterMethodCall, result: @escaping FlutterResult) in
      switch call.method {
      case "scanDfuDevices":
        result(MacDfuBridge.scanDevices())

      case "connectDfuDevice":
        guard let args = call.arguments as? [String: Any],
              let deviceId = args["deviceId"] as? String else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "deviceId is required", details: nil))
          return
        }
        var errorCode: NSString?
        var errorMessage: NSString?
        var libusbError: Int32 = 0
        let ok = MacDfuBridge.connectDeviceId(
          deviceId,
          errorCode: &errorCode,
          errorMessage: &errorMessage,
          libusbError: &libusbError
        )
        if ok {
          result(true)
        } else {
          result(FlutterError(
            code: (errorCode as String?) ?? "CONNECTION_FAILED",
            message: (errorMessage as String?) ?? "Failed to connect to DFU device",
            details: ["libusbError": libusbError]
          ))
        }

      case "disconnectDfuDevice":
        MacDfuBridge.disconnect()
        result(nil)

      case "getDfuStatus":
        result(MacDfuBridge.getStatus())

      case "clearDfuStatus":
        result(MacDfuBridge.clearStatus())

      case "uploadFirmware":
        guard let args = call.arguments as? [String: Any],
              let firmwarePath = args["firmwarePath"] as? String else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "firmwarePath is required", details: nil))
          return
        }
        let eraseAll = (args["eraseAll"] as? Bool) ?? false
        MacDfuBridge.uploadFirmware(
          atPath: firmwarePath,
          eraseAll: eraseAll,
          onProgress: { progress in
            dfuChannel.invokeMethod("onProgress", arguments: progress)
          },
          onStatus: { state, status, errorMessage in
            var map: [String: Any] = [
              "state": state,
              "status": status,
            ]
            if let errorMessage = errorMessage {
              map["errorMessage"] = errorMessage
            }
            dfuChannel.invokeMethod("onStatus", arguments: map)
          },
          completion: { success, errorMessage in
            if success {
              result(true)
            } else {
              result(FlutterError(
                code: "UPLOAD_FAILED",
                message: errorMessage ?? "Firmware upload failed",
                details: nil
              ))
            }
          }
        )

      default:
        result(FlutterMethodNotImplemented)
      }
    }

    print("✅ [macOS DFU] MethodChannel 初始化完成")
  }

  private func setupBluetoothChannel(controller: FlutterViewController) {
    let classicBtChannel = FlutterMethodChannel(
      name: "com.agc.groundcontrol/classic_bluetooth",
      binaryMessenger: controller.engine.binaryMessenger
    )

    classicBtChannel.setMethodCallHandler { (call: FlutterMethodCall, result: @escaping FlutterResult) in
      print("📡 [macOS蓝牙] 收到方法调用: \(call.method)")

      switch call.method {
      case "getPairedDevices":
        BluetoothHelper.getPairedDevices(result: result)
      case "startScan":
        BluetoothHelper.startScan(result: result)
      case "stopScan":
        BluetoothHelper.stopScan(result: result)
      case "connect":
        if let args = call.arguments as? [String: Any],
           let address = args["address"] as? String {
          BluetoothHelper.connect(address: address, channel: classicBtChannel, result: result)
        } else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "地址参数无效", details: nil))
        }
      case "disconnect":
        BluetoothHelper.disconnect(channel: classicBtChannel, result: result)
      case "write":
        if let args = call.arguments as? [String: Any],
           let data = args["data"] as? [Int] {
          BluetoothHelper.write(data: data, result: result)
        } else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "数据参数无效", details: nil))
        }
      default:
        print("⚠️ [macOS蓝牙] 未知方法: \(call.method)")
        result(FlutterMethodNotImplemented)
      }
    }

    print("✅ [macOS蓝牙] MethodChannel初始化完成")
  }
}

// MARK: - 蓝牙辅助类

class BluetoothHelper {
  static var bluetoothConnection: IOBluetoothRFCOMMChannel?
  static var bluetoothDevice: IOBluetoothDevice?
  static var bluetoothDelegate: BluetoothChannelDelegate?

  static func getPairedDevices(result: @escaping FlutterResult) {
    var devices: [[String: Any]] = []

    print("📡 [macOS蓝牙] 开始获取已配对设备...")

    if let pairedDevices = IOBluetoothDevice.pairedDevices() {
      print("📡 [macOS蓝牙] 找到 \(pairedDevices.count) 个已配对设备")
      for device in pairedDevices {
        if let btDevice = device as? IOBluetoothDevice {
          let deviceInfo: [String: Any] = [
            "name": btDevice.name ?? "",
            "address": btDevice.addressString ?? ""
          ]
          devices.append(deviceInfo)
          print("📡 [macOS蓝牙] 设备: \(btDevice.name ?? "未知") (\(btDevice.addressString ?? "无地址"))")
        }
      }
    } else {
      print("⚠️ [macOS蓝牙] 没有找到已配对设备")
    }

    print("📡 [macOS蓝牙] 返回 \(devices.count) 个设备")
    result(devices)
  }

  static func startScan(result: @escaping FlutterResult) {
    result(nil)
  }

  static func stopScan(result: @escaping FlutterResult) {
    result(nil)
  }

  /// 关闭已有 RFCOMM/ACL，避免 Dart 已断开但静态变量仍占用导致「第一次连失败、第二次才成功」。
  static func cleanupExistingConnection(notifyChannel: FlutterMethodChannel? = nil) {
    if let rfcommChannel = bluetoothConnection {
      rfcommChannel.close()
      bluetoothConnection = nil
    }
    if let device = bluetoothDevice {
      device.closeConnection()
      bluetoothDevice = nil
    }
    bluetoothDelegate = nil
    if let channel = notifyChannel {
      channel.invokeMethod("onConnectionStateChanged", arguments: false)
    }
  }

  static func connect(address: String, channel: FlutterMethodChannel, result: @escaping FlutterResult) {
    print("📡 [macOS蓝牙] 开始连接设备: \(address)")

    // 获取设备（可以在后台线程）
    guard let device = IOBluetoothDevice(addressString: address) else {
      print("❌ [macOS蓝牙] 设备未找到: \(address)")
      result(FlutterError(code: "DEVICE_NOT_FOUND", message: "设备未找到: \(address)", details: nil))
      return
    }

    print("📡 [macOS蓝牙] 找到设备: \(device.name ?? "未知")")

    // IOBluetooth操作必须在主线程执行
    DispatchQueue.main.async {
      cleanupExistingConnection()

      // 检查设备是否已连接
      let isConnected = device.isConnected()
      if !isConnected {
        print("📡 [macOS蓝牙] 设备未连接，开始打开连接...")
        let openResult = device.openConnection()
        if openResult != kIOReturnSuccess {
          print("❌ [macOS蓝牙] 打开连接失败: \(openResult) (0x\(String(format: "%08X", UInt32(bitPattern: Int32(openResult)))))")
          result(FlutterError(code: "CONNECTION_FAILED", message: "打开连接失败: \(openResult)", details: nil))
          return
        }
        print("✅ [macOS蓝牙] 设备连接已打开")

        // 等待一小段时间，确保 ACL 稳定后再开 RFCOMM
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
          attemptRFCOMMConnection(device: device, channel: channel, result: result, retryCount: 0)
        }
      } else {
        print("📡 [macOS蓝牙] 设备已连接")
        attemptRFCOMMConnection(device: device, channel: channel, result: result, retryCount: 0)
      }
    }
  }

  private static func attemptRFCOMMConnection(device: IOBluetoothDevice, channel: FlutterMethodChannel, result: @escaping FlutterResult, retryCount: Int) {
    // 尝试查找可用的RFCOMM通道
    var rfcommChannel: IOBluetoothRFCOMMChannel?
    var channelResult: IOReturn = kIOReturnError

    // 创建并保存delegate，确保它不会被释放
    let delegate = BluetoothChannelDelegate(channel: channel)
    bluetoothDelegate = delegate
    print("📡 [macOS蓝牙] 创建BluetoothChannelDelegate")

    // 首先尝试通道1（SPP标准通道）
    print("📡 [macOS蓝牙] 尝试连接RFCOMM通道1...")
    channelResult = device.openRFCOMMChannelSync(&rfcommChannel, withChannelID: 1, delegate: delegate)

    if channelResult != kIOReturnSuccess {
      print("⚠️ [macOS蓝牙] 通道1连接失败: \(channelResult) (0x\(String(format: "%08X", UInt32(bitPattern: Int32(channelResult)))))")

      // 尝试查询设备的RFCOMM服务
      if let services = device.services {
        print("📡 [macOS蓝牙] 设备有 \(services.count) 个服务")
        for service in services {
          if let rfcommService = service as? IOBluetoothSDPServiceRecord {
            var channelID: BluetoothRFCOMMChannelID = 0
            let getChannelResult = rfcommService.getRFCOMMChannelID(&channelID)
            if getChannelResult == kIOReturnSuccess && channelID > 0 {
              print("📡 [macOS蓝牙] 找到RFCOMM服务，通道ID: \(channelID)")
              if channelID != 1 {
                print("📡 [macOS蓝牙] 尝试连接RFCOMM通道\(channelID)...")
                channelResult = device.openRFCOMMChannelSync(&rfcommChannel, withChannelID: channelID, delegate: delegate)
                if channelResult == kIOReturnSuccess {
                  print("✅ [macOS蓝牙] 通道\(channelID)连接成功")
                  break
                } else {
                  print("⚠️ [macOS蓝牙] 通道\(channelID)连接失败: \(channelResult)")
                }
              }
            }
          }
        }
      }
    }

    if channelResult != kIOReturnSuccess || rfcommChannel == nil {
      print("❌ [macOS蓝牙] 所有RFCOMM通道连接失败，关闭设备连接")
      if retryCount < 2 {
        print("🔄 [macOS蓝牙] RFCOMM 失败，\(500)ms 后重试 (\(retryCount + 1)/2)...")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
          attemptRFCOMMConnection(device: device, channel: channel, result: result, retryCount: retryCount + 1)
        }
        return
      }
      device.closeConnection()
      result(FlutterError(code: "CONNECTION_FAILED", message: "打开RFCOMM通道失败: \(channelResult) (0x\(String(format: "%08X", UInt32(bitPattern: Int32(channelResult)))))", details: nil))
      return
    }

    print("✅ [macOS蓝牙] RFCOMM通道连接成功")
    bluetoothDevice = device
    bluetoothConnection = rfcommChannel

    // 通知连接成功
    channel.invokeMethod("onConnectionStateChanged", arguments: true)
    result(true)
  }

  static func disconnect(channel: FlutterMethodChannel, result: @escaping FlutterResult) {
    cleanupExistingConnection(notifyChannel: channel)
    result(true)
  }

  static func write(data: [Int], result: @escaping FlutterResult) {
    guard let channel = bluetoothConnection else {
      result(FlutterError(code: "NOT_CONNECTED", message: "未连接", details: nil))
      return
    }

    let bytes = data.map { UInt8($0 & 0xFF) }
    let dataToSend = Data(bytes)
    let dataLength = UInt16(dataToSend.count)

    let writeResult = dataToSend.withUnsafeBytes { bytes in
      guard let baseAddress = bytes.baseAddress else {
        return kIOReturnError
      }
      return channel.writeSync(UnsafeMutableRawPointer(mutating: baseAddress), length: dataLength)
    }

    if writeResult == kIOReturnSuccess {
      result(true)
    } else {
      result(FlutterError(code: "WRITE_FAILED", message: "写入失败: \(writeResult)", details: nil))
    }
  }
}

// MARK: - IOBluetoothRFCOMMChannelDelegate

class BluetoothChannelDelegate: NSObject, IOBluetoothRFCOMMChannelDelegate {
  private let channel: FlutterMethodChannel

  init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  func rfcommChannelData(_ rfcommChannel: IOBluetoothRFCOMMChannel!, data dataPointer: UnsafeMutableRawPointer!, length dataLength: Int) {
    print("📥 [macOS蓝牙] 收到数据: \(dataLength) 字节")
    let data = Data(bytes: dataPointer, count: dataLength)
    let dataArray = data.map { Int($0) }

    // 打印前几个字节用于调试
    if dataLength > 0 {
      let preview = data.prefix(min(16, dataLength))
      let hexString = preview.map { String(format: "%02X", $0) }.joined(separator: " ")
      print("📥 [macOS蓝牙] 数据预览: \(hexString)")
    }

    DispatchQueue.main.async {
      self.channel.invokeMethod("onDataReceived", arguments: dataArray)
    }
  }

  func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
    print("🔴 [macOS蓝牙] RFCOMM通道已关闭")
    DispatchQueue.main.async {
      BluetoothHelper.bluetoothConnection = nil
      BluetoothHelper.bluetoothDevice?.closeConnection()
      BluetoothHelper.bluetoothDevice = nil
      BluetoothHelper.bluetoothDelegate = nil
      self.channel.invokeMethod("onConnectionStateChanged", arguments: false)
    }
  }
}
