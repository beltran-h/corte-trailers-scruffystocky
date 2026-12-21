@preconcurrency import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import UIKit

struct ExportProduct: Sendable {
  var videos: [URL]
  var report: URL
}

struct PreparedMaster: @unchecked Sendable {
  let asset: AVURLAsset
  let sourceVideo: AVAssetTrack
  let sourceAudio: AVAssetTrack?
  let transform: CGAffineTransform
  let width: Int
  let height: Int
  let renderSize: CGSize
  let duration: CMTime
  let frameRate: Int32
  let isHDR: Bool
}

/// Una sola pasada por trailer: recorta los rangos del maestro, los concatena
/// y estampa el PNG reutilizando un único `WatermarkRenderer` (Metal en iPhone
/// físico) y `pixelBufferPool` con `autoreleasepool` por cuadro.
enum TrailerExporter {
  static func prepare(master: URL) async throws -> PreparedMaster {
    let asset = AVURLAsset(url: master, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    guard let sourceVideo = try await asset.loadTracks(withMediaType: .video).first else {
      throw CorteError.export("El maestro no tiene video.")
    }
    let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first
    let natural = try await sourceVideo.load(.naturalSize)
    let preferred = try await sourceVideo.load(.preferredTransform)
    let transformed = CGRect(origin: .zero, size: natural).applying(preferred)
    let transform = preferred.concatenating(
      CGAffineTransform(translationX: -transformed.origin.x, y: -transformed.origin.y)
    )
    let width = even(abs(transformed.width))
    let height = even(abs(transformed.height))
    let duration = try await asset.load(.duration)
    let fps = try await sourceVideo.load(.nominalFrameRate)
    let rate = Int32(max(1, (fps > 1 ? fps : 30).rounded()))
    let isHDR = try await HDRDetect.isHDR(asset)

    return PreparedMaster(
      asset: asset,
      sourceVideo: sourceVideo,
      sourceAudio: sourceAudio,
      transform: transform,
      width: width,
      height: height,
      renderSize: CGSize(width: width, height: height),
      duration: duration,
      frameRate: rate,
      isHDR: isHDR
    )
  }

  static func checkDiskSpace(directory: URL, plans: [TrailerPlan], height: Int) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let totalSeconds = plans.reduce(0.0) { partial, plan in
      partial + plan.clips.reduce(0.0) { $0 + max(0, $1.duration) }
    }
    let totalBps = Double(BitrateLadder.videoBitsPerSecond(forHeight: height) + 192_000)
    // Factor 2.5 cubre reescritura +faststart y margen de seguridad.
    let estimatedBytes = Int64(totalSeconds * totalBps / 8.0 * 2.5) + 200_000_000
    let values = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
    if let available = values?.volumeAvailableCapacityForImportantUsage, available < estimatedBytes {
      let neededMB = Int((Double(estimatedBytes) / 1_000_000.0).rounded(.up))
      throw CorteError.export("Espacio insuficiente en el iPhone. Liberá al menos \(neededMB) MB antes de exportar.")
    }
  }

  static func export(
    master: URL,
    plans: [TrailerPlan],
    meta: ReportMeta,
    result: AssemblyResult,
    watermark: UIImage?,
    directory: URL,
    onProgress: @escaping @Sendable (String) -> Void
  ) async throws -> ExportProduct {
    let prepared = try await prepare(master: master)
    try checkDiskSpace(directory: directory, plans: plans, height: prepared.height)
    let renderer = watermark.flatMap {
      WatermarkRenderer(watermark: $0, renderSize: prepared.renderSize)
    }

    let reportURL = directory.appendingPathComponent("composicion.txt")
    try CompositionReport.render(result, meta: meta).write(to: reportURL, atomically: true, encoding: .utf8)

    var videos: [URL] = []
    for plan in plans {
      try Task.checkCancellation()
      onProgress("Trailer \(plan.index) de \(plans.count)")
      let url = try await exportTrailer(
        prepared: prepared,
        plan: plan,
        renderer: renderer,
        directory: directory
      )
      videos.append(url)
    }
    onProgress("Listo")
    return ExportProduct(videos: videos, report: reportURL)
  }

  static func exportTrailer(
    master: URL,
    plan: TrailerPlan,
    watermark: UIImage?,
    directory: URL
  ) async throws -> URL {
    let prepared = try await prepare(master: master)
    let renderer = watermark.flatMap {
      WatermarkRenderer(watermark: $0, renderSize: prepared.renderSize)
    }
    return try await exportTrailer(
      prepared: prepared,
      plan: plan,
      renderer: renderer,
      directory: directory
    )
  }

