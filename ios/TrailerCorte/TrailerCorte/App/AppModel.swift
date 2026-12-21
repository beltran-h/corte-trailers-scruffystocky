import AVFoundation
import Observation
import UIKit

@MainActor
@Observable
final class AppModel {
  enum Step: String {
    case source, zones, swipe, assembly, export
  }

  var step: Step = .source
  var sessionID = UUID().uuidString
  var videoURL: URL?
  var videoName = ""
  var duration = 0.0
  var setCount = CorteLimits.defaultSets
  var clipDuration = CorteLimits.defaultClipDuration
  var seg1 = TimeRange(start: 0, end: 0)
  var seg2 = TimeRange(start: 0, end: 0)
  var seed: UInt32 = 1
  var candidates: [ClipCandidate] = []
  var cursor = 0
  var finalCount = 8
  var plans: AssemblyResult?
  var watermark: UIImage?
  var watermarkName: String?
  var banner: String?
  var exporting = false
  var exportStatus = ""
  var exportURLs: [URL] = []
  let player = LoopPlayer()

  private var scoped = false
  private var pendingRestore: SessionDocument?

  var currentClip: ClipCandidate? {
    candidates.indices.contains(cursor) ? candidates[cursor] : nil
  }

  var sirveCount: Int { candidates.filter { $0.keep == true }.count }
  var starCount: Int { candidates.filter { $0.star }.count }
  var noCount: Int { candidates.filter { $0.keep == false }.count }
  var letterCount: Int { Set(candidates.map(\.letter)).count }

