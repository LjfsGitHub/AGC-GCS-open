import Flutter
import GameController
import UIKit

/// iOS 物理手柄：GCController 多设备发现与轮询。
final class PhysicalJoystickPlugin: NSObject, FlutterStreamHandler {
  private let methodChannel: FlutterMethodChannel
  private let eventChannel: FlutterEventChannel
  private var eventSink: FlutterEventSink?
  private var pollTimer: Timer?
  private var controllers: [String: GCController] = [:]
  private var notificationTokens: [NSObjectProtocol] = []

  init(messenger: FlutterBinaryMessenger) {
    methodChannel = FlutterMethodChannel(
      name: "com.agc.groundcontrol/physical_joystick",
      binaryMessenger: messenger
    )
    eventChannel = FlutterEventChannel(
      name: "com.agc.groundcontrol/physical_joystick_events",
      binaryMessenger: messenger
    )
    super.init()
    methodChannel.setMethodCallHandler(handle)
    eventChannel.setStreamHandler(self)
    observeControllers()
  }

  private func observeControllers() {
    let center = NotificationCenter.default
    notificationTokens.append(
      center.addObserver(
        forName: .GCControllerDidConnect,
        object: nil,
        queue: .main
      ) { [weak self] note in
        self?.attachController(note.object as? GCController)
      }
    )
    notificationTokens.append(
      center.addObserver(
        forName: .GCControllerDidDisconnect,
        object: nil,
        queue: .main
      ) { [weak self] note in
        if let c = note.object as? GCController {
          self?.detachController(c)
        }
      }
    )
    GCController.startWirelessControllerDiscovery(completionHandler: nil)
    for c in GCController.controllers() {
      attachController(c)
    }
  }

  private func controllerId(_ c: GCController) -> String {
    if let vendor = c.vendorName, !vendor.isEmpty {
      return "ios:\(vendor)"
    }
    return "ios:\(ObjectIdentifier(c).hashValue)"
  }

  private func attachController(_ c: GCController?) {
    guard let c = c else { return }
    controllers[controllerId(c)] = c
  }

  private func detachController(_ c: GCController) {
    controllers.removeValue(forKey: controllerId(c))
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isSupported":
      result(true)
    case "discoverDevices":
      refreshControllers()
      result(discoverMeta())
    case "startPolling":
      refreshControllers()
      startTimer()
      result(nil)
    case "stopPolling":
      stopTimer()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func refreshControllers() {
    controllers.removeAll()
    for c in GCController.controllers() {
      attachController(c)
    }
  }

  private func discoverMeta() -> [[String: Any]] {
    controllers.map { id, c in
      let gp = c.extendedGamepad ?? c.microGamepad
      let axisCount = gp != nil ? 4 : 0
      let buttonCount = 12
      return [
        "id": id,
        "name": c.vendorName ?? "Controller",
        "axisCount": axisCount,
        "buttonCount": buttonCount,
        "isGamepad": true,
        "enabled": true,
      ]
    }
  }

  private func startTimer() {
    stopTimer()
    pollTimer = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] _ in
      self?.emitState()
    }
  }

  private func stopTimer() {
    pollTimer?.invalidate()
    pollTimer = nil
  }

  private func emitState() {
    guard let sink = eventSink else { return }
    var devices: [String: [String: Any]] = [:]
    for (id, c) in controllers {
      let gp = c.extendedGamepad ?? c.microGamepad
      var axes: [Double] = [0, 0, 0, 0]
      var buttons: [Int] = Array(repeating: 0, count: 12)
      if let gp = gp {
        axes = [
          Double(gp.leftThumbstick.xAxis.value),
          Double(gp.leftThumbstick.yAxis.value),
          Double(gp.rightThumbstick.xAxis.value),
          Double(gp.rightThumbstick.yAxis.value),
        ]
        buttons[0] = gp.buttonA.isPressed ? 1 : 0
        buttons[1] = gp.buttonB.isPressed ? 1 : 0
        buttons[2] = gp.buttonX.isPressed ? 1 : 0
        buttons[3] = gp.buttonY.isPressed ? 1 : 0
        buttons[4] = gp.leftShoulder.isPressed ? 1 : 0
        buttons[5] = gp.rightShoulder.isPressed ? 1 : 0
      }
      devices[id] = ["axes": axes, "buttons": buttons]
    }
    sink(["devices": devices])
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  deinit {
    stopTimer()
    for t in notificationTokens {
      NotificationCenter.default.removeObserver(t)
    }
  }
}
