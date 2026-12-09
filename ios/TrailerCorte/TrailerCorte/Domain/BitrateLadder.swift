import Foundation

/// Escalera de bitrate de video para la pasada final H.264.
/// El audio va aparte, AAC 192 kbps.
enum BitrateLadder {
  static func videoBitsPerSecond(forHeight height: Int) -> Int {
    switch height {
    case ...720: return 4_000_000
    case ...1080: return 8_000_000
    case ...1440: return 16_000_000
    case ...2160: return 35_000_000
    default: return 45_000_000
    }
  }

  static func suggestedFinalCount(setCount: Int) -> Int {
    setCount >= 12 ? 8 : max(1, setCount)
  }
}
