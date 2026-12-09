import XCTest
@testable import TrailerCorte

final class EngineTests: XCTestCase {
  func testMulberryMatchesTheWebEngine() {
    var rng = Mulberry32(seed: 42)
    let expected = [0.601103751920, 0.448290558998, 0.852465793490, 0.669734041439, 0.174813898746]
    for want in expected {
      XCTAssertEqual(rng.nextUnit(), want, accuracy: 1e-12)
    }
  }

  func testTimecode() {
    XCTAssertEqual(Timecode.parse("90"), 90)
    XCTAssertEqual(Timecode.parse("1:30"), 90)
    XCTAssertEqual(Timecode.parse("00:01:30.5"), 90.5)
    XCTAssertEqual(Timecode.parse("1:02:03,25"), 3723.25)
    XCTAssertNil(Timecode.parse("nope"))
    XCTAssertEqual(Timecode.format(90.5), "00:01:30.50")
  }

  func testBitrate() {
    XCTAssertEqual(BitrateLadder.videoBitsPerSecond(forHeight: 720), 4_000_000)
    XCTAssertEqual(BitrateLadder.videoBitsPerSecond(forHeight: 1080), 8_000_000)
    XCTAssertEqual(BitrateLadder.videoBitsPerSecond(forHeight: 2160), 35_000_000)
    XCTAssertEqual(BitrateLadder.videoBitsPerSecond(forHeight: 3000), 45_000_000)
  }

  func testSuggestAndReject() {
    XCTAssertNil(SetupValidation.suggestSegments(duration: 30, clipDuration: 5.5))
    let tight = SetupValidation.suggestSegments(duration: 38.5, clipDuration: 5.5)
    XCTAssertNotNil(tight)
    if let tight {
      XCTAssertTrue(SetupValidation.issues(SetupInput(setCount: 2, clipDuration: 5.5, seg1: tight.seg1, seg2: tight.seg2, duration: 38.5)).isEmpty)
    }
    let bad = SetupValidation.issues(SetupInput(
      setCount: 14,
      clipDuration: 5.5,
      seg1: TimeRange(start: 0, end: 5),
      seg2: TimeRange(start: 4, end: 20),
      duration: 40
    ))
    XCTAssertTrue(bad.contains { $0.code == "SEG1_SHORT" })
    XCTAssertTrue(bad.contains { $0.code == "OVERLAP" })
    XCTAssertTrue(bad.contains { $0.code == "SEG2_SHORT" })
  }

  func testSampleParityWithTheWebEngine() throws {
    let clips = try StratifiedSampler.make(SetupInput(
      setCount: 3,
      clipDuration: 5.5,
      seg1: TimeRange(start: 10, end: 30),
      seg2: TimeRange(start: 40, end: 100),
      duration: 120
    ), seed: 42)
    let expected = [
      1: 23.704513,
      2: 43.918375,
      3: 54.096234,
      4: 60.897613,
      5: 72.370716,
      6: 82.651815,
      7: 93.716978,
    ]
    for clip in clips where clip.letter == "A" {
      XCTAssertEqual(clip.start, expected[clip.slot] ?? -1, accuracy: 0.000001, "slot \(clip.slot)")
    }
    XCTAssertEqual(clips.count, 21)
  }

  func testSampleStaysInsideWindows() throws {
    let seg1 = TimeRange(start: 10, end: 40)
    let seg2 = TimeRange(start: 50, end: 110)
    let clips = try StratifiedSampler.make(SetupInput(setCount: 4, clipDuration: 5.5, seg1: seg1, seg2: seg2, duration: 120), seed: 7)
    XCTAssertEqual(clips.count, 28)
    for slot in 1...7 {
      let group = clips.filter { $0.slot == slot }
      let windowStart = slot == 1 ? seg1.start : seg2.start + (Double(slot - 2) * seg2.duration / 6)
      let windowEnd = slot == 1 ? seg1.end : seg2.start + (Double(slot - 1) * seg2.duration / 6)
      for clip in group {
        XCTAssertGreaterThanOrEqual(clip.start, windowStart - 1e-6)
        XCTAssertLessThanOrEqual(clip.start + clip.duration, windowEnd + 1e-6)
      }
    }
  }

