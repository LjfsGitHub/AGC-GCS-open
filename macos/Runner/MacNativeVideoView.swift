import AVFoundation
import Cocoa
import FlutterMacOS
import QuartzCore

final class MacNativeVideoSession {
  static let shared = MacNativeVideoSession()
  weak var currentView: MacNativeVideoView?
  var pendingArgs: [String: Any]?
  weak var eventChannel: FlutterMethodChannel?

  func notifyVideoSize(width: Int, height: Int) {
    eventChannel?.invokeMethod(
      "onVideoSizeChanged",
      arguments: ["width": width, "height": height]
    )
  }

  func notifyError(_ message: String) {
    eventChannel?.invokeMethod(
      "onError",
      arguments: ["message": message]
    )
  }
}

/// 全局唯一 RTSP→HLS 中继，避免 PlatformView 重建时启动双份 ffmpeg 互相干扰。
final class MacNativeVideoRelay {
  static let shared = MacNativeVideoRelay()

  let player = AVPlayer()
  private var ffmpegProcess: Process?
  private var hlsDirectory: URL?
  private var pollTimer: Timer?
  private var sizeObservation: NSKeyValueObservation?
  private var statusObservation: NSKeyValueObservation?
  private var activeUrl: String?
  private var generation: Int = 0

  private init() {}

  func attachPlayerLayer(_ layer: AVPlayerLayer) {
    layer.player = player
  }

  func start(url: String, lowLatency: Bool, forceTcp: Bool) {
    if activeUrl == url, ffmpegProcess?.isRunning == true {
      print("📹 [macOS视频] 已在播放同一 RTSP，跳过重复启动")
      return
    }
    stop()
    activeUrl = url
    generation += 1
    let gen = generation

    guard let ffmpeg = locateFfmpeg() else {
      MacNativeVideoSession.shared.notifyError(
        "未找到内置 ffmpeg，请重新编译 App（需 Homebrew ffmpeg 参与打包）。"
      )
      return
    }

    let sessionDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("agc_rtsp_\(UUID().uuidString)", isDirectory: true)
    do {
      try FileManager.default.createDirectory(at: sessionDir, withIntermediateDirectories: true)
    } catch {
      MacNativeVideoSession.shared.notifyError("无法创建 HLS 缓存: \(error.localizedDescription)")
      return
    }
    hlsDirectory = sessionDir
    let playlist = sessionDir.appendingPathComponent("index.m3u8")

    var args = [String]()
    args += ["-hide_banner", "-loglevel", "error", "-nostats"]
    if forceTcp { args += ["-rtsp_transport", "tcp"] }
    args += [
      "-i", url, "-an",
      "-c:v", "copy", "-bsf:v", "h264_mp4toannexb",
      "-fflags", "+genpts", "-use_wallclock_as_timestamps", "1",
    ]
    if lowLatency {
      args += [
        "-f", "hls", "-hls_time", "0.5", "-hls_list_size", "10",
        "-hls_playlist_type", "event",
        "-hls_flags", "append_list+omit_endlist+program_date_time+independent_segments",
      ]
    } else {
      args += [
        "-f", "hls", "-hls_time", "1.0", "-hls_list_size", "12",
        "-hls_playlist_type", "event",
        "-hls_flags", "append_list+program_date_time+independent_segments",
      ]
    }
    args += [playlist.path]

    print("📹 [macOS视频] ffmpeg HLS: \(ffmpeg) \(args.joined(separator: " "))")

    let process = Process()
    process.executableURL = URL(fileURLWithPath: ffmpeg)
    process.arguments = args
    let stderrPipe = Pipe()
    process.standardError = stderrPipe
    process.terminationHandler = { proc in
      if proc.terminationStatus != 0 && proc.terminationStatus != 15 {
        let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        let msg = String(data: data, encoding: .utf8) ?? "ffmpeg exit \(proc.terminationStatus)"
        DispatchQueue.main.async {
          if gen == self.generation {
            MacNativeVideoSession.shared.notifyError(
              "RTSP 转码失败: \(msg.trimmingCharacters(in: .whitespacesAndNewlines))"
            )
          }
        }
      }
    }

    do {
      try process.run()
      ffmpegProcess = process
    } catch {
      cleanupHlsDirectory()
      MacNativeVideoSession.shared.notifyError("无法启动 ffmpeg: \(error.localizedDescription)")
      return
    }

    waitForPlaylistAndPlay(playlist: playlist, sessionDir: sessionDir, lowLatency: lowLatency, gen: gen, attempt: 0)
  }

