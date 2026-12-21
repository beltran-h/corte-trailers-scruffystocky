import Foundation

enum CorteLimits {
  static let minSets = 1
  static let maxSets = 26
  static let defaultSets = 14
  static let defaultClipDuration = 5.5
  static let slotCount = 7
  static let minClipDuration = 1.0
  static let maxClipDuration = 15.0
}

enum WatermarkSpec {
  static let widthFraction = 0.50
  static let opacity = 0.55
  static let marginLeft = 0.05
  static let marginBottom = 0.05
}

enum SlotName {
  static let all: [Int: String] = [
    1: "Previa",
    2: "Sexto 1",
    3: "Sexto 2",
    4: "Sexto 3",
    5: "Sexto 4",
    6: "Sexto 5",
    7: "Sexto 6",
  ]
}

struct TimeRange: Codable, Equatable, Sendable {
  var start: Double
  var end: Double
  var duration: Double { end - start }
}

struct ClipCandidate: Codable, Equatable, Identifiable, Sendable {
  var letter: String
  var slot: Int
  var start: Double
  var duration: Double
  var keep: Bool?
  var star: Bool

  var id: String { Self.makeID(letter: letter, slot: slot) }

  init(letter: String, slot: Int, start: Double, duration: Double, keep: Bool?, star: Bool = false) {
    self.letter = letter
    self.slot = slot
    self.start = start
    self.duration = duration
    self.keep = keep
    self.star = star
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    letter = try container.decode(String.self, forKey: .letter)
    slot = try container.decode(Int.self, forKey: .slot)
    start = try container.decode(Double.self, forKey: .start)
    duration = try container.decode(Double.self, forKey: .duration)
    keep = try container.decodeIfPresent(Bool.self, forKey: .keep)
    star = try container.decodeIfPresent(Bool.self, forKey: .star) ?? false
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(letter, forKey: .letter)
    try container.encode(slot, forKey: .slot)
    try container.encode(start, forKey: .start)
    try container.encode(duration, forKey: .duration)
    try container.encodeIfPresent(keep, forKey: .keep)
    try container.encode(star, forKey: .star)
  }

  private enum CodingKeys: String, CodingKey {
    case letter, slot, start, duration, keep, star
  }

  static func makeID(letter: String, slot: Int) -> String {
    String(format: "%@-%02d", letter, slot)
  }
}

enum ClipRole: String, Codable, Sendable {
  case propio = "PROPIO"
  case prestado = "PRESTADO"
}

struct PlacedClip: Codable, Equatable, Sendable {
  var id: String
  var letter: String
  var slot: Int
  var start: Double
  var duration: Double
  var role: ClipRole
  var star: Bool = false
}

struct TrailerPlan: Codable, Equatable, Sendable {
  var index: Int
  var baseLetter: String
  var clips: [PlacedClip]
}

struct AssemblyResult: Codable, Equatable, Sendable {
  var trailers: [TrailerPlan]
  var uses: [String: Int]
  var notes: [String]
}

struct SetupIssue: Equatable, Sendable {
  var code: String
  var message: String
}

struct SetupInput: Sendable {
  var setCount: Int
  var clipDuration: Double
  var seg1: TimeRange
  var seg2: TimeRange
  var duration: Double?
}

struct ReportMeta: Equatable, Sendable {
  var videoName: String
  var setCount: Int
  var clipDuration: Double
  var seg1: TimeRange
  var seg2: TimeRange
}

struct Inventory: Equatable, Sendable {
  var approved: Int
  var discarded: Int
  var pending: Int
  var bySlot: [Int: Int]
}

nonisolated enum CorteError: Error, Equatable, LocalizedError {
  case setup([SetupIssue])
  case noType01
  case noHook
  case badCount
  case invariant
  case unreadableVideo
  case export(String)

  var errorDescription: String? {
    switch self {
    case .setup(let issues):
      return issues.map(\.message).joined(separator: " ")
    case .noType01:
      return "Hace falta al menos un fragmento 01 aprobado."
    case .noHook:
      return "Hace falta al menos un fragmento 03 o 04 aprobado para la apertura."
    case .badCount:
      return "La cantidad de trailers tiene que estar entre 1 y la cantidad de sets."
    case .invariant:
      return "El armado quedó en un estado imposible."
    case .unreadableVideo:
      return "No se pudo leer el video maestro."
    case .export(let message):
      return message
    }
  }
}

enum Letters {
  static func letter(for index: Int) -> String {
    String(UnicodeScalar(65 + index)!)
  }

  static func index(of letter: String) -> Int {
    Int(letter.unicodeScalars.first?.value ?? 65) - 65
  }
}

enum CorteInventory {
  static func make(_ candidates: [ClipCandidate]) -> Inventory {
    var bySlot: [Int: Int] = [:]
    for slot in 1...CorteLimits.slotCount { bySlot[slot] = 0 }
    var approved = 0
    var discarded = 0
    var pending = 0
    for clip in candidates {
      if clip.keep == true {
        approved += 1
        bySlot[clip.slot, default: 0] += 1
      } else if clip.keep == false {
        discarded += 1
      } else {
        pending += 1
      }
    }
    return Inventory(approved: approved, discarded: discarded, pending: pending, bySlot: bySlot)
  }
}
