/** Dominio puro del banco de corte. Misma lógica que `ios/TrailerCorte/TrailerCorte/Domain`. */

export const MIN_SETS = 1;
export const MAX_SETS = 26;
export const DEFAULT_SETS = 14;
export const DEFAULT_CLIP_DURATION = 5.5;
export const SLOT_COUNT = 7;

export const WATERMARK = {
  widthFraction: 0.5,
  opacity: 0.55,
  marginLeft: 0.05,
  marginBottom: 0.05,
} as const;

export const SLOT_NAME: Record<number, string> = {
  1: "Previa",
  2: "Sexto 1",
  3: "Sexto 2",
  4: "Sexto 3",
  5: "Sexto 4",
  6: "Sexto 5",
  7: "Sexto 6",
};

export type TimeRange = { start: number; end: number };

export type ClipCandidate = {
  letter: string;
  slot: number;
  start: number;
  duration: number;
  keep: boolean | null;
};

export type SetupIssue = { code: string; message: string };

export type SetupInput = {
  setCount: number;
  clipDuration: number;
  seg1: TimeRange;
  seg2: TimeRange;
  duration?: number;
};

export type ClipRole = "PROPIO" | "PRESTADO";

export type PlacedClip = {
  id: string;
  letter: string;
  slot: number;
  start: number;
  duration: number;
  role: ClipRole;
};

export type TrailerPlan = {
  index: number;
  baseLetter: string;
  clips: PlacedClip[];
};

export type AssemblyResult = {
  trailers: TrailerPlan[];
  uses: Record<string, number>;
  notes: string[];
};

export type ReportMeta = {
  videoName: string;
  setCount: number;
  clipDuration: number;
  seg1: TimeRange;
  seg2: TimeRange;
};

export function clipID(letter: string, slot: number): string {
  return `${letter}-${String(slot).padStart(2, "0")}`;
}

export function letterForIndex(index: number): string {
  if (index < 0 || index > 25) throw new Error("LETTER");
  return String.fromCharCode(65 + index);
}

export function letterIndex(letter: string): number {
  return letter.charCodeAt(0) - 65;
}