  func stop() {
    generation += 1
    pollTimer?.invalidate()
    pollTimer = nil
    statusObservation = nil
    sizeObservation = nil
    activeUrl = nil
    player.pause()
    player.replaceCurrentItem(with: nil)

    let process = ffmpegProcess
    ffmpegProcess = nil
    let dir = hlsDirectory
    hlsDirectory = nil

    if let process, process.isRunning {
      process.terminationHandler = nil
      process.terminate()
      DispatchQueue.global(qos: .utility).async {
        process.waitUntilExit()
        if let dir {
          try? FileManager.default.removeItem(at: dir)
        }
      }
    } else if let dir {
      try? FileManager.default.removeItem(at: dir)
    }
  }

  private func hlsPlaylistReady(playlist: URL, sessionDir: URL) -> Bool {
    guard FileManager.default.fileExists(atPath: playlist.path) else { return false }
    guard let content = try? String(contentsOf: playlist, encoding: .utf8) else { return false }
    let segments = content
      .split(separator: "\n")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { $0.hasSuffix(".ts") && !$0.hasPrefix("#") }
    guard segments.count >= 2 else { return false }
    for seg in segments.prefix(2) {
      if !FileManager.default.fileExists(atPath: sessionDir.appendingPathComponent(seg).path) {
        return false
      }
    }
    return true
  }

  private func waitForPlaylistAndPlay(
    playlist: URL,
    sessionDir: URL,
    lowLatency: Bool,
    gen: Int,
    attempt: Int
  ) {
    pollTimer?.invalidate()
    if gen != generation { return }

    if hlsPlaylistReady(playlist: playlist, sessionDir: sessionDir) {
      beginAvPlayer(playlist: playlist, lowLatency: lowLatency, gen: gen)
      return
    }
    if attempt >= 160 {
      MacNativeVideoSession.shared.notifyError("等待 RTSP 视频超时，请确认地址与网络。")
      stop()
      return
    }
    pollTimer = Timer.scheduledTimer(withTimeInterval: 0.125, repeats: false) { [weak self] _ in
      self?.waitForPlaylistAndPlay(
        playlist: playlist, sessionDir: sessionDir, lowLatency: lowLatency, gen: gen, attempt: attempt + 1
      )
    }
  }

  private func beginAvPlayer(playlist: URL, lowLatency: Bool, gen: Int) {
    if gen != generation { return }
    let fileUrl = URL(fileURLWithPath: playlist.path)
    let asset = AVURLAsset(
      url: fileUrl,
      options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
    )
    asset.loadValuesAsynchronously(forKeys: ["playable"]) {
      DispatchQueue.main.async {
        if gen != self.generation { return }
        var err: NSError?
        let st = asset.statusOfValue(forKey: "playable", error: &err)
        guard st == .loaded else {
          MacNativeVideoSession.shared.notifyError(err?.localizedDescription ?? "HLS 资源不可播放")
          return
        }
        let item = AVPlayerItem(asset: asset)
        if lowLatency {
          item.preferredForwardBufferDuration = 0.8
          item.canUseNetworkResourcesForLiveStreamingWhilePaused = true
        }
        self.statusObservation = nil
        self.sizeObservation = nil
        self.player.replaceCurrentItem(with: item)
        self.player.automaticallyWaitsToMinimizeStalling = !lowLatency
        self.player.play()
        self.observeSize(item: item)
        self.statusObservation = item.observe(\.status, options: [.new]) { _, _ in
          if item.status == .failed {
            let msg = item.error?.localizedDescription ?? "AVPlayer 播放失败"
            MacNativeVideoSession.shared.notifyError(msg)
          }
        }
        print("✅ [macOS视频] AVPlayer 播放 HLS: \(playlist.path)")
      }
    }
  }