  func restore() async {
    guard let document = try? SessionStore.loadLatest() else { return }
    apply(document)
    if let name = document.watermarkFile,
       let folder = try? SessionStore.sessionFolder(document.id) {
      watermark = UIImage(contentsOfFile: folder.appendingPathComponent(name).path)
    }
    guard let data = document.videoBookmark else {
      pendingRestore = document
      step = .source
      banner = "Volvé a elegir \(document.videoName) para retomar. El swipe quedó guardado."
      return
    }
    var stale = false
    guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale),
          url.startAccessingSecurityScopedResource() else {
      pendingRestore = document
      step = .source
      videoURL = nil
      banner = "Volvé a elegir \(document.videoName) para retomar. El swipe quedó guardado."
      return
    }
    scoped = true
    videoURL = url
    player.load(url: url)
  }

  func importVideo(url: URL, name: String, scoped: Bool) async {
    if let pending = pendingRestore, pending.videoName == name {
      releaseVideoAccess()
      self.scoped = scoped
      videoURL = url
      player.load(url: url)
      pendingRestore = nil
      banner = "Sesión recuperada."
      if step == .swipe { playCurrent() }
      persist()
      return
    }
    do {
      let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
      let seconds = try await asset.load(.duration).seconds
      guard seconds.isFinite, seconds > 1 else { throw CorteError.unreadableVideo }
      releaseVideoAccess()
      sessionID = UUID().uuidString
      self.scoped = scoped
      videoURL = url
      videoName = name
      duration = seconds
      candidates = []
      cursor = 0
      plans = nil
      seed = UInt32.random(in: 1...UInt32.max)
      if let suggested = SetupValidation.suggestSegments(duration: seconds, clipDuration: clipDuration) {
        seg1 = suggested.seg1
        seg2 = suggested.seg2
        banner = nil
      } else {
        seg1 = TimeRange(start: 0, end: min(seconds, clipDuration))
        seg2 = TimeRange(start: seg1.end, end: seconds)
        banner = "El video es corto para 7 fragmentos de \(clipDuration) s."
      }
      step = .zones
      player.load(url: url)
      player.seek(to: seg1.start)
      persist()
    } catch {
      banner = error.localizedDescription
    }
  }

  func importWatermark(url: URL) {
    let accessing = url.startAccessingSecurityScopedResource()
    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
    guard let image = UIImage(contentsOfFile: url.path) else {
      banner = "El PNG no se pudo leer."
      return
    }
    watermark = image
    watermarkName = "watermark.png"
    do {
      let folder = try SessionStore.sessionFolder(sessionID)
      if let data = image.pngData() {
        try data.write(to: folder.appendingPathComponent("watermark.png"), options: .atomic)
      }
      persist()
      banner = "Marca guardada. Se aplica sola en la pasada final."
    } catch {
      banner = error.localizedDescription
    }
  }

  func issues() -> [SetupIssue] {
    SetupValidation.issues(SetupInput(
      setCount: setCount,
      clipDuration: clipDuration,
      seg1: seg1,
      seg2: seg2,
      duration: duration > 0 ? duration : nil
    ))
  }

  func reflow() {
    guard let suggested = SetupValidation.suggestSegments(duration: duration, clipDuration: clipDuration) else { return }
    seg1 = suggested.seg1
    seg2 = suggested.seg2
    player.seek(to: seg1.start)
  }

  func generate() {
    let found = issues()
    guard found.isEmpty else {
      banner = found.map(\.message).joined(separator: " ")
      return
    }
    do {
      seed = UInt32.random(in: 1...UInt32.max)
      candidates = try StratifiedSampler.make(currentInput(), seed: seed)
      cursor = 0
      plans = nil
      finalCount = BitrateLadder.suggestedFinalCount(setCount: setCount)
      step = .swipe
      banner = "\(candidates.count) fragmentos en memoria. Todavía no se cortó nada."
      persist()
      playCurrent()
    } catch {
      banner = error.localizedDescription
    }
  }

  func decide(keep: Bool, star: Bool = false) {
    guard candidates.indices.contains(cursor) else { return }
    candidates[cursor].keep = keep || star
    candidates[cursor].star = star
    cursor += 1
    persist()
    if cursor >= candidates.count {
      player.pause()
      step = .assembly
      banner = nil
    } else {
      playCurrent()
    }
  }

  func undo() {
    guard cursor > 0 else { return }
    cursor -= 1
    candidates[cursor].keep = nil
    candidates[cursor].star = false
    step = .swipe
    persist()
    playCurrent()
  }

  func finish(approveRest: Bool) {
    guard !candidates.isEmpty else { return }
    if cursor < candidates.count {
      for index in cursor..<candidates.count {
        candidates[index].keep = approveRest
      }
      cursor = candidates.count
    }
    player.pause()
    step = .assembly
    banner = nil
    persist()
  }

  func resetProject() {
    let oldID = sessionID
    player.stop()
    releaseVideoAccess()
    videoURL = nil
    try? SessionStore.deleteSession(oldID)
    try? SessionStore.clearLatest()
    sessionID = UUID().uuidString
    videoName = ""
    duration = 0
    setCount = CorteLimits.defaultSets
    clipDuration = CorteLimits.defaultClipDuration
    seg1 = TimeRange(start: 0, end: 0)
    seg2 = TimeRange(start: 0, end: 0)
    seed = 1
    candidates = []
    cursor = 0
    finalCount = 8
    plans = nil
    watermark = nil
    watermarkName = nil
    banner = "Proyecto cerrado. Cargá otro video."
    exporting = false
    exportStatus = ""
    exportURLs = []
    pendingRestore = nil
    step = .source
  }

  func build() {
    guard letterCount > 0 else { return }
    finalCount = min(max(1, finalCount), letterCount)
    do {
      plans = try TrailerAssembler.assemble(candidates: candidates, finalCount: finalCount)
      banner = plans?.notes.first
      persist()
    } catch {
      plans = nil
      banner = error.localizedDescription
    }
  }

  func writeManifest() throws -> URL {
    guard let plans else { throw CorteError.export("Todavía no hay trailers armados.") }
    let folder = try SessionStore.exportFolder(sessionID)
    let report = folder.appendingPathComponent("composicion.txt")
    try CompositionReport.render(plans, meta: reportMeta()).write(to: report, atomically: true, encoding: .utf8)
    return report
  }

  private func reportMeta() -> ReportMeta {
    ReportMeta(
      videoName: videoName,
      setCount: letterCount,
      clipDuration: clipDuration,
      seg1: seg1,
      seg2: seg2
    )
  }

  func exportAll() async {
    guard let videoURL, let plans else { return }
    exporting = true
    exportStatus = "Preparando"
    defer { exporting = false }
    do {
      let folder = try SessionStore.exportFolder(sessionID)
      let report = folder.appendingPathComponent("composicion.txt")
      try CompositionReport.render(plans, meta: reportMeta()).write(to: report, atomically: true, encoding: .utf8)
      var urls: [URL] = []
      for plan in plans.trailers {
        exportStatus = "Exportando \(plan.index) de \(plans.trailers.count). En el simulador tarda."
        let url = try await TrailerExporter.exportTrailer(
          master: videoURL,
          plan: plan,
          watermark: watermark,
          directory: folder
        )
        urls.append(url)
      }
      exportURLs = urls + [report]
      exportStatus = "Listo"
      step = .export
      persist()
    } catch {
      banner = error.localizedDescription
    }
  }

  func playCurrent() {
    guard let clip = currentClip, let videoURL else { return }
    player.load(url: videoURL)
    player.playLoop(start: clip.start, duration: clip.duration)
  }

  private func currentInput() -> SetupInput {
    SetupInput(setCount: setCount, clipDuration: clipDuration, seg1: seg1, seg2: seg2, duration: duration)
  }

  private func releaseVideoAccess() {
    if scoped, let videoURL {
      videoURL.stopAccessingSecurityScopedResource()
    }
    scoped = false
  }

  private func apply(_ document: SessionDocument) {
    sessionID = document.id
    videoName = document.videoName
    duration = document.duration
    setCount = document.setCount
    clipDuration = document.clipDuration
    seg1 = document.seg1
    seg2 = document.seg2
    seed = document.seed
    candidates = document.candidates
    cursor = document.cursor
    finalCount = document.finalCount
    step = Step(rawValue: document.step) ?? .source
    watermarkName = document.watermarkFile
  }

  private func persist() {
    let bookmark = videoURL.flatMap { url in
      try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
    }
    let document = SessionDocument(
      schema: 1,
      id: sessionID,
      videoBookmark: bookmark,
      videoName: videoName,
      duration: duration,
      setCount: setCount,
      clipDuration: clipDuration,
      seg1: seg1,
      seg2: seg2,
      seed: seed,
      candidates: candidates,
      cursor: cursor,
      finalCount: finalCount,
      step: step.rawValue,
      watermarkFile: watermark == nil ? nil : "watermark.png"
    )
    try? SessionStore.save(document)
  }
}
