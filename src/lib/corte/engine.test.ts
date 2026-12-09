import assert from "node:assert/strict";
import test from "node:test";
import {
  AssembleError,
  assembleTrailers,
  clipID,
  inventory,
  mulberry32,
  parseTimecode,
  renderComposition,
  sampleCandidates,
  setupIssues,
  suggestSegments,
  videoBitrate,
  type ClipCandidate,
} from "./engine.ts";

function clip(letter: string, slot: number, keep: boolean | null = true, start = slot): ClipCandidate {
  return { letter, slot, start, duration: 5.5, keep };
}

function grid(letters: string[], keeps: (letter: string, slot: number) => boolean | null = () => true): ClipCandidate[] {
  const clips: ClipCandidate[] = [];
  for (const letter of letters) {
    for (let slot = 1; slot <= 7; slot += 1) clips.push(clip(letter, slot, keeps(letter, slot), slot * 10));
  }
  return clips;
}

test("mulberry32 is stable", () => {
  const next = mulberry32(42);
  const values = [next(), next(), next(), next(), next()];
  assert.deepEqual(
    values.map((value) => Number(value.toFixed(10))),
    [0.6011037519, 0.448290559, 0.8524657935, 0.6697340414, 0.1748138987],
  );
});

test("parse timecode", () => {
  assert.equal(parseTimecode("90"), 90);
  assert.equal(parseTimecode("1:30"), 90);
  assert.equal(parseTimecode("00:01:30.5"), 90.5);
  assert.equal(parseTimecode("1:02:03,25"), 3723.25);
  assert.equal(parseTimecode("nope"), null);
});

test("bitrate ladder", () => {
  assert.equal(videoBitrate(720), 4_000_000);
  assert.equal(videoBitrate(1080), 8_000_000);
  assert.equal(videoBitrate(2160), 35_000_000);
  assert.equal(videoBitrate(3000), 45_000_000);
});

test("suggestSegments fits the master", () => {
  assert.equal(suggestSegments(30, 5.5), null);
  const tight = suggestSegments(38.5, 5.5);
  assert.ok(tight);
  assert.equal(setupIssues({ setCount: 2, clipDuration: 5.5, ...tight!, duration: 38.5 }).length, 0);
  const wide = suggestSegments(180, 5.5);
  assert.ok(wide);
  assert.equal(setupIssues({ setCount: 14, clipDuration: 5.5, ...wide!, duration: 180 }).length, 0);
});

test("setup rejects overlap and short ranges", () => {
  const issues = setupIssues({
    setCount: 14,
    clipDuration: 5.5,
    seg1: { start: 0, end: 5 },
    seg2: { start: 4, end: 20 },
    duration: 40,
  });
  assert.ok(issues.some((issue) => issue.code === "SEG1_SHORT"));
  assert.ok(issues.some((issue) => issue.code === "SEG2_SHORT"));
  assert.ok(issues.some((issue) => issue.code === "OVERLAP"));
});

test("stratified sample stays inside each window and uses each stratum once", () => {
  const seg1 = { start: 10, end: 40 };
  const seg2 = { start: 50, end: 110 };
  const clips = sampleCandidates({ setCount: 4, clipDuration: 5.5, seg1, seg2, duration: 120, seed: 7 });
  assert.equal(clips.length, 28);
  assert.deepEqual(
    clips.slice(0, 3).map((item) => item.letter + item.slot),
    ["A1", "A2", "A3"],
  );
  for (let slot = 1; slot <= 7; slot += 1) {
    const group = clips.filter((item) => item.slot === slot);
    const windowStart = slot === 1 ? seg1.start : seg2.start + ((slot - 2) * (seg2.end - seg2.start)) / 6;
    const windowEnd =
      slot === 1 ? seg1.end : seg2.start + ((slot - 1) * (seg2.end - seg2.start)) / 6;
    const usable = windowEnd - windowStart - 5.5;
    const stratum = usable / 4;
    const seen = new Set<number>();
    for (const item of group) {
      assert.ok(item.start >= windowStart - 1e-6, clipID(item.letter, item.slot));
      assert.ok(item.start + item.duration <= windowEnd + 1e-6, `${clipID(item.letter, item.slot)} escapes`);
      const bucket = Math.min(3, Math.floor((item.start - windowStart) / stratum + 1e-9));
      seen.add(bucket);
    }
    assert.equal(seen.size, 4, `slot ${slot}`);
  }
});

