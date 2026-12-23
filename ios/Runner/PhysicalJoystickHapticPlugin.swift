import CoreHaptics
import Flutter
import GameController
import UIKit

/// iOS 物理手柄震动输出（CoreHaptics / 设备 fallback）。
final class PhysicalJoystickHapticPlugin: NSObject {
  private let methodChannel: FlutterMethodChannel
  private var controllers: [String: GCController] = [:]
  private var continuousTimers: [String: Timer] = [:]
  private var hapticEngines: [String: CHHapticEngine] = [:]

  init(messenger: FlutterBinaryMessenger) {
    methodChannel = FlutterMethodChannel(
      name: "com.agc.groundcontrol/physical_joystick_haptic",
      binaryMessenger: messenger
    )
    super.init()
    methodChannel.setMethodCallHandler(handle)
    refreshControllers()
  }

  private func refreshControllers() {
    controllers.removeAll()
    for c in GCController.controllers() {
      controllers[controllerId(c)] = c
    }
  }

  private func controllerId(_ c: GCController) -> String {
    if let vendor = c.vendorName, !vendor.isEmpty {
      return "ios:\(vendor)"
    }
    return "ios:\(ObjectIdentifier(c).hashValue)"
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    refreshControllers()
    switch call.method {
    case "isSupported":
      result(true)
    case "queryCapabilities":
      let args = call.arguments as? [String: Any]
      let deviceId = args?["deviceId"] as? String ?? ""
      result(capabilities(for: deviceId))
    case "playRumble":
      let args = call.arguments as? [String: Any]
      let deviceId = args?["deviceId"] as? String ?? ""
      let left = args?["left"] as? Double ?? 0
      let right = args?["right"] as? Double ?? 0
      let durationMs = args?["durationMs"] as? Int ?? 200
      let pattern = args?["pattern"] as? String
      playRumble(deviceId: deviceId, left: left, right: right, durationMs: durationMs, pattern: pattern)
      result(nil)
    case "setContinuousRumble":
      let args = call.arguments as? [String: Any]
      let deviceId = args?["deviceId"] as? String ?? ""
      let left = args?["left"] as? Double ?? 0
      let right = args?["right"] as? Double ?? 0
      setContinuous(deviceId: deviceId, left: left, right: right)
      result(nil)
    case "setForceEffect":
      result(nil)
    case "stopAll":
      let args = call.arguments as? [String: Any]
      let deviceId = args?["deviceId"] as? String ?? ""
      stopDevice(deviceId: deviceId)
      result(nil)
    case "stopAllDevices":
      stopAllDevices()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func capabilities(for deviceId: String) -> [String: Any] {
    let controller = controllers[deviceId]
    let supports = controller != nil && CHHapticEngine.capabilitiesForHardware().supportsHaptics
    return [
      "supportsRumble": supports,
      "supportsForceFeedback": false,
      "motorCount": supports ? 1 : 0,
      "backend": supports ? "ios" : "none",
    ]
  }

  private func playRumble(
    deviceId: String,
    left: Double,
    right: Double,
    durationMs: Int,
    pattern: String?
  ) {
    let intensity = Float(min(max((left + right) * 0.5, 0), 1))
    if intensity <= 0.001 { return }
    let duration = Double(durationMs) / 1000.0
    if let pattern = pattern, pattern == "tripleHeavy" {
      for i in 0..<3 {
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.2) { [weak self] in
          self?.fireHaptic(deviceId: deviceId, intensity: intensity, duration: 0.12)
        }
      }
      return
    }
    if pattern == "doubleLight" {
      for i in 0..<2 {
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.14) { [weak self] in
          self?.fireHaptic(deviceId: deviceId, intensity: intensity * 0.7, duration: 0.08)
        }
      }
      return
    }
    fireHaptic(deviceId: deviceId, intensity: intensity, duration: duration)
  }

  private func setContinuous(deviceId: String, left: Double, right: Double) {
    continuousTimers[deviceId]?.invalidate()
    if left <= 0.001 && right <= 0.001 {
      continuousTimers.removeValue(forKey: deviceId)
      return
    }
    let intensity = Float(min(max((left + right) * 0.5, 0), 1))
    let timer = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] _ in
      self?.fireHaptic(deviceId: deviceId, intensity: intensity * 0.6, duration: 0.035)
    }
    continuousTimers[deviceId] = timer
  }

  private func fireHaptic(deviceId: String, intensity: Float, duration: Double) {
    guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
      let generator = UIImpactFeedbackGenerator(style: .heavy)
      generator.impactOccurred(intensity: CGFloat(intensity))
      return
    }
    guard let controller = controllers[deviceId] else { return }
    if #available(iOS 14.0, *) {
      controller.haptics?.createEngine(withLocality: .default) { [weak self] engine, error in
        guard let engine = engine, error == nil else { return }
        self?.hapticEngines[deviceId] = engine
        do {
          try engine.start()
          let iParam = CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity)
          let sParam = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
          let event = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [iParam, sParam],
            relativeTime: 0,
            duration: duration
          )
          let pattern = try CHHapticPattern(events: [event], parameters: [])
          let player = try engine.makePlayer(with: pattern)
          try player.start(atTime: 0)
        } catch {
          // ignore
        }
      }
    }
  }

  private func stopDevice(deviceId: String) {
    continuousTimers[deviceId]?.invalidate()
    continuousTimers.removeValue(forKey: deviceId)
    hapticEngines[deviceId]?.stop(completionHandler: nil)
    hapticEngines.removeValue(forKey: deviceId)
  }

  private func stopAllDevices() {
    for key in continuousTimers.keys {
      stopDevice(deviceId: key)
    }
  }
}
