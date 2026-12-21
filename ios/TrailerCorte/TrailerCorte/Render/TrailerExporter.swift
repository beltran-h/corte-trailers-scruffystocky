@preconcurrency import AVFoundation
import CoreVideo
import UIKit

struct ExportProduct: Sendable {
  var videos: [URL]
  var report: URL
}

/// Una sola pasada por trailer: recorta los rangos del maestro, los concatena
/// y estampa el PNG. No existe un render previo de los ~100 candidatos.
enum TrailerExporter {
  static func export(
    master: URL,
    plans: [TrailerPlan],
    meta: ReportMeta,
    result: AssemblyResult,
    watermark: UIImage?,
    directory: URL,
    onProgress: @escaping @Sendable (String) -> Void
  ) async throws -> ExportProduct {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let reportURL = directory.appendingPathComponent("composicion.txt")
    try CompositionReport.render(result, meta: meta).write(to: reportURL, atomically: true, encoding: .utf8)

    var videos: [URL] = []
    for plan in plans {
      onProgress("Trailer \(plan.index) de \(plans.count)")
      let url = try await exportTrailer(master: master, plan: plan, watermark: watermark, directory: directory)
      videos.append(url)
    }
    onProgress("Listo")
    return ExportProduct(videos: videos, report: reportURL)
  }

  static func exportTrailer(master: URL, plan: TrailerPlan, watermark: UIImage?, directory: URL) async throws -> URL {
    let asset = AVURLAsset(url: master, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    guard let sourceVideo = try await asset.loadTracks(withMediaType: .video).first else {
      throw CorteError.export("El maestro no tiene video.")
    }
    let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first
    let natural = try await sourceVideo.load(.naturalSize)
    let preferred = try await sourceVideo.load(.preferredTransform)
    let transformed = CGRect(origin: .zero, size: natural).applying(preferred)
    let transform = preferred.concatenating(CGAffineTransform(translationX: -transformed.origin.x, y: -transformed.origin.y))
    let width = even(abs(transformed.width))
    let height = even(abs(transformed.height))
    let renderSize = CGSize(width: width, height: height)

    let composition = AVMutableComposition()
    guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
      throw CorteError.export("No se pudo crear la pista de video.")
    }
    let audioTrack = sourceAudio == nil
      ? nil
      : composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)

    var cursor = CMTime.zero
    let assetDuration = try await asset.load(.duration)
    for clip in plan.clips {
      let start = CMTime(seconds: clip.start, preferredTimescale: 600)
      var duration = CMTime(seconds: clip.duration, preferredTimescale: 600)
      let room = CMTimeSubtract(assetDuration, start)
      if CMTimeCompare(duration, room) > 0 { duration = room }
      if CMTimeCompare(duration, .zero) <= 0 {
        throw CorteError.export("El fragmento \(clip.id) queda fuera del maestro.")
      }
      let range = CMTimeRange(start: start, duration: duration)
      try videoTrack.insertTimeRange(range, of: sourceVideo, at: cursor)
      if let sourceAudio, let audioTrack {
        try audioTrack.insertTimeRange(range, of: sourceAudio, at: cursor)
      }
      cursor = CMTimeAdd(cursor, duration)
    }

