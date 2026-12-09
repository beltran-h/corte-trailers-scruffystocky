import Foundation

/// Muestreo estratificado sin escribir archivos.
/// Por cada slot se parte la ventana de inicios válidos (fin − duración del clip)
/// en N estratos, se barajan con Fisher-Yates y cada inicio cae en el 98% de su estrato.
/// El slot 01 usa solo el segmento 1. Los slots 02…07 usan un sexto cada uno del segmento 2.
enum StratifiedSampler {
  static func make(_ input: SetupInput, seed: UInt32) throws -> [ClipCandidate] {
    let issues = SetupValidation.issues(input)
    if !issues.isEmpty { throw CorteError.setup(issues) }

    var rng = Mulberry32(seed: seed)
    var bySlot: [Int: [Double]] = [:]
    for slot in 1...CorteLimits.slotCount {
      bySlot[slot] = sampleStarts(window(slot, input: input), setCount: input.setCount, rng: &rng)
    }

    var clips: [ClipCandidate] = []
    clips.reserveCapacity(input.setCount * CorteLimits.slotCount)
    for setIndex in 0..<input.setCount {
      let letter = Letters.letter(for: setIndex)
      for slot in 1...CorteLimits.slotCount {
        clips.append(ClipCandidate(
          letter: letter,
          slot: slot,
          start: bySlot[slot]?[setIndex] ?? input.seg1.start,
          duration: input.clipDuration,
          keep: nil
        ))
      }
    }
    return clips
  }

  private struct SlotWindow {
    var start: Double
    var length: Double
  }

  private static func window(_ slot: Int, input: SetupInput) -> SlotWindow {
    if slot == 1 {
      return SlotWindow(start: input.seg1.start, length: max(0, input.seg1.duration - input.clipDuration))
    }
    let zoneLen = input.seg2.duration / 6
    let zoneStart = input.seg2.start + Double(slot - 2) * zoneLen
    return SlotWindow(start: zoneStart, length: max(0, zoneLen - input.clipDuration))
  }

  private static func sampleStarts(_ window: SlotWindow, setCount: Int, rng: inout Mulberry32) -> [Double] {
    if window.length <= 1e-9 {
      return Array(repeating: window.start, count: setCount)
    }
    let stratum = window.length / Double(setCount)
    var order = Array(0..<setCount)
    var index = order.count - 1
    while index > 0 {
      let swapIndex = Int(rng.nextUnit() * Double(index + 1))
      order.swapAt(index, min(swapIndex, index))
      index -= 1
    }
    return order.map { stratumIndex in
      let stratumStart = window.start + Double(stratumIndex) * stratum
      let start = stratumStart + rng.nextUnit() * stratum * 0.98
      return min(window.start + window.length, max(window.start, start))
    }
  }
}
