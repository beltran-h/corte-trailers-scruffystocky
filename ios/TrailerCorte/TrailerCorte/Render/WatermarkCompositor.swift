import AVFoundation
import CoreImage
import CoreMedia
import Metal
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

/// Renderizador reutilizable para toda la tanda de trailers.
/// - En iPhone físico usa GPU (Metal + `CIContext`) con `cacheIntermediates: false`,
///   lee NV12 directo sin copiar buffers en CPU y no retiene el bitmap `CGImage`.
/// - En Simulator (o si Metal no está disponible) usa Core Graphics con el PNG
///   ya escalado y con opacidad horneada una sola vez.
final class WatermarkRenderer: @unchecked Sendable {
  let useGPU: Bool

  private let ciContext: CIContext?
  private let colorSpace: CGColorSpace
  private let bakedCGImage: CGImage?
  private let watermarkCI: CIImage?
  private let bounds: CGRect
  private let logoRect: CGRect

  init?(watermark: UIImage, renderSize: CGSize) {
    let width = Int(renderSize.width)
    let height = Int(renderSize.height)
    guard width > 1, height > 1,
          watermark.size.width > 0, watermark.size.height > 0 else {
      return nil
    }

    let logoWidth = max(1, (renderSize.width * WatermarkSpec.widthFraction).rounded())
    let logoHeight = max(1, (logoWidth * watermark.size.height / watermark.size.width).rounded())

    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = false
    let imageRenderer = UIGraphicsImageRenderer(
      size: CGSize(width: logoWidth, height: logoHeight),
      format: format
    )
    let rendered = imageRenderer.image { _ in
      watermark.draw(
        in: CGRect(x: 0, y: 0, width: logoWidth, height: logoHeight),
        blendMode: .normal,
        alpha: WatermarkSpec.opacity
      )
    }
    guard let baked = rendered.cgImage else { return nil }

    let originX = renderSize.width * WatermarkSpec.marginLeft
    let originY = renderSize.height * WatermarkSpec.marginBottom
    let colorSpace = CGColorSpace(name: CGColorSpace.itur_709) ?? CGColorSpaceCreateDeviceRGB()

    self.colorSpace = colorSpace
    self.bounds = CGRect(origin: .zero, size: renderSize)
    self.logoRect = CGRect(x: originX, y: originY, width: logoWidth, height: logoHeight)

    #if targetEnvironment(simulator)
    self.ciContext = nil
    self.watermarkCI = nil
    self.bakedCGImage = baked
    self.useGPU = false
    #else
    if let device = MTLCreateSystemDefaultDevice() {
      self.ciContext = CIContext(mtlDevice: device, options: [
        .workingColorSpace: colorSpace,
        .outputColorSpace: colorSpace,
        .cacheIntermediates: false,
      ])
      self.watermarkCI = CIImage(cgImage: baked)
        .transformed(by: CGAffineTransform(translationX: originX, y: originY))
      self.bakedCGImage = nil
      self.useGPU = true
    } else {
      self.ciContext = nil
      self.watermarkCI = nil
      self.bakedCGImage = baked
      self.useGPU = false
    }
    #endif
  }

  /// Libera cachés temporales de GPU/Metal entre trailers.
  func clearCaches() {
    ciContext?.clearCaches()
  }

  /// Compone `source` + marca de agua dentro de `dest` (buffer reciclado del pool).
  func render(source: CVPixelBuffer, into dest: CVPixelBuffer) -> Bool {
    if let ciContext, let watermarkCI {
      let base = CIImage(cvPixelBuffer: source)
      let composited = watermarkCI.composited(over: base).cropped(to: bounds)
      ciContext.render(composited, to: dest, bounds: bounds, colorSpace: colorSpace)
      return true
    }

    guard let bakedCGImage,
          CVPixelBufferGetPlaneCount(source) == 0,
          CVPixelBufferGetPlaneCount(dest) == 0 else {
      return false
    }
    let width = CVPixelBufferGetWidth(dest)
    let height = CVPixelBufferGetHeight(dest)
    guard width > 1, height > 1,
          CVPixelBufferGetWidth(source) == width,
          CVPixelBufferGetHeight(source) == height else {
      return false
    }

    guard CVPixelBufferLockBaseAddress(source, .readOnly) == kCVReturnSuccess else {
      return false
    }
    defer { CVPixelBufferUnlockBaseAddress(source, .readOnly) }

    guard CVPixelBufferLockBaseAddress(dest, []) == kCVReturnSuccess else {
      return false
    }
    defer { CVPixelBufferUnlockBaseAddress(dest, []) }

    guard let srcBase = CVPixelBufferGetBaseAddress(source),
          let dstBase = CVPixelBufferGetBaseAddress(dest) else {
      return false
    }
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

    let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
    guard let ctx = CGContext(
      data: dstBase,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: dstStride,
      space: colorSpace,
      bitmapInfo: bitmapInfo
    ) else {
      return false
    }
    ctx.draw(bakedCGImage, in: logoRect)
    return true
  }
}
