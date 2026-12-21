import AVFoundation
import CoreMedia
import UIKit

enum WatermarkCompositor {
  static func make(
    videoTrack: AVAssetTrack,
    duration: CMTime,
    renderSize: CGSize,
    transform: CGAffineTransform,
    frameDuration: CMTime,
    toneMapHDR: Bool,
    watermark: UIImage?
  ) -> AVMutableVideoComposition {
    let instruction = AVMutableVideoCompositionInstruction()
    instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
    let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
    layerInstruction.setTransform(transform, at: .zero)
    instruction.layerInstructions = [layerInstruction]

    let composition = AVMutableVideoComposition()
    composition.instructions = [instruction]
    composition.renderSize = renderSize
    composition.frameDuration = frameDuration
    if toneMapHDR {
      composition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
      composition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
      composition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
    }
    _ = watermark
    return composition
  }
}

nonisolated enum WatermarkStamp {
  private static let lock = NSLock()
  private static var frames = 0

  /// Misma colocación que ffmpeg: ancho 50 %, opacidad 0.55,
  /// 5 % desde la izquierda y 5 % desde abajo.
  /// Se dibuja con Core Graphics. Core Image en el simulador se queda
  /// esperando una superficie y la pantalla no pasa de "Trailer 1".
  static func apply(_ sample: CMSampleBuffer, image: UIImage) -> CMSampleBuffer {
    guard let source = CMSampleBufferGetImageBuffer(sample),
          let cgImage = image.cgImage else { return sample }
    let width = CVPixelBufferGetWidth(source)
    let height = CVPixelBufferGetHeight(source)
    guard width > 1, height > 1, CVPixelBufferGetPlaneCount(source) == 0 else { return sample }

    var dest: CVPixelBuffer?
    let created = CVPixelBufferCreate(
      kCFAllocatorDefault,
      width,
      height,
      kCVPixelFormatType_32BGRA,
      [
        kCVPixelBufferCGImageCompatibilityKey as String: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
      ] as CFDictionary,
      &dest
    )
    guard created == kCVReturnSuccess, let dest else { return sample }

    CVPixelBufferLockBaseAddress(source, .readOnly)
    CVPixelBufferLockBaseAddress(dest, [])
    defer {
      CVPixelBufferUnlockBaseAddress(source, .readOnly)
      CVPixelBufferUnlockBaseAddress(dest, [])
    }
    guard let srcBase = CVPixelBufferGetBaseAddress(source),
          let dstBase = CVPixelBufferGetBaseAddress(dest) else { return sample }
    let srcStride = CVPixelBufferGetBytesPerRow(source)
    let dstStride = CVPixelBufferGetBytesPerRow(dest)
    let rowBytes = min(srcStride, dstStride)
    for row in 0..<height {
      memcpy(
        dstBase.advanced(by: row * dstStride),
        srcBase.advanced(by: row * srcStride),
        rowBytes
      )
    }

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
    guard let ctx = CGContext(
      data: dstBase,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: dstStride,
      space: colorSpace,
      bitmapInfo: bitmapInfo
    ) else { return sample }

    let logoWidth = CGFloat(width) * WatermarkSpec.widthFraction
    let logoHeight = logoWidth * CGFloat(cgImage.height) / CGFloat(max(cgImage.width, 1))
    let originX = CGFloat(width) * WatermarkSpec.marginLeft
    let originY = CGFloat(height) - logoHeight - CGFloat(height) * WatermarkSpec.marginBottom
    ctx.saveGState()
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    UIGraphicsPushContext(ctx)
    image.draw(in: CGRect(x: originX, y: originY, width: logoWidth, height: logoHeight), blendMode: .normal, alpha: WatermarkSpec.opacity)
    UIGraphicsPopContext()
    ctx.restoreGState()

    lock.lock()
    frames += 1
    let count = frames
    lock.unlock()
    if count == 1 || count % 30 == 0 {
      print("[Corte] marca en cuadro \(count)")
    }

    var format: CMVideoFormatDescription?
    guard CMVideoFormatDescriptionCreateForImageBuffer(
      allocator: kCFAllocatorDefault,
      imageBuffer: dest,
      formatDescriptionOut: &format
    ) == noErr, let format else { return sample }

    var timing = CMSampleTimingInfo(
      duration: CMSampleBufferGetDuration(sample),
      presentationTimeStamp: CMSampleBufferGetPresentationTimeStamp(sample),
      decodeTimeStamp: CMSampleBufferGetDecodeTimeStamp(sample)
    )
    var output: CMSampleBuffer?
    let status = CMSampleBufferCreateForImageBuffer(
      allocator: kCFAllocatorDefault,
      imageBuffer: dest,
      dataReady: true,
      makeDataReadyCallback: nil,
      refcon: nil,
      formatDescription: format,
      sampleTiming: &timing,
      sampleBufferOut: &output
    )
    guard status == noErr, let output else { return sample }
    return output
  }
}