  static func exportTrailer(
    prepared: PreparedMaster,
    plan: TrailerPlan,
    renderer: WatermarkRenderer?,
    directory: URL
  ) async throws -> URL {
    let composition = AVMutableComposition()
    guard let videoTrack = composition.addMutableTrack(
      withMediaType: .video,
      preferredTrackID: kCMPersistentTrackID_Invalid
    ) else {
      throw CorteError.export("No se pudo crear la pista de video.")
    }
    let audioTrack = prepared.sourceAudio == nil
      ? nil
      : composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)

    var cursor = CMTime.zero
    for clip in plan.clips {
      let start = CMTime(seconds: clip.start, preferredTimescale: 600)
      var duration = CMTime(seconds: clip.duration, preferredTimescale: 600)
      let room = CMTimeSubtract(prepared.duration, start)
      if CMTimeCompare(duration, room) > 0 { duration = room }
      if CMTimeCompare(duration, .zero) <= 0 {
        throw CorteError.export("El fragmento \(clip.id) queda fuera del maestro.")
      }
      let range = CMTimeRange(start: start, duration: duration)
      try videoTrack.insertTimeRange(range, of: prepared.sourceVideo, at: cursor)
      if let sourceAudio = prepared.sourceAudio, let audioTrack {
        try audioTrack.insertTimeRange(range, of: sourceAudio, at: cursor)
      }
      cursor = CMTimeAdd(cursor, duration)
    }