  private func observeSize(item: AVPlayerItem) {
    sizeObservation = item.observe(\.presentationSize, options: [.new]) { _, change in
      guard let value = change.newValue, value.width > 0, value.height > 0 else { return }
      MacNativeVideoSession.shared.notifyVideoSize(width: Int(value.width), height: Int(value.height))
    }
  }

  private func cleanupHlsDirectory() {
    if let dir = hlsDirectory {
      hlsDirectory = nil
      try? FileManager.default.removeItem(at: dir)
    }
  }

  private func locateFfmpeg() -> String? {
    if let resource = Bundle.main.resourceURL {
      let bundled = resource.appendingPathComponent("agc-ffmpeg/bin/ffmpeg").path
      if FileManager.default.isExecutableFile(atPath: bundled) {
        print("📹 [macOS视频] 内置 ffmpeg: \(bundled)")
        return bundled
      }
    }
    return nil
  }
}

final class MacNativeVideoPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.agc.groundcontrol/macos_native_video",
      binaryMessenger: registrar.messenger
    )
    let instance = MacNativeVideoPlugin()
    instance.channel = channel
    MacNativeVideoSession.shared.eventChannel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.register(
      MacNativeVideoViewFactory(messenger: registrar.messenger),
      withId: "macos_native_video_view"
    )
  }

  private var channel: FlutterMethodChannel?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      guard let args = call.arguments as? [String: Any],
            let url = args["url"] as? String else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "start 需要 url", details: nil))
        return
      }
      let lowLatency = (args["lowLatency"] as? Bool) ?? true
      let forceTcp = (args["forceTcp"] as? Bool) ?? false
      MacNativeVideoRelay.shared.start(url: url, lowLatency: lowLatency, forceTcp: forceTcp)
      result(nil)
    case "stop":
      MacNativeVideoSession.shared.pendingArgs = nil
      MacNativeVideoRelay.shared.stop()
      result(nil)
    case "startRecording", "stopRecording":
      result(false)
    case "captureSnapshot":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

final class MacNativeVideoViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }
  func create(withViewIdentifier viewId: Int64, arguments args: Any?) -> NSView {
    let params = args as? [String: Any]
    let view = MacNativeVideoView(frame: .zero, args: params)
    MacNativeVideoSession.shared.currentView = view
    if let pending = MacNativeVideoSession.shared.pendingArgs {
      view.applyConfig(pending)
      MacNativeVideoSession.shared.pendingArgs = nil
    } else if let params {
      view.applyConfig(params)
    }
    return view
  }
  func createArgsCodec() -> (FlutterMessageCodec & NSObjectProtocol)? {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

final class MacNativeVideoContainer: NSView {
  let playerLayer: AVPlayerLayer
  init(playerLayer: AVPlayerLayer) {
    self.playerLayer = playerLayer
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor.black.cgColor
    playerLayer.videoGravity = .resizeAspect
    layer?.addSublayer(playerLayer)
  }
  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    playerLayer.frame = bounds
  }
}

final class MacNativeVideoView: NSView {
  private let container: MacNativeVideoContainer
  init(frame: CGRect, args: [String: Any]?) {
    let playerLayer = AVPlayerLayer()
    container = MacNativeVideoContainer(playerLayer: playerLayer)
    super.init(frame: frame)
    container.frame = bounds
    container.autoresizingMask = [.width, .height]
    addSubview(container)
    MacNativeVideoRelay.shared.attachPlayerLayer(playerLayer)
    if let args { applyConfig(args) }
  }
  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    container.frame = bounds
  }
  func applyConfig(_ args: [String: Any]) {
    guard let url = args["url"] as? String else { return }
    let lowLatency = (args["lowLatency"] as? Bool) ?? true
    let forceTcp = (args["forceTcp"] as? Bool) ?? false
    MacNativeVideoRelay.shared.start(url: url, lowLatency: lowLatency, forceTcp: forceTcp)
  }
  func stop() {
    MacNativeVideoRelay.shared.stop()
  }
}
