import Foundation

/// Arma los trailers finales sobre los clips con keep == true.
/// No corta video: devuelve el orden y si cada puesto es propio o prestado.
///
/// Piso de 6, no techo. Si la letra tiene sus 7 aprobados, se quedan los 7.
/// Si no, se rellena hasta 6 (01 + cinco de 02…07). Nunca se descarta un clip
/// propio para bajar de un total que ya superó 6 al prestar el 01 o el hook.
enum TrailerAssembler {
  static func assemble(candidates: [ClipCandidate], finalCount: Int) throws -> AssemblyResult {
    let letters = Array(Set(candidates.map(\.letter))).sorted {
      Letters.index(of: $0) < Letters.index(of: $1)
    }
    if finalCount < 1 || finalCount > letters.count {
      throw CorteError.badCount
    }
    let approved = candidates.filter { $0.keep == true }
    if !approved.contains(where: { $0.slot == 1 }) { throw CorteError.noType01 }
    if !approved.contains(where: { $0.slot == 3 || $0.slot == 4 }) { throw CorteError.noHook }

    var uses: [String: Int] = [:]
    for clip in approved { uses[clip.id] = 0 }
    var notes: [String] = []
    var trailers: [TrailerPlan] = []

    for index in 0..<finalCount {
      let baseLetter = letters[index]
      var selected: [Int: PlacedClip] = [:]
      var blocked = Set<String>()

      func take(_ clip: ClipCandidate, role: ClipRole) {
        let placed = PlacedClip(
          id: clip.id,
          letter: clip.letter,
          slot: clip.slot,
          start: clip.start,
          duration: clip.duration,
          role: role
        )
        selected[clip.slot] = placed
        blocked.insert(placed.id)
        uses[placed.id, default: 0] += 1
      }

      for clip in approved where clip.letter == baseLetter {
        take(clip, role: .propio)
      }

      if selected[1] == nil {
        guard let borrowed = pickLeastUsed(approved.filter { $0.slot == 1 }, uses: uses, blocked: blocked) else {
          throw CorteError.noType01
        }
        take(borrowed, role: .prestado)
      }

      if selected[3] == nil && selected[4] == nil {
        guard let borrowed = pickLeastUsed(approved.filter { $0.slot == 3 || $0.slot == 4 }, uses: uses, blocked: blocked) else {
          throw CorteError.noHook
        }
        take(borrowed, role: .prestado)
      }

      let ownCount = approved.filter { $0.letter == baseLetter }.count
      let target = ownCount == CorteLimits.slotCount ? CorteLimits.slotCount : 6
      while selected.count < target {
        let missing = [2, 3, 4, 5, 6, 7].filter { selected[$0] == nil }
        if missing.isEmpty { break }
        var best: ClipCandidate?
        var bestUses = Int.max
        var bestID = ""
        for slot in missing {
          guard let pick = pickLeastUsed(approved.filter { $0.slot == slot }, uses: uses, blocked: blocked) else { continue }
          let count = uses[pick.id] ?? 0
          if count < bestUses || (count == bestUses && (best == nil || pick.id < bestID)) {
            best = pick
            bestUses = count
            bestID = pick.id
          }
        }
        guard let best else {
          notes.append("Trailer \(index + 1) (\(baseLetter)) quedó en \(selected.count) clips: no había más tipos libres.")
          break
        }
        take(best, role: .prestado)
      }

      let ownHooks = [3, 4].filter { selected[$0]?.role == .propio }
      guard let opener = ownHooks.first ?? [3, 4].first(where: { selected[$0] != nil }), selected[1] != nil else {
        throw CorteError.invariant
      }
      let rest = [2, 3, 4, 5, 6, 7].filter { $0 != opener && selected[$0] != nil }
      let order = [opener, 1] + rest
      trailers.append(TrailerPlan(
        index: index + 1,
        baseLetter: baseLetter,
        clips: order.compactMap { selected[$0] }
      ))
    }

    var used: [String: Int] = [:]
    for key in uses.keys.sorted() {
      if let count = uses[key], count > 0 { used[key] = count }
    }
    return AssemblyResult(trailers: trailers, uses: used, notes: notes)
  }

  private static func pickLeastUsed(_ pool: [ClipCandidate], uses: [String: Int], blocked: Set<String>) -> ClipCandidate? {
    var best: ClipCandidate?
    var bestUses = Int.max
    var bestID = ""
    for clip in pool {
      if blocked.contains(clip.id) { continue }
      let count = uses[clip.id] ?? 0
      if count < bestUses || (count == bestUses && (best == nil || clip.id < bestID)) {
        best = clip
        bestUses = count
        bestID = clip.id
      }
    }
    return best
  }
}