    let videoComposition = WatermarkCompositor.make(
      videoTrack: videoTrack,
      duration: cursor,
      renderSize: prepared.renderSize,
      transform: prepared.transform,
      frameDuration: CMTime(value: 1, timescale: prepared.frameRate),
      toneMapHDR: prepared.isHDR,
      watermark: nil
    )
    let output = directory.appendingPathComponent(
      String(format: "trailer-%02d-%@.mp4", plan.index, plan.baseLetter)
    )
    try await write(
      asset: composition,
      videoComposition: videoComposition,
      output: output,
      width: prepared.width,
      height: prepared.height,
      frameRate: prepared.frameRate,
      renderer: renderer
    )
    return output
  }

  private static func even(_ value: CGFloat) -> Int {
    var number = Int(value.rounded())
    if number % 2 != 0 { number -= 1 }
    return max(2, number)
  }

  private static func makeReader(
    asset: AVComposition,
    videoComposition: AVVideoComposition,
    renderer: WatermarkRenderer?
  ) async throws -> (AVAssetReader, AVAssetReaderVideoCompositionOutput, AVAssetReaderAudioMixOutput?) {
    let reader = try AVAssetReader(asset: asset)
    guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
      throw CorteError.export("La composición no tiene video.")
    }

    // NV12 nativo por hardware (~62% menos RAM que BGRA) salvo en fallback CPU.
    let readerPixelFormat: OSType = (renderer != nil && renderer?.useGPU == false)
      ? kCVPixelFormatType_32BGRA
      : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange

    let videoOutput = AVAssetReaderVideoCompositionOutput(
      videoTracks: [videoTrack],
      videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: readerPixelFormat]
    )
    videoOutput.videoComposition = videoComposition
    videoOutput.alwaysCopiesSampleData = false
    guard reader.canAdd(videoOutput) else {
      throw CorteError.export("No se pudo preparar la lectura de video.")
    }
    reader.add(videoOutput)

    var audioOutput: AVAssetReaderAudioMixOutput?
    if let audioTrack = try await asset.loadTracks(withMediaType: .audio).first {
      let output = AVAssetReaderAudioMixOutput(audioTracks: [audioTrack], audioSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: 48_000,
        AVNumberOfChannelsKey: 2,
        AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false,
      ])
      output.alwaysCopiesSampleData = false
      if reader.canAdd(output) {
        reader.add(output)
        audioOutput = output
      }
    }

    return (reader, videoOutput, audioOutput)
  }

  private static func makeWriter(
    output: URL,
    width: Int,
    height: Int,
    frameRate: Int32,
    hasAudio: Bool,
    renderer: WatermarkRenderer?
  ) throws -> (AVAssetWriter, AVAssetWriterInput, AVAssetWriterInputPixelBufferAdaptor?, AVAssetWriterInput?) {
    let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true

    let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: BitrateLadder.videoBitsPerSecond(forHeight: height),
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        AVVideoAllowFrameReorderingKey: true,
        AVVideoMaxKeyFrameIntervalKey: frameRate * 2,
        AVVideoExpectedSourceFrameRateKey: frameRate,
        AVVideoH264EntropyModeKey: AVVideoH264EntropyModeCABAC,
      ],
      AVVideoColorPropertiesKey: [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
      ],
    ])
    videoInput.expectsMediaDataInRealTime = false
    guard writer.canAdd(videoInput) else {
      throw CorteError.export("H.264 por hardware no está disponible.")
    }
    writer.add(videoInput)

    let adaptor: AVAssetWriterInputPixelBufferAdaptor?
    if let renderer {
      var attributes: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
        kCVPixelBufferMetalCompatibilityKey as String: true,
      ]
      if !renderer.useGPU {
        attributes[kCVPixelBufferCGImageCompatibilityKey as String] = true
        attributes[kCVPixelBufferCGBitmapContextCompatibilityKey as String] = true
      }
      adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: videoInput,
        sourcePixelBufferAttributes: attributes
      )
    } else {
      adaptor = nil
    }

    var audioInput: AVAssetWriterInput?
    if hasAudio {
      let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: 48_000,
        AVNumberOfChannelsKey: 2,
        AVEncoderBitRateKey: 192_000,
      ])
      input.expectsMediaDataInRealTime = false
      if writer.canAdd(input) {
        writer.add(input)
        audioInput = input
      }
    }

    return (writer, videoInput, adaptor, audioInput)
  }

  private static func appendVideoSample(
    _ sample: CMSampleBuffer,
    videoInput: AVAssetWriterInput,
    writer: AVAssetWriter,
    renderer: WatermarkRenderer?,
    adaptor: AVAssetWriterInputPixelBufferAdaptor?
  ) -> Result<Void, Error> {
    guard let renderer, let adaptor else {
      return videoInput.append(sample)
        ? .success(())
        : .failure(writer.error ?? CorteError.export("Falló un cuadro de la pasada final."))
    }

    guard let source = CMSampleBufferGetImageBuffer(sample) else {
      return .failure(CorteError.export("El cuadro de video no contiene buffer de imagen."))
    }
    guard let pool = adaptor.pixelBufferPool else {
      return .failure(CorteError.export("No se pudo obtener el pool de buffers de video."))
    }
    var destBuffer: CVPixelBuffer?
    let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &destBuffer)
    guard status == kCVReturnSuccess, let dest = destBuffer else {
      return .failure(CorteError.export("No se pudo reservar memoria de video (código \(status))."))
    }
    guard renderer.render(source: source, into: dest) else {
      return .failure(CorteError.export("Falló el estampado de la marca de agua."))
    }
    let pts = CMSampleBufferGetPresentationTimeStamp(sample)
    return adaptor.append(dest, withPresentationTime: pts)
      ? .success(())
      : .failure(writer.error ?? CorteError.export("Falló un cuadro de la pasada final."))
  }

  private static func pumpTrack(
    _ output: AVAssetReaderOutput,
    into input: AVAssetWriterInput,
    on queue: DispatchQueue,
    group: DispatchGroup,
    state: ExportStateBox,
    reader: AVAssetReader,
    readFailureMessage: String,
    append: @escaping (CMSampleBuffer) -> Result<Void, Error>
  ) {
    group.enter()
    var trackFinished = false
    func finishTrack() {
      guard !trackFinished else { return }
      trackFinished = true
      input.markAsFinished()
      group.leave()
    }

    input.requestMediaDataWhenReady(on: queue) {
      while input.isReadyForMoreMediaData {
        if state.isCancelled {
          finishTrack()
          return
        }
        var shouldReturn = false
        autoreleasepool {
          guard let sample = output.copyNextSampleBuffer() else {
            if reader.status == .failed {
              state.fail(reader.error ?? CorteError.export(readFailureMessage))
            }
            finishTrack()
            shouldReturn = true
            return
          }
          if case .failure(let error) = append(sample) {
            state.fail(error)
            finishTrack()
            shouldReturn = true
          }
        }
        if shouldReturn { return }
      }
    }
  }

  private static func write(
    asset: AVComposition,
    videoComposition: AVVideoComposition,
    output: URL,
    width: Int,
    height: Int,
    frameRate: Int32,
    renderer: WatermarkRenderer?
  ) async throws {
    defer { renderer?.clearCaches() }

    if FileManager.default.fileExists(atPath: output.path) {
      try FileManager.default.removeItem(at: output)
    }

    let (reader, videoOutput, audioOutput) = try await makeReader(
      asset: asset,
      videoComposition: videoComposition,
      renderer: renderer
    )
    let (writer, videoInput, adaptor, audioInput) = try makeWriter(
      output: output,
      width: width,
      height: height,
      frameRate: frameRate,
      hasAudio: audioOutput != nil,
      renderer: renderer
    )

    try Task.checkCancellation()
    guard reader.startReading() else {
      throw CorteError.export(reader.error?.localizedDescription ?? "No se pudo leer la composición.")
    }
    guard writer.startWriting() else {
      reader.cancelReading()
      try? FileManager.default.removeItem(at: output)
      throw CorteError.export(writer.error?.localizedDescription ?? "No se pudo empezar a escribir el mp4.")
    }
    writer.startSession(atSourceTime: .zero)

    let stateBox = ExportStateBox(reader: reader, writer: writer, outputURL: output)

    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        stateBox.attach(continuation: continuation)

        let group = DispatchGroup()
        let queue = DispatchQueue(label: "app.corte.export", qos: .utility)

        pumpTrack(
          videoOutput,
          into: videoInput,
          on: queue,
          group: group,
          state: stateBox,
          reader: reader,
          readFailureMessage: "La lectura del maestro falló."
        ) { sample in
          appendVideoSample(
            sample,
            videoInput: videoInput,
            writer: writer,
            renderer: renderer,
            adaptor: adaptor
          )
        }

        if let audioOutput, let audioInput {
          pumpTrack(
            audioOutput,
            into: audioInput,
            on: queue,
            group: group,
            state: stateBox,
            reader: reader,
            readFailureMessage: "La lectura del audio falló."
          ) { sample in
            audioInput.append(sample)
              ? .success(())
              : .failure(writer.error ?? CorteError.export("Falló el audio en la pasada final."))
          }
        }

        group.notify(queue: queue) {
          guard stateBox.beginFinishWriting() else { return }
          writer.finishWriting {
            if stateBox.isCancelled {
              stateBox.removePartialOutput()
              return
            }
            if writer.status == .completed {
              stateBox.succeed()
            } else {
              stateBox.fail(
                writer.error ?? CorteError.export("La exportación no terminó."),
                cancelWriter: false
              )
            }
          }
        }
      }
    } onCancel: {
      stateBox.fail(CancellationError())
    }
  }
}

