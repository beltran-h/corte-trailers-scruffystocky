import AVFoundation
import CoreMedia

enum HDRDetect {
  /// HLG (arib-std-b67) o PQ (smpte2084).
  static func isHDR(_ asset: AVAsset) async throws -> Bool {
    guard let track = try await asset.loadTracks(withMediaType: .video).first else { return false }
    let formats = try await track.load(.formatDescriptions)
    for format in formats {
      guard let extensions = CMFormatDescriptionGetExtensions(format) as? [String: Any] else { continue }
      let transfer = (extensions[kCVImageBufferTransferFunctionKey as String] as? String) ?? ""
      let normalized = transfer.lowercased()
      if normalized.contains("2100")
        || normalized.contains("2084")
        || normalized.contains("hlg")
        || normalized.contains("arib")
        || normalized.contains("pq")
        || transfer == (kCVImageBufferTransferFunction_ITU_R_2100_HLG as String)
        || transfer == (kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String) {
        return true
      }
    }
    return false
  }
}
