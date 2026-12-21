import Foundation

/// Arma los trailers finales sobre los clips con keep == true.
///
/// Primero se gastan los fragmentos que todavía no se usaron. Recién cuando no
/// queda ninguno libre se repite el menos usado. El 03/04 de apertura y el 01
/// se respetan solo si eso no obliga a repetir.
enum TrailerAssembler {
  static func assemble(candidates: [ClipCandidate], finalCount: Int) throws -> AssemblyResult {
    let letters = Array(Set(candidates.map(\.letter))).sorted {
      Letters.index(of: $0) < Letters.index(of: $1)
    }
    if finalCount < 1 || finalCount > letters.count {
      throw CorteError.badCount
    }
    let approved = candidates.filter { $0.keep == true }
    if approved.isEmpty {
      throw CorteError.export("No hay fragmentos aprobados.")
    }

    var uses: [String: Int] = [:]
    for clip in approved { uses[clip.id] = 0 }
    var notes: [String] = []
    var trailers: [TrailerPlan] = []

    for index in 0..<finalCount {
      let baseLetter = letters[index]
      var picks: [(ClipCandidate, ClipRole)] = []
      var repeated = false

      for clip in approved where clip.letter == baseLetter {
        picks.append((clip, .propio))
        uses[clip.id, default: 0] += 1
      }

      let ownCount = picks.count
      let target = ownCount == CorteLimits.slotCount ? CorteLimits.slotCount : 6
      while picks.count < target {
        guard let next = pickNext(approved: approved, picks: picks, uses: uses) else {
          notes.append("Trailer \(index + 1) (\(baseLetter)) quedó en \(picks.count) clips: no había más fragmentos.")
          break
        }
        if (uses[next.id] ?? 0) > 0 { repeated = true }
        let role: ClipRole = next.letter == baseLetter ? .propio : .prestado
        picks.append((next, role))
        uses[next.id, default: 0] += 1
      }
      if repeated {
        notes.append("Trailer \(index + 1) (\(baseLetter)) repitió algún fragmento: ya no quedaban sin usar.")
      }

      trailers.append(TrailerPlan(
        index: index + 1,
        baseLetter: baseLetter,
        clips: ordered(picks, base: baseLetter)
      ))
    }

    let stars = approved.filter(\.star)
    if !stars.isEmpty {
      trailers = placeStars(trailers, stars: stars, notes: &notes)
    }

    var used: [String: Int] = [:]
    for trailer in trailers {
      for clip in trailer.clips {
        used[clip.id, default: 0] += 1
      }
    }
    return AssemblyResult(trailers: trailers, uses: used, notes: notes)
  }

  /// Entre los que no están en este trailer, elige el de menor uso global.
  /// Si hay empate, prioriza un tipo que el trailer todavía no tiene,
  /// y entre esos el 03, el 04 y el 01. Nunca salta a un uso mayor
  /// mientras exista uno menor.
  private static func pickNext(
    approved: [ClipCandidate],
    picks: [(ClipCandidate, ClipRole)],
    uses: [String: Int]
  ) -> ClipCandidate? {
    let taken = Set(picks.map(\.0.id))
    let slots = Set(picks.map(\.0.slot))
    let free = approved.filter { !taken.contains($0.id) }
    guard let least = free.map({ uses[$0.id] ?? 0 }).min() else { return nil }
    return free.filter { (uses[$0.id] ?? 0) == least }.min { lhs, rhs in
      rank(lhs, slots: slots) < rank(rhs, slots: slots)
    }
  }

  private static func rank(_ clip: ClipCandidate, slots: Set<Int>) -> (Int, Int, String) {
    let already = slots.contains(clip.slot) ? 1 : 0
    let shape: Int
    if already == 1 {
      shape = 10 + clip.slot
    } else {
      switch clip.slot {
      case 3: shape = 0
      case 4: shape = 1
      case 1: shape = 2
      default: shape = 3 + clip.slot
      }
    }
    return (already, shape, clip.id)
  }

  private static func ordered(_ picks: [(ClipCandidate, ClipRole)], base: String) -> [PlacedClip] {
    let placed = picks.map { item in
      PlacedClip(
        id: item.0.id,
        letter: item.0.letter,
        slot: item.0.slot,
        start: item.0.start,
        duration: item.0.duration,
        role: item.1,
        star: item.0.star
      )
    }
    return ordered(placed, base: base)
  }

