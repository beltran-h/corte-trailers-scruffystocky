import AVFoundation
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

    guard let watermark else { return composition }
    let parent = CALayer()
    let videoLayer = CALayer()
    parent.frame = CGRect(origin: .zero, size: renderSize)
    videoLayer.frame = parent.frame
    parent.isGeometryFlipped = true

    let normalized = normalizedImage(watermark)
    let logo = CALayer()
    logo.contents = normalized.cgImage
    logo.contentsGravity = .resizeAspect
    let logoWidth = renderSize.width * WatermarkSpec.widthFraction
    let aspect = normalized.size.height / max(normalized.size.width, 1)
    let logoHeight = logoWidth * aspect
    let x = renderSize.width * WatermarkSpec.marginLeft
    let y = renderSize.height - (renderSize.height * WatermarkSpec.marginBottom) - logoHeight
    logo.frame = CGRect(x: x, y: y, width: logoWidth, height: logoHeight)
    logo.opacity = Float(WatermarkSpec.opacity)
    parent.addSublayer(videoLayer)
    parent.addSublayer(logo)
    composition.animationTool = AVVideoCompositionCoreAnimationTool(
      postProcessingAsVideoLayer: videoLayer,
      in: parent
    )
    return composition
  }

  private static func normalizedImage(_ image: UIImage) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
    return renderer.image { _ in
      image.draw(in: CGRect(origin: .zero, size: image.size))
    }
  }
}