test("exact-fit windows do not consume a crash", () => {
  const clips = sampleCandidates({
    setCount: 3,
    clipDuration: 5.5,
    seg1: { start: 0, end: 5.5 },
    seg2: { start: 5.5, end: 38.5 },
    seed: 1,
  });
  assert.equal(clips.length, 21);
  assert.ok(clips.filter((item) => item.slot === 1).every((item) => item.start === 0));
});

test("full set keeps 7 clips and opens on 03 then 01", () => {
  const result = assembleTrailers(grid(["A", "B"]), 1);
  const trailer = result.trailers[0];
  assert.ok(trailer);
  assert.deepEqual(
    trailer.clips.map((item) => item.slot),
    [3, 1, 2, 4, 5, 6, 7],
  );
  assert.ok(trailer.clips.every((item) => item.role === "PROPIO"));
  assert.equal(result.uses["A-03"], 1);
  assert.equal(result.uses["B-01"], undefined);
});

test("borrows the least-used 01 and keeps own clips above the floor of 6", () => {
  const clips = grid(["A", "B", "C", "D"], (letter, slot) => !((letter === "A" || letter === "B") && slot === 1));
  const result = assembleTrailers(clips, 2);
  const first = result.trailers[0];
  assert.ok(first);
  assert.equal(first.baseLetter, "A");
  assert.equal(first.clips.length, 7);
  assert.equal(first.clips[0]?.id, "A-03");
  assert.equal(first.clips[1]?.id, "C-01");
  assert.equal(first.clips[1]?.role, "PRESTADO");
  assert.equal(result.trailers[1]?.clips[1]?.id, "D-01");
  assert.equal(result.uses["C-01"], 1);
  assert.equal(result.uses["D-01"], 1);
});

test("opener prefers an own 04 over a borrowed 03", () => {
  const clips = grid(["A", "B"], (letter, slot) => {
    if (letter === "A") return slot === 1 || slot === 4 || slot === 5;
    return true;
  });
  const result = assembleTrailers(clips, 1);
  const trailer = result.trailers[0];
  assert.ok(trailer);
  assert.equal(trailer.clips[0]?.id, "A-04");
  assert.equal(trailer.clips[0]?.role, "PROPIO");
  assert.ok(trailer.clips.some((item) => item.id === "B-03" && item.role === "PRESTADO"));
  assert.deepEqual(
    trailer.clips.map((item) => item.slot),
    [4, 1, 2, 3, 5, 6],
  );
});

test("a fully rejected base letter is rebuilt from the surplus pool", () => {
  const clips = grid(["A", "B"], (letter) => letter === "B");
  const result = assembleTrailers(clips, 1);
  const trailer = result.trailers[0];
  assert.ok(trailer);
  assert.equal(trailer.baseLetter, "A");
  assert.equal(trailer.clips.length, 6);
  assert.ok(trailer.clips.every((item) => item.role === "PRESTADO" && item.letter === "B"));
  assert.deepEqual(
    trailer.clips.map((item) => item.slot),
    [3, 1, 2, 4, 5, 6],
  );
});

test("missing hook or 01 fails before render", () => {
  assert.throws(() => assembleTrailers(grid(["A"], (_letter, slot) => slot !== 1), 1), AssembleError);
  assert.throws(
    () => assembleTrailers(grid(["A"], (_letter, slot) => slot !== 3 && slot !== 4), 1),
    (error: unknown) => error instanceof AssembleError && error.code === "NO_HOOK",
  );
});

test("composition report marks propio and prestado", () => {
  const clips = grid(["A", "B"], (letter, slot) => !(letter === "A" && slot === 1));
  const result = assembleTrailers(clips, 1);
  const text = renderComposition(result, {
    videoName: "maestro.mp4",
    setCount: 2,
    clipDuration: 5.5,
    seg1: { start: 1, end: 20 },
    seg2: { start: 30, end: 90 },
  });
  assert.match(text, /TRAILER 1 base A/);
  assert.match(text, /B-01/);
  assert.match(text, /PRESTADO/);
  assert.match(text, /PROPIO/);
  assert.match(text, /USOS/);
  const counts = inventory(clips);
  assert.equal(counts.approved, 13);
  assert.equal(counts.bySlot[1], 1);
});