/** mulberry32. Misma secuencia que `Mulberry32.swift`. */
export function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function formatTimecode(seconds: number): string {
  const sign = seconds < 0 ? "-" : "";
  const s = Math.abs(Number.isFinite(seconds) ? seconds : 0);
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = s % 60;
  const whole = Math.floor(sec);
  const cs = Math.min(99, Math.floor((sec - whole) * 100 + 1e-6));
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${sign}${pad(h)}:${pad(m)}:${pad(whole)}.${pad(cs)}`;
}

export function parseTimecode(input: string): number | null {
  const raw = input.trim().replace(",", ".");
  if (!raw) return null;
  const parts = raw.split(":");
  if (parts.some((part) => part === "" || Number.isNaN(Number(part)))) return null;
  if (parts.length === 1) return Number(parts[0]);
  if (parts.length === 2) return Number(parts[0]) * 60 + Number(parts[1]);
  if (parts.length === 3) return Number(parts[0]) * 3600 + Number(parts[1]) * 60 + Number(parts[2]);
  return null;
}

export function videoBitrate(height: number): number {
  if (height <= 720) return 4_000_000;
  if (height <= 1080) return 8_000_000;
  if (height <= 1440) return 16_000_000;
  if (height <= 2160) return 35_000_000;
  return 45_000_000;
}

export function suggestedFinalCount(setCount: number): number {
  if (setCount >= 12) return 8;
  return Math.max(1, setCount);
}

export function suggestSegments(
  duration: number,
  clipDuration: number,
): { seg1: TimeRange; seg2: TimeRange } | null {
  if (!(duration > 0) || !(clipDuration > 0)) return null;
  const minTotal = 7 * clipDuration;
  if (duration + 1e-6 < minTotal) return null;

  const seg1Len = Math.min(Math.max(clipDuration * 3, duration * 0.14), duration * 0.3);
  const seg2Len = Math.max(6 * clipDuration, duration * 0.5);
  const head = duration * 0.06;
  const gap = duration * 0.06;
  const tail = duration - head - seg1Len - gap - seg2Len;
  if (tail >= -1e-6) {
    const seg1 = { start: head, end: head + seg1Len };
    const seg2Start = seg1.end + gap;
    return { seg1, seg2: { start: seg2Start, end: seg2Start + seg2Len } };
  }
  if (duration + 1e-6 >= seg1Len + seg2Len) {
    return { seg1: { start: 0, end: seg1Len }, seg2: { start: seg1Len, end: seg1Len + seg2Len } };
  }
  return {
    seg1: { start: 0, end: clipDuration },
    seg2: { start: clipDuration, end: clipDuration + 6 * clipDuration },
  };
}

export function setupIssues(input: SetupInput): SetupIssue[] {
  const issues: SetupIssue[] = [];
  const { setCount, clipDuration, seg1, seg2 } = input;
  if (!Number.isInteger(setCount) || setCount < MIN_SETS || setCount > MAX_SETS) {
    issues.push({ code: "SETS", message: `Los sets van de ${MIN_SETS} a ${MAX_SETS}.` });
  }
  if (!(clipDuration >= 1 && clipDuration <= 15)) {
    issues.push({ code: "CLIP", message: "La duración de cada fragmento tiene que estar entre 1 y 15 segundos." });
  }
  const ranges = [
    ["Segmento 1", seg1],
    ["Segmento 2", seg2],
  ] as const;
  for (const [label, range] of ranges) {
    if (![range.start, range.end].every((value) => Number.isFinite(value))) {
      issues.push({ code: "NAN", message: `${label} tiene un tiempo inválido.` });
    }
  }
  if (seg1.start < -1e-6 || seg2.start < -1e-6) {
    issues.push({ code: "NEG", message: "Los tiempos no pueden ser negativos." });
  }
  if (input.duration != null && input.duration > 0) {
    if (seg1.end > input.duration + 0.05 || seg2.end > input.duration + 0.05) {
      issues.push({ code: "PAST_END", message: "Un marcador queda después del final del video." });
    }
  }
  if (seg1.end - seg1.start + 1e-6 < clipDuration) {
    issues.push({
      code: "SEG1_SHORT",
      message: `La previa necesita al menos ${clipDuration.toFixed(1)} s para el slot 01.`,
    });
  }
  if (seg2.end - seg2.start + 1e-6 < 6 * clipDuration) {
    issues.push({
      code: "SEG2_SHORT",
      message: `La acción necesita al menos ${(6 * clipDuration).toFixed(1)} s (6 fragmentos).`,
    });
  }
  if (seg1.end > seg2.start + 1e-6) {
    issues.push({
      code: "OVERLAP",
      message: "La previa y la acción no pueden superponerse. Dejá la transición afuera.",
    });
  }
  return issues;
}

type SlotWindow = { start: number; length: number };

function slotWindow(slot: number, seg1: TimeRange, seg2: TimeRange, clipDuration: number): SlotWindow {
  if (slot === 1) {
    return { start: seg1.start, length: Math.max(0, seg1.end - seg1.start - clipDuration) };
  }
  const zoneLen = (seg2.end - seg2.start) / 6;
  const zoneStart = seg2.start + (slot - 2) * zoneLen;
  return { start: zoneStart, length: Math.max(0, zoneLen - clipDuration) };
}

function sampleStarts(window: SlotWindow, setCount: number, next: () => number): number[] {
  if (window.length <= 1e-9) return Array.from({ length: setCount }, () => window.start);
  const stratum = window.length / setCount;
  const order = Array.from({ length: setCount }, (_, index) => index);
  for (let i = order.length - 1; i > 0; i -= 1) {
    const j = Math.floor(next() * (i + 1));
    const swap = order[i];
    order[i] = order[j] ?? i;
    order[j] = swap ?? j;
  }
  return order.map((stratumIndex) => {
    const stratumStart = window.start + stratumIndex * stratum;
    const start = stratumStart + next() * stratum * 0.98;
    return Math.min(window.start + window.length, Math.max(window.start, start));
  });
}

export function sampleCandidates(input: SetupInput & { seed: number }): ClipCandidate[] {
  const issues = setupIssues(input);
  if (issues.length) throw new Error(issues.map((issue) => issue.message).join(" "));
  const next = mulberry32(input.seed >>> 0);
  const bySlot: number[][] = [];
  for (let slot = 1; slot <= SLOT_COUNT; slot += 1) {
    bySlot[slot] = sampleStarts(slotWindow(slot, input.seg1, input.seg2, input.clipDuration), input.setCount, next);
  }
  const clips: ClipCandidate[] = [];
  for (let setIndex = 0; setIndex < input.setCount; setIndex += 1) {
    const letter = letterForIndex(setIndex);
    for (let slot = 1; slot <= SLOT_COUNT; slot += 1) {
      clips.push({
        letter,
        slot,
        start: bySlot[slot]?.[setIndex] ?? input.seg1.start,
        duration: input.clipDuration,
        keep: null,
      });
    }
  }
  return clips;
}

export class AssembleError extends Error {
  code: "NO_TYPE_01" | "NO_HOOK" | "BAD_COUNT";
  constructor(code: "NO_TYPE_01" | "NO_HOOK" | "BAD_COUNT", message: string) {
    super(message);
    this.code = code;
    this.name = "AssembleError";
  }
}

type Approved = ClipCandidate & { keep: true };

function approvedClips(candidates: ClipCandidate[]): Approved[] {
  return candidates.filter((clip): clip is Approved => clip.keep === true);
}

function pickLeastUsed(pool: Approved[], uses: Map<string, number>, blocked: Set<string>): Approved | null {
  let best: Approved | null = null;
  let bestUses = Infinity;
  let bestID = "";
  for (const clip of pool) {
    const id = clipID(clip.letter, clip.slot);
    if (blocked.has(id)) continue;
    const count = uses.get(id) ?? 0;
    if (count < bestUses || (count === bestUses && id < bestID)) {
      best = clip;
      bestUses = count;
      bestID = id;
    }
  }
  return best;
}

function place(clip: Approved, role: ClipRole): PlacedClip {
  return {
    id: clipID(clip.letter, clip.slot),
    letter: clip.letter,
    slot: clip.slot,
    start: clip.start,
    duration: clip.duration,
    role,
  };
}

/**
 * 6 es el piso, no el techo: nunca se tira un clip propio para bajar a 6.
 * Si garantizar 01 u hook empuja el total por encima de 6, se conservan.
 */
export function assembleTrailers(candidates: ClipCandidate[], finalCount: number): AssemblyResult {
  const letters = [...new Set(candidates.map((clip) => clip.letter))].sort(
    (a, b) => letterIndex(a) - letterIndex(b),
  );
  if (!Number.isInteger(finalCount) || finalCount < 1 || finalCount > letters.length) {
    throw new AssembleError("BAD_COUNT", "La cantidad de trailers tiene que estar entre 1 y la cantidad de sets.");
  }
  const approved = approvedClips(candidates);
  if (!approved.some((clip) => clip.slot === 1)) {
    throw new AssembleError("NO_TYPE_01", "Hace falta al menos un fragmento 01 aprobado.");
  }
  if (!approved.some((clip) => clip.slot === 3 || clip.slot === 4)) {
    throw new AssembleError("NO_HOOK", "Hace falta al menos un fragmento 03 o 04 aprobado para la apertura.");
  }

  const uses = new Map<string, number>();
  for (const clip of approved) uses.set(clipID(clip.letter, clip.slot), 0);
  const notes: string[] = [];
  const trailers: TrailerPlan[] = [];

  for (let index = 0; index < finalCount; index += 1) {
    const baseLetter = letters[index] ?? letterForIndex(index);
    const selected = new Map<number, PlacedClip>();
    const blocked = new Set<string>();

    const take = (clip: Approved, role: ClipRole) => {
      const placed = place(clip, role);
      selected.set(clip.slot, placed);
      blocked.add(placed.id);
      uses.set(placed.id, (uses.get(placed.id) ?? 0) + 1);
    };

    for (const clip of approved) {
      if (clip.letter === baseLetter) take(clip, "PROPIO");
    }

    if (!selected.has(1)) {
      const borrowed = pickLeastUsed(
        approved.filter((clip) => clip.slot === 1),
        uses,
        blocked,
      );
      if (!borrowed) throw new AssembleError("NO_TYPE_01", "No quedó un 01 para prestar.");
      take(borrowed, "PRESTADO");
    }

    if (!selected.has(3) && !selected.has(4)) {
      const borrowed = pickLeastUsed(
        approved.filter((clip) => clip.slot === 3 || clip.slot === 4),
        uses,
        blocked,
      );
      if (!borrowed) throw new AssembleError("NO_HOOK", "No quedó un 03 o 04 para prestar.");
      take(borrowed, "PRESTADO");
    }

    const ownCount = approved.filter((clip) => clip.letter === baseLetter).length;
    const target = ownCount === SLOT_COUNT ? SLOT_COUNT : 6;
    while (selected.size < target) {
      const missing = [2, 3, 4, 5, 6, 7].filter((slot) => !selected.has(slot));
      if (!missing.length) break;
      let best: Approved | null = null;
      for (const slot of missing) {
        const pick = pickLeastUsed(
          approved.filter((clip) => clip.slot === slot),
          uses,
          blocked,
        );
        if (!pick) continue;
        if (!best) {
          best = pick;
          continue;
        }
        const bestUses = uses.get(clipID(best.letter, best.slot)) ?? 0;
        const pickUses = uses.get(clipID(pick.letter, pick.slot)) ?? 0;
        const pickID = clipID(pick.letter, pick.slot);
        const bestID = clipID(best.letter, best.slot);
        if (pickUses < bestUses || (pickUses === bestUses && pickID < bestID)) best = pick;
      }
      if (!best) {
        notes.push(`Trailer ${index + 1} (${baseLetter}) quedó en ${selected.size} clips: no había más tipos libres.`);
        break;
      }
      take(best, "PRESTADO");
    }

    const ownHooks = [3, 4].filter((slot) => selected.get(slot)?.role === "PROPIO");
    const opener = ownHooks[0] ?? [3, 4].find((slot) => selected.has(slot));
    if (opener == null || !selected.has(1)) {
      throw new Error("INVARIANT");
    }
    const rest = [2, 3, 4, 5, 6, 7].filter((slot) => slot !== opener && selected.has(slot));
    const order = [opener, 1, ...rest];
    trailers.push({
      index: index + 1,
      baseLetter,
      clips: order.map((slot) => selected.get(slot)!),
    });
  }

  const usesRecord: Record<string, number> = {};
  for (const [id, count] of [...uses.entries()].sort((a, b) => (a[0] < b[0] ? -1 : 1))) {
    if (count > 0) usesRecord[id] = count;
  }
  return { trailers, uses: usesRecord, notes };
}

export function renderComposition(result: AssemblyResult, meta: ReportMeta): string {
  const lines: string[] = [
    "CORTE composicion.txt",
    `video: ${meta.videoName}`,
    `sets: ${meta.setCount}`,
    `clip_s: ${meta.clipDuration.toFixed(3)}`,
    `seg1: ${meta.seg1.start.toFixed(4)} ${meta.seg1.end.toFixed(4)}`,
    `seg2: ${meta.seg2.start.toFixed(4)} ${meta.seg2.end.toFixed(4)}`,
    `finales: ${result.trailers.length}`,
    "",
  ];
  for (const trailer of result.trailers) {
    const sequence = trailer.clips.map((clip) => String(clip.slot).padStart(2, "0")).join(" > ");
    lines.push(`TRAILER ${trailer.index} base ${trailer.baseLetter}`);
    lines.push(`clips: ${trailer.clips.length}`);
    lines.push(`orden: ${sequence}`);
    trailer.clips.forEach((clip, position) => {
      lines.push(
        `${position + 1} ${String(clip.slot).padStart(2, "0")} ${clip.id} ${clip.start.toFixed(4)} ${formatTimecode(clip.start)} ${clip.role}`,
      );
    });
    lines.push("");
  }
  lines.push("USOS");
  const used = Object.entries(result.uses);
  if (!used.length) lines.push("ninguno");
  for (const [id, count] of used) lines.push(`${id} ${count}`);
  lines.push("");
  lines.push("NOTAS");
  lines.push(result.notes.length ? result.notes.join("\n") : "ninguna");
  lines.push("");
  return lines.join("\n");
}

export function inventory(candidates: ClipCandidate[]) {
  const bySlot: Record<number, number> = {};
  for (let slot = 1; slot <= SLOT_COUNT; slot += 1) bySlot[slot] = 0;
  let approved = 0;
  let discarded = 0;
  let pending = 0;
  for (const clip of candidates) {
    if (clip.keep === true) {
      approved += 1;
      bySlot[clip.slot] = (bySlot[clip.slot] ?? 0) + 1;
    } else if (clip.keep === false) discarded += 1;
    else pending += 1;
  }
  return { approved, discarded, pending, bySlot };
}
