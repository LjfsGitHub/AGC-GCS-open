import AVFoundation
import Flutter
import UIKit
import QuartzCore

final class IosNativeVideoSession {
  static let shared = IosNativeVideoSession()
  weak var currentView: IosNativeVideoView?
  var pendingArgs: [String: Any]?
  weak var eventChannel: FlutterMethodChannel?

  func notifyVideoSize(width: Int, height: Int) {
    eventChannel?.invokeMethod(
      "onVideoSizeChanged",
      arguments: ["width": width, "height": height]
    )
  }
}

final class IosNativeVideoViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let params = args as? [String: Any]
    let view = IosNativeVideoView(frame: frame, args: params)
    IosNativeVideoSession.shared.currentView = view
    if let pending = IosNativeVideoSession.shared.pendingArgs {
      view.applyConfig(pending)
      IosNativeVideoSession.shared.pendingArgs = nil
    } else if let params {
      view.applyConfig(params)
    }
    return view
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

final class IosNativeVideoContainer: UIView {
  let playerLayer: AVPlayerLayer

  init(playerLayer: AVPlayerLayer) {
    self.playerLayer = playerLayer
    super.init(frame: .zero)
    backgroundColor = .black
    layer.addSublayer(playerLayer)
    playerLayer.videoGravity = .resizeAspect
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    playerLayer.frame = bounds
  }
}

final class IosNativeVideoView: NSObject, FlutterPlatformView {
  private let container: IosNativeVideoContainer
  private let player: AVPlayer
  private var sizeObservation: NSKeyValueObservation?
  private var videoOutput: AVPlayerItemVideoOutput?
  private var displayLink: CADisplayLink?
  private var assetWriter: AVAssetWriter?
  private var assetWriterInput: AVAssetWriterInput?
  private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var recordingFirstItemTime: CMTime?
  private var isRecording = false

  init(frame: CGRect, args: [String: Any]?) {
    player = AVPlayer()
    let playerLayer = AVPlayerLayer(player: player)
    container = IosNativeVideoContainer(playerLayer: playerLayer)
    container.frame = frame
    super.init()
    if let args {
      applyConfig(args)
    }
  }

  deinit {
    stop()
  }

  func view() -> UIView {
    container
  }

  func applyConfig(_ args: [String: Any]) {
    guard let url = args["url"] as? String else { return }
    let lowLatency = (args["lowLatency"] as? Bool) ?? true
    _ = (args["forceTcp"] as? Bool) ?? false
    start(url: url, lowLatency: lowLatency)
  }

  func start(url: String, lowLatency: Bool) {
    guard let uri = URL(string: url) else { return }
    stopRecording { _ in }

    let asset = AVURLAsset(url: uri)
    let item = AVPlayerItem(asset: asset)
    let attrs: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
    ]
    let output = AVPlayerItemVideoOutput(pixelBufferAttributes: attrs)
    item.add(output)
    videoOutput = output
    if lowLatency {
      item.preferredForwardBufferDuration = 0
      item.canUseNetworkResourcesForLiveStreamingWhilePaused = true
    }
    player.replaceCurrentItem(with: item)
    player.automaticallyWaitsToMinimizeStalling = !lowLatency
    player.play()
    observeSize(item: item)
  }

  func stop() {
    stopRecording { _ in }
    sizeObservation = nil
    player.pause()
    player.replaceCurrentItem(with: nil)
    videoOutput = nil
  }

  func startRecording(path: String) -> Bool {
    guard !isRecording else { return false }
    guard let item = player.currentItem, let output = videoOutput else { return false }

    let width = max(Int(item.presentationSize.width), 320)
    let height = max(Int(item.presentationSize.height), 240)
    let fileURL = URL(fileURLWithPath: path)

    do {
      if FileManager.default.fileExists(atPath: fileURL.path) {
        try FileManager.default.removeItem(at: fileURL)
      }
      let writer = try AVAssetWriter(outputURL: fileURL, fileType: .mp4)
      let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoCompressionPropertiesKey: [
          AVVideoAverageBitRateKey: max(width * height * 4, 1_500_000),
          AVVideoExpectedSourceFrameRateKey: 30,
          AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        ],
      ]
      let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
      writerInput.expectsMediaDataInRealTime = true
      guard writer.canAdd(writerInput) else { return false }
      writer.add(writerInput)
      let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: writerInput,
        sourcePixelBufferAttributes: [
          kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
          kCVPixelBufferWidthKey as String: width,
          kCVPixelBufferHeightKey as String: height,
        ]
      )
      guard writer.startWriting() else { return false }
      writer.startSession(atSourceTime: .zero)

      assetWriter = writer
      assetWriterInput = writerInput
      pixelBufferAdaptor = adaptor
      recordingFirstItemTime = nil
      isRecording = true

      let link = CADisplayLink(target: self, selector: #selector(onDisplayLinkTick))
      link.add(to: .main, forMode: .common)
      displayLink = link
      _ = output
      return true
    } catch {
      return false
    }
  }

  func stopRecording(completion: @escaping (Bool) -> Void) {
    guard isRecording else {
      completion(true)
      return
    }
    isRecording = false
    displayLink?.invalidate()
    displayLink = nil

    guard let writer = assetWriter, let writerInput = assetWriterInput else {
      cleanupRecordingRefs()
      completion(false)
      return
    }

    writerInput.markAsFinished()
    writer.finishWriting { [weak self] in
      let success = writer.status == .completed
      self?.cleanupRecordingRefs()
      completion(success)
    }
  }

  @objc private func onDisplayLinkTick() {
    guard isRecording,
          let output = videoOutput,
          let writerInput = assetWriterInput,
          writerInput.isReadyForMoreMediaData,
          let adaptor = pixelBufferAdaptor
    else { return }

    let itemTime = output.itemTime(forHostTime: CACurrentMediaTime())
    guard output.hasNewPixelBuffer(forItemTime: itemTime),
          let buffer = output.copyPixelBuffer(forItemTime: itemTime, itemTimeForDisplay: nil)
    else { return }

    if recordingFirstItemTime == nil {
      recordingFirstItemTime = itemTime
    }
    let first = recordingFirstItemTime ?? .zero
    let pts = CMTimeSubtract(itemTime, first)
    _ = adaptor.append(buffer, withPresentationTime: pts)
  }

  private func cleanupRecordingRefs() {
    assetWriter = nil
    assetWriterInput = nil
    pixelBufferAdaptor = nil
    recordingFirstItemTime = nil
  }

  func captureSnapshot() -> FlutterStandardTypedData? {
    guard let item = player.currentItem else { return nil }
    let generator = AVAssetImageGenerator(asset: item.asset)
    generator.appliesPreferredTrackTransform = true
    let time = item.currentTime()
    guard let cgImage = try? generator.copyCGImage(at: time, actualTime: nil) else {
      return nil
    }
    let image = UIImage(cgImage: cgImage)
    guard let data = image.pngData() else { return nil }
    return FlutterStandardTypedData(bytes: data)
  }

  private func observeSize(item: AVPlayerItem) {
    sizeObservation = item.observe(\.presentationSize, options: [.new]) { _, change in
      guard let value = change.newValue else { return }
      guard value.width > 0, value.height > 0 else { return }
      IosNativeVideoSession.shared.notifyVideoSize(
        width: Int(value.width),
        height: Int(value.height)
      )
    }
  }
}
