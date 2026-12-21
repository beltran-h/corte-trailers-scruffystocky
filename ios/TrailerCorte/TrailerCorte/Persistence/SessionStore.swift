import Foundation

struct SessionDocument: Codable, Equatable, Sendable {
  var schema: Int
  var id: String
  var videoBookmark: Data?
  var videoName: String
  var duration: Double
  var setCount: Int
  var clipDuration: Double
  var seg1: TimeRange
  var seg2: TimeRange
  var seed: UInt32
  var candidates: [ClipCandidate]
  var cursor: Int
  var finalCount: Int
  var step: String
  var watermarkFile: String?
}

enum SessionStore {
  static func directory() throws -> URL {
    let base = try FileManager.default.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    let folder = base.appendingPathComponent("Corte", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  static func sessionFolder(_ id: String) throws -> URL {
    let folder = try directory().appendingPathComponent(id, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  static func documentURL(_ id: String) throws -> URL {
    try sessionFolder(id).appendingPathComponent("corte-memoria.json")
  }

  static func save(_ document: SessionDocument) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(document)
    try data.write(to: try documentURL(document.id), options: .atomic)
    try data.write(to: try directory().appendingPathComponent("latest.json"), options: .atomic)
  }

  static func loadLatest() throws -> SessionDocument? {
    let url = try directory().appendingPathComponent("latest.json")
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    let data = try Data(contentsOf: url)
    return try JSONDecoder().decode(SessionDocument.self, from: data)
  }

  static func clearLatest() throws {
    let url = try directory().appendingPathComponent("latest.json")
    if FileManager.default.fileExists(atPath: url.path) {
      try FileManager.default.removeItem(at: url)
    }
  }

  static func deleteSession(_ id: String) throws {
    let folder = try directory().appendingPathComponent(id, isDirectory: true)
    if FileManager.default.fileExists(atPath: folder.path) {
      try FileManager.default.removeItem(at: folder)
    }
  }

  static func exportFolder(_ id: String) throws -> URL {
    let folder = try sessionFolder(id).appendingPathComponent("export", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }
}