  func testFullSetOpensOn03Then01() throws {
    let result = try TrailerAssembler.assemble(candidates: grid(["A", "B"]) { _, _ in true }, finalCount: 1)
    let trailer = try XCTUnwrap(result.trailers.first)
    XCTAssertEqual(trailer.clips.map(\.slot), [3, 1, 2, 4, 5, 6, 7])
    XCTAssertTrue(trailer.clips.allSatisfy { $0.role == .propio })
    XCTAssertEqual(result.uses["A-03"], 1)
    XCTAssertNil(result.uses["B-01"])
  }

  func testBorrowsLeastUsed01WithoutDroppingOwnClips() throws {
    let clips = grid(["A", "B", "C", "D"]) { letter, slot in
      !((letter == "A" || letter == "B") && slot == 1)
    }
    let result = try TrailerAssembler.assemble(candidates: clips, finalCount: 2)
    let first = try XCTUnwrap(result.trailers.first)
    XCTAssertEqual(first.clips.count, 7)
    XCTAssertEqual(first.clips[0].id, "A-03")
    XCTAssertEqual(first.clips[1].id, "C-01")
    XCTAssertEqual(first.clips[1].role, .prestado)
    XCTAssertEqual(result.trailers[1].clips[1].id, "D-01")
    XCTAssertEqual(result.uses["C-01"], 1)
    XCTAssertEqual(result.uses["D-01"], 1)
  }

  func testOpenerPrefersOwn04OverBorrowed03() throws {
    let clips = grid(["A", "B"]) { letter, slot in
      letter == "A" ? (slot == 1 || slot == 4 || slot == 5) : true
    }
    let result = try TrailerAssembler.assemble(candidates: clips, finalCount: 1)
    let trailer = try XCTUnwrap(result.trailers.first)
    XCTAssertEqual(trailer.clips.map(\.slot), [4, 1, 2, 3, 5, 6])
    XCTAssertEqual(trailer.clips[0].id, "A-04")
    XCTAssertEqual(trailer.clips[0].role, .propio)
    XCTAssertTrue(trailer.clips.contains { $0.id == "B-03" && $0.role == .prestado })
  }

  func testRejectedBaseIsRebuiltFromSurplus() throws {
    let clips = grid(["A", "B"]) { letter, _ in letter == "B" }
    let result = try TrailerAssembler.assemble(candidates: clips, finalCount: 1)
    let trailer = try XCTUnwrap(result.trailers.first)
    XCTAssertEqual(trailer.baseLetter, "A")
    XCTAssertEqual(trailer.clips.count, 6)
    XCTAssertEqual(trailer.clips.map(\.slot), [3, 1, 2, 4, 5, 6])
    XCTAssertTrue(trailer.clips.allSatisfy { $0.role == .prestado && $0.letter == "B" })
  }

  func testMissingHookFails() {
    let clips = grid(["A"]) { _, slot in slot != 3 && slot != 4 }
    XCTAssertThrowsError(try TrailerAssembler.assemble(candidates: clips, finalCount: 1)) { error in
      XCTAssertEqual(error as? CorteError, .noHook)
    }
  }

  func testReportMarksRoles() throws {
    let clips = grid(["A", "B"]) { letter, slot in !(letter == "A" && slot == 1) }
    let result = try TrailerAssembler.assemble(candidates: clips, finalCount: 1)
    let text = CompositionReport.render(result, meta: ReportMeta(
      videoName: "maestro.mp4",
      setCount: 2,
      clipDuration: 5.5,
      seg1: TimeRange(start: 1, end: 20),
      seg2: TimeRange(start: 30, end: 90)
    ))
    XCTAssertTrue(text.contains("TRAILER 1 base A"))
    XCTAssertTrue(text.contains("PRESTADO"))
    XCTAssertTrue(text.contains("PROPIO"))
    XCTAssertTrue(text.contains("USOS"))
  }

  private func grid(_ letters: [String], _ keeps: (String, Int) -> Bool) -> [ClipCandidate] {
    var clips: [ClipCandidate] = []
    for letter in letters {
      for slot in 1...7 {
        clips.append(ClipCandidate(letter: letter, slot: slot, start: Double(slot) * 10, duration: 5.5, keep: keeps(letter, slot)))
      }
    }
    return clips
  }
}