private final class ExportStateBox: @unchecked Sendable {
  private let lock = NSLock()
  private var continuation: CheckedContinuation<Void, Error>?
  private var resumed = false
  private var cancelled = false
  private var finishing = false
  private let reader: AVAssetReader
  private let writer: AVAssetWriter
  private let outputURL: URL

  init(reader: AVAssetReader, writer: AVAssetWriter, outputURL: URL) {
    self.reader = reader
    self.writer = writer
    self.outputURL = outputURL
  }

  func attach(continuation: CheckedContinuation<Void, Error>) {
    let pendingCancel: Bool
    lock.lock()
    pendingCancel = cancelled
    if !pendingCancel {
      self.continuation = continuation
    }
    lock.unlock()
    if pendingCancel {
      continuation.resume(throwing: CancellationError())
    }
  }

  var isCancelled: Bool {
    lock.lock()
    defer { lock.unlock() }
    return cancelled
  }

  func beginFinishWriting() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    if resumed || cancelled || finishing { return false }
    finishing = true
    return true
  }

  func removePartialOutput() {
    try? FileManager.default.removeItem(at: outputURL)
  }

  func fail(_ error: Error, cancelWriter: Bool = true) {
    let cont: CheckedContinuation<Void, Error>?
    let shouldCancelReader: Bool
    let shouldCancelWriter: Bool
    let shouldRemove: Bool
    lock.lock()
    shouldCancelReader = !cancelled && !finishing
    shouldCancelWriter = cancelWriter && !cancelled && !finishing
    shouldRemove = !finishing || !cancelWriter
    cancelled = true
    if !resumed {
      resumed = true
      cont = continuation
      continuation = nil
    } else {
      cont = nil
    }
    lock.unlock()

    if shouldCancelReader { reader.cancelReading() }
    if shouldCancelWriter { writer.cancelWriting() }
    if shouldRemove { try? FileManager.default.removeItem(at: outputURL) }
    cont?.resume(throwing: error)
  }

  func succeed() {
    let cont: CheckedContinuation<Void, Error>?
    lock.lock()
    if !resumed && !cancelled {
      resumed = true
      cont = continuation
      continuation = nil
    } else {
      cont = nil
    }
    lock.unlock()
    cont?.resume(returning: ())
  }
}
