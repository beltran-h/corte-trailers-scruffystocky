import Foundation

enum Timecode {
  static func format(_ seconds: Double) -> String {
    let sign = seconds < 0 ? "-" : ""
    let safe = seconds.isFinite ? abs(seconds) : 0
    let hours = Int(safe / 3600)
    let minutes = Int(safe.truncatingRemainder(dividingBy: 3600) / 60)
    let secs = safe.truncatingRemainder(dividingBy: 60)
    let whole = Int(secs)
    let centiseconds = min(99, Int((secs - Double(whole)) * 100 + 1e-6))
    return String(format: "%@%02d:%02d:%02d.%02d", sign, hours, minutes, whole, centiseconds)
  }

  static func parse(_ input: String) -> Double? {
    let raw = input.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    if raw.isEmpty { return nil }
    let parts = raw.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
    if parts.contains(where: { Double($0) == nil }) { return nil }
    switch parts.count {
    case 1:
      return Double(parts[0])
    case 2:
      guard let minutes = Double(parts[0]), let seconds = Double(parts[1]) else { return nil }
      return minutes * 60 + seconds
    case 3:
      guard let hours = Double(parts[0]), let minutes = Double(parts[1]), let seconds = Double(parts[2]) else { return nil }
      return hours * 3600 + minutes * 60 + seconds
    default:
      return nil
    }
  }
}