    let fps = try await sourceVideo.load(.nominalFrameRate)
    let rate = Int32(max(1, (fps > 1 ? fps : 30).rounded()))
    let hdr = try await HDRDetect.isHDR(asset)
    let videoComposition = WatermarkCompositor.make(
      videoTrack: videoTrack,
      duration: cursor,
      renderSize: renderSize,
      transform: transform,
      frameDuration: CMTime(value: 1, timescale: rate),
      toneMapHDR: hdr,
      watermark: watermark
    )
    let output = directory.appendingPathComponent(String(format: "trailer-%02d-%@.mp4", plan.index, plan.baseLetter))
    try await write(
      asset: composition,
      videoComposition: videoComposition,
      output: output,
      width: width,
      height: height,
      frameRate: rate,
      watermark: watermark
    )
    return output
  }

  private static func even(_ value: CGFloat) -> Int {
    var number = Int(value.rounded())
    if number % 2 != 0 { number -= 1 }
    return max(2, number)
  }

  private static func write(
    asset: AVComposition,
    videoComposition: AVVideoComposition,
    output: URL,
    width: Int,
    height: Int,
    frameRate: Int32,
    watermark: UIImage?
  ) async throws {
    if FileManager.default.fileExists(atPath: output.path) {
      try FileManager.default.removeItem(at: output)
    }
    let reader = try AVAssetReader(asset: asset)
    guard let videoTrack = asset.tracks(withMediaType: .video).first else {
      throw CorteError.export("La composición no tiene video.")
    }
    let pixelFormat: OSType = watermark == nil
      ? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
      : kCVPixelFormatType_32BGRA
    let videoOutput = AVAssetReaderVideoCompositionOutput(videoTracks: [videoTrack], videoSettings: [
      kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
    ])
    videoOutput.videoComposition = videoComposition
    videoOutput.alwaysCopiesSampleData = false
    guard reader.canAdd(videoOutput) else { throw CorteError.export("No se pudo preparar la lectura de video.") }
    reader.add(videoOutput)

    var audioOutput: AVAssetReaderAudioMixOutput?
    if let audioTrack = asset.tracks(withMediaType: .audio).first {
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

    let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true
    let bitrate = BitrateLadder.videoBitsPerSecond(forHeight: height)
    let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: bitrate,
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
    guard writer.canAdd(videoInput) else { throw CorteError.export("H.264 por hardware no está disponible.") }
    writer.add(videoInput)

    var audioInput: AVAssetWriterInput?
    if audioOutput != nil {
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

    guard reader.startReading() else {
      throw CorteError.export(reader.error?.localizedDescription ?? "No se pudo leer la composición.")
    }
    guard writer.startWriting() else {
      throw CorteError.export(writer.error?.localizedDescription ?? "No se pudo empezar a escribir el mp4.")
    }
    writer.startSession(atSourceTime: .zero)

    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      Task.detached(priority: .utility) {
        let group = DispatchGroup()
        let queue = DispatchQueue(label: "app.corte.export", qos: .utility)
      let gate = NSLock()
      var resumed = false
      nonisolated(unsafe) let reader = reader
      nonisolated(unsafe) let writer = writer

      func resume(_ result: Result<Void, Error>) {
        gate.lock()
        defer { gate.unlock() }
        if resumed { return }
        resumed = true
        continuation.resume(with: result)
      }

      func pump(_ output: AVAssetReaderOutput, into input: AVAssetWriterInput, stamp: Bool) {
        group.enter()
        nonisolated(unsafe) let output = output
        nonisolated(unsafe) let input = input
        input.requestMediaDataWhenReady(on: queue) {
          while input.isReadyForMoreMediaData {
            if let sample = output.copyNextSampleBuffer() {
              let frame: CMSampleBuffer
              if stamp, let watermark {
                frame = WatermarkStamp.apply(sample, image: watermark)
              } else {
                frame = sample
              }
              if !input.append(frame) {
                reader.cancelReading()
                input.markAsFinished()
                resume(.failure(writer.error ?? CorteError.export("Falló un cuadro de la pasada final.")))
                group.leave()
                return
              }
            } else {
              if reader.status == .failed {
                resume(.failure(reader.error ?? CorteError.export("La lectura del maestro falló.")))
              }
              input.markAsFinished()
              group.leave()
              return
            }
          }
        }
      }

      pump(videoOutput, into: videoInput, stamp: watermark != nil)
      if let audioOutput, let audioInput {
        pump(audioOutput, into: audioInput, stamp: false)
      }

      group.notify(queue: queue) {
        gate.lock()
        let already = resumed
        gate.unlock()
        if already { return }
        writer.finishWriting {
          if writer.status == .completed {
            resume(.success(()))
          } else {
            resume(.failure(writer.error ?? CorteError.export("La exportación no terminó.")))
          }
        }
      }
      }
    }
  }
}
