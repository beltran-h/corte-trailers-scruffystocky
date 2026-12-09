import Foundation

enum SetupValidation {
  static func issues(_ input: SetupInput) -> [SetupIssue] {
    var issues: [SetupIssue] = []
    if input.setCount < CorteLimits.minSets || input.setCount > CorteLimits.maxSets {
      issues.append(SetupIssue(code: "SETS", message: "Los sets van de \(CorteLimits.minSets) a \(CorteLimits.maxSets)."))
    }
    if input.clipDuration < CorteLimits.minClipDuration || input.clipDuration > CorteLimits.maxClipDuration {
      issues.append(SetupIssue(code: "CLIP", message: "La duración de cada fragmento tiene que estar entre 1 y 15 segundos."))
    }
    if !input.seg1.start.isFinite || !input.seg1.end.isFinite || !input.seg2.start.isFinite || !input.seg2.end.isFinite {
      issues.append(SetupIssue(code: "NAN", message: "Hay un tiempo inválido."))
    }
    if input.seg1.start < -1e-6 || input.seg2.start < -1e-6 {
      issues.append(SetupIssue(code: "NEG", message: "Los tiempos no pueden ser negativos."))
    }
    if let duration = input.duration, duration > 0 {
      if input.seg1.end > duration + 0.05 || input.seg2.end > duration + 0.05 {
        issues.append(SetupIssue(code: "PAST_END", message: "Un marcador queda después del final del video."))
      }
    }
    if input.seg1.duration + 1e-6 < input.clipDuration {
      issues.append(SetupIssue(
        code: "SEG1_SHORT",
        message: String(format: "La previa necesita al menos %.1f s para el slot 01.", input.clipDuration)
      ))
    }
    if input.seg2.duration + 1e-6 < 6 * input.clipDuration {
      issues.append(SetupIssue(
        code: "SEG2_SHORT",
        message: String(format: "La acción necesita al menos %.1f s (6 fragmentos).", 6 * input.clipDuration)
      ))
    }
    if input.seg1.end > input.seg2.start + 1e-6 {
      issues.append(SetupIssue(
        code: "OVERLAP",
        message: "La previa y la acción no pueden superponerse. Dejá la transición afuera."
      ))
    }
    return issues
  }

  static func suggestSegments(duration: Double, clipDuration: Double) -> (seg1: TimeRange, seg2: TimeRange)? {
    guard duration > 0, clipDuration > 0 else { return nil }
    let minTotal = 7 * clipDuration
    if duration + 1e-6 < minTotal { return nil }
    let seg1Len = min(max(clipDuration * 3, duration * 0.14), duration * 0.3)
    let seg2Len = max(6 * clipDuration, duration * 0.5)
    let head = duration * 0.06
    let gap = duration * 0.06
    let tail = duration - head - seg1Len - gap - seg2Len
    if tail >= -1e-6 {
      let seg1 = TimeRange(start: head, end: head + seg1Len)
      let seg2Start = seg1.end + gap
      return (seg1, TimeRange(start: seg2Start, end: seg2Start + seg2Len))
    }
    if duration + 1e-6 >= seg1Len + seg2Len {
      return (TimeRange(start: 0, end: seg1Len), TimeRange(start: seg1Len, end: seg1Len + seg2Len))
    }
    return (
      TimeRange(start: 0, end: clipDuration),
      TimeRange(start: clipDuration, end: clipDuration + 6 * clipDuration)
    )
  }
}