  private static func ordered(_ clips: [PlacedClip], base: String) -> [PlacedClip] {
    let own03 = clips.first { $0.letter == base && $0.slot == 3 }
    let own04 = clips.first { $0.letter == base && $0.slot == 4 }
    let opener = own03 ?? own04 ?? clips.first { $0.slot == 3 } ?? clips.first { $0.slot == 4 }
    var rest = clips
    if let opener {
      rest.removeAll { $0.id == opener.id }
    }
    let ones = rest.filter { $0.slot == 1 }.sorted { $0.id < $1.id }
    rest.removeAll { $0.slot == 1 }
    rest.sort { lhs, rhs in
      if lhs.slot != rhs.slot { return lhs.slot < rhs.slot }
      return lhs.id < rhs.id
    }
    var sequence: [PlacedClip] = []
    if let opener { sequence.append(opener) }
    sequence.append(contentsOf: ones)
    sequence.append(contentsOf: rest)
    return sequence
  }

  /// Mete cada estrella en los trailers 1…6. Si ese número ya está ocupado,
  /// reemplaza al fragmento que no es estrella.
  private static func placeStars(
    _ trailers: [TrailerPlan],
    stars: [ClipCandidate],
    notes: inout [String]
  ) -> [TrailerPlan] {
    var trailers = trailers
    let limit = min(6, trailers.count)
    guard limit > 0 else { return trailers }
    let sorted = stars.sorted { lhs, rhs in
      if lhs.slot != rhs.slot { return lhs.slot < rhs.slot }
      return lhs.id < rhs.id
    }
    for star in sorted {
      for index in trailers.indices {
        for clipIndex in trailers[index].clips.indices where trailers[index].clips[clipIndex].id == star.id {
          trailers[index].clips[clipIndex].star = true
        }
      }
      if trailers.prefix(limit).contains(where: { $0.clips.contains { $0.id == star.id } }) {
        continue
      }
      if limit < trailers.count {
        for index in limit..<trailers.count {
          trailers[index].clips.removeAll { $0.id == star.id }
        }
      }
      guard let target = bestStarIndex(trailers, limit: limit, star: star) else {
        notes.append("La estrella \(star.id) no cupo en los trailers 01 a \(String(format: "%02d", limit)): cada uno ya tiene una estrella \(String(format: "%02d", star.slot)).")
        continue
      }
      let placed = PlacedClip(
        id: star.id,
        letter: star.letter,
        slot: star.slot,
        start: star.start,
        duration: star.duration,
        role: star.letter == trailers[target].baseLetter ? .propio : .prestado,
        star: true
      )
      if let idx = trailers[target].clips.firstIndex(where: { $0.slot == star.slot && !$0.star }) {
        let replaced = trailers[target].clips[idx].id
        trailers[target].clips[idx] = placed
        notes.append("Estrella \(star.id) reemplazó a \(replaced) en el trailer \(target + 1).")
      } else if !trailers[target].clips.contains(where: { $0.slot == star.slot }) {
        trailers[target].clips.append(placed)
        notes.append("Estrella \(star.id) entró en el trailer \(target + 1).")
      }
      trailers[target].clips = ordered(trailers[target].clips, base: trailers[target].baseLetter)
    }
    return trailers
  }

  private static func bestStarIndex(_ trailers: [TrailerPlan], limit: Int, star: ClipCandidate) -> Int? {
    let indexes = Array(0..<limit).filter { index in
      !trailers[index].clips.contains { $0.id == star.id }
    }
    func score(_ index: Int) -> (Int, Int, Int, Int) {
      let trailer = trailers[index]
      let same = trailer.clips.filter { $0.slot == star.slot }
      let fit = same.contains { !$0.star } ? 0 : (same.isEmpty ? 1 : 2)
      let own = trailer.baseLetter == star.letter ? 0 : 1
      let starCount = trailer.clips.filter(\.star).count
      return (fit, own, starCount, index)
    }
    guard let index = indexes.min(by: { score($0) < score($1) }), score(index).0 < 2 else { return nil }
    return index
  }
}
