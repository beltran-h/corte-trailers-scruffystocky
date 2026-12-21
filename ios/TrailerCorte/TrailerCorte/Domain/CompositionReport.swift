import Foundation

enum CompositionReport {
  static func render(_ result: AssemblyResult, meta: ReportMeta) -> String {
    var lines: [String] = [
      "CORTE composicion.txt",
      "video: \(meta.videoName)",
      "sets: \(meta.setCount)",
      String(format: "clip_s: %.3f", meta.clipDuration),
      String(format: "seg1: %.4f %.4f", meta.seg1.start, meta.seg1.end),
      String(format: "seg2: %.4f %.4f", meta.seg2.start, meta.seg2.end),
      "finales: \(result.trailers.count)",
      "",
    ]
    for trailer in result.trailers {
      let sequence = trailer.clips.map { String(format: "%02d", $0.slot) }.joined(separator: " > ")
      lines.append("TRAILER \(trailer.index) base \(trailer.baseLetter)")
      lines.append("clips: \(trailer.clips.count)")
      lines.append("orden: \(sequence)")
      for (offset, clip) in trailer.clips.enumerated() {
        lines.append(
          "\(offset + 1) \(String(format: "%02d", clip.slot)) \(clip.id) \(String(format: "%.4f", clip.start)) \(Timecode.format(clip.start)) \(clip.role.rawValue)\(clip.star ? " ESTRELLA" : "")"
        )
      }
      lines.append("")
    }
    lines.append("USOS")
    if result.uses.isEmpty {
      lines.append("ninguno")
    } else {
      for key in result.uses.keys.sorted() {
        lines.append("\(key) \(result.uses[key] ?? 0)")
      }
    }
    lines.append("")
    lines.append("NOTAS")
    lines.append(result.notes.isEmpty ? "ninguna" : result.notes.joined(separator: "\n"))
    lines.append("")
    return lines.joined(separator: "\n")
  }
}
