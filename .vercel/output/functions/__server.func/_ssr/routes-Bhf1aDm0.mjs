import { i as __toESM } from "../_runtime.mjs";
import { K as require_react, b as require_jsx_runtime } from "../_libs/@tanstack/react-router+[...].mjs";
//#region node_modules/.nitro/vite/services/ssr/assets/routes-Bhf1aDm0.js
var import_react = /* @__PURE__ */ __toESM(require_react());
var import_jsx_runtime = require_jsx_runtime();
var DEFAULT_CLIP_DURATION = 5.5;
var WATERMARK = {
	widthFraction: .5,
	opacity: .55,
	marginLeft: .05,
	marginBottom: .05
};
var SLOT_NAME = {
	1: "Previa",
	2: "Sexto 1",
	3: "Sexto 2",
	4: "Sexto 3",
	5: "Sexto 4",
	6: "Sexto 5",
	7: "Sexto 6"
};
function clipID(letter, slot) {
	return `${letter}-${String(slot).padStart(2, "0")}`;
}
function letterForIndex(index) {
	if (index < 0 || index > 25) throw new Error("LETTER");
	return String.fromCharCode(65 + index);
}
function letterIndex(letter) {
	return letter.charCodeAt(0) - 65;
}
/** mulberry32. Misma secuencia que `Mulberry32.swift`. */
function mulberry32(seed) {
	let a = seed >>> 0;
	return () => {
		a |= 0;
		a = a + 1831565813 | 0;
		let t = Math.imul(a ^ a >>> 15, 1 | a);
		t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t;
		return ((t ^ t >>> 14) >>> 0) / 4294967296;
	};
}
function formatTimecode(seconds) {
	const sign = seconds < 0 ? "-" : "";
	const s = Math.abs(Number.isFinite(seconds) ? seconds : 0);
	const h = Math.floor(s / 3600);
	const m = Math.floor(s % 3600 / 60);
	const sec = s % 60;
	const whole = Math.floor(sec);
	const cs = Math.min(99, Math.floor((sec - whole) * 100 + 1e-6));
	const pad = (n) => String(n).padStart(2, "0");
	return `${sign}${pad(h)}:${pad(m)}:${pad(whole)}.${pad(cs)}`;
}
function parseTimecode(input) {
	const raw = input.trim().replace(",", ".");
	if (!raw) return null;
	const parts = raw.split(":");
	if (parts.some((part) => part === "" || Number.isNaN(Number(part)))) return null;
	if (parts.length === 1) return Number(parts[0]);
	if (parts.length === 2) return Number(parts[0]) * 60 + Number(parts[1]);
	if (parts.length === 3) return Number(parts[0]) * 3600 + Number(parts[1]) * 60 + Number(parts[2]);
	return null;
}
function videoBitrate(height) {
	if (height <= 720) return 4e6;
	if (height <= 1080) return 8e6;
	if (height <= 1440) return 16e6;
	if (height <= 2160) return 35e6;
	return 45e6;
}
function suggestedFinalCount(setCount) {
	if (setCount >= 12) return 8;
	return Math.max(1, setCount);
}
function suggestSegments(duration, clipDuration) {
	if (!(duration > 0) || !(clipDuration > 0)) return null;
	const minTotal = 7 * clipDuration;
	if (duration + 1e-6 < minTotal) return null;
	const seg1Len = Math.min(Math.max(clipDuration * 3, duration * .14), duration * .3);
	const seg2Len = Math.max(6 * clipDuration, duration * .5);
	const head = duration * .06;
	const gap = duration * .06;
	if (duration - head - seg1Len - gap - seg2Len >= -1e-6) {
		const seg1 = {
			start: head,
			end: head + seg1Len
		};
		const seg2Start = seg1.end + gap;
		return {
			seg1,
			seg2: {
				start: seg2Start,
				end: seg2Start + seg2Len
			}
		};
	}
	if (duration + 1e-6 >= seg1Len + seg2Len) return {
		seg1: {
			start: 0,
			end: seg1Len
		},
		seg2: {
			start: seg1Len,
			end: seg1Len + seg2Len
		}
	};
	return {
		seg1: {
			start: 0,
			end: clipDuration
		},
		seg2: {
			start: clipDuration,
			end: clipDuration + 6 * clipDuration
		}
	};
}
function setupIssues(input) {
	const issues = [];
	const { setCount, clipDuration, seg1, seg2 } = input;
	if (!Number.isInteger(setCount) || setCount < 1 || setCount > 26) issues.push({
		code: "SETS",
		message: `Los sets van de 1 a 26.`
	});
	if (!(clipDuration >= 1 && clipDuration <= 15)) issues.push({
		code: "CLIP",
		message: "La duración de cada fragmento tiene que estar entre 1 y 15 segundos."
	});
	const ranges = [["Segmento 1", seg1], ["Segmento 2", seg2]];
	for (const [label, range] of ranges) if (![range.start, range.end].every((value) => Number.isFinite(value))) issues.push({
		code: "NAN",
		message: `${label} tiene un tiempo inválido.`
	});
	if (seg1.start < -1e-6 || seg2.start < -1e-6) issues.push({
		code: "NEG",
		message: "Los tiempos no pueden ser negativos."
	});
	if (input.duration != null && input.duration > 0) {
		if (seg1.end > input.duration + .05 || seg2.end > input.duration + .05) issues.push({
			code: "PAST_END",
			message: "Un marcador queda después del final del video."
		});
	}
	if (seg1.end - seg1.start + 1e-6 < clipDuration) issues.push({
		code: "SEG1_SHORT",
		message: `La previa necesita al menos ${clipDuration.toFixed(1)} s para el slot 01.`
	});
	if (seg2.end - seg2.start + 1e-6 < 6 * clipDuration) issues.push({
		code: "SEG2_SHORT",
		message: `La acción necesita al menos ${(6 * clipDuration).toFixed(1)} s (6 fragmentos).`
	});
	if (seg1.end > seg2.start + 1e-6) issues.push({
		code: "OVERLAP",
		message: "La previa y la acción no pueden superponerse. Dejá la transición afuera."
	});
	return issues;
}
function slotWindow(slot, seg1, seg2, clipDuration) {
	if (slot === 1) return {
		start: seg1.start,
		length: Math.max(0, seg1.end - seg1.start - clipDuration)
	};
	const zoneLen = (seg2.end - seg2.start) / 6;
	return {
		start: seg2.start + (slot - 2) * zoneLen,
		length: Math.max(0, zoneLen - clipDuration)
	};
}
function sampleStarts(window, setCount, next) {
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
		const start = window.start + stratumIndex * stratum + next() * stratum * .98;
		return Math.min(window.start + window.length, Math.max(window.start, start));
	});
}
function sampleCandidates(input) {
	const issues = setupIssues(input);
	if (issues.length) throw new Error(issues.map((issue) => issue.message).join(" "));
	const next = mulberry32(input.seed >>> 0);
	const bySlot = [];
	for (let slot = 1; slot <= 7; slot += 1) bySlot[slot] = sampleStarts(slotWindow(slot, input.seg1, input.seg2, input.clipDuration), input.setCount, next);
	const clips = [];
	for (let setIndex = 0; setIndex < input.setCount; setIndex += 1) {
		const letter = letterForIndex(setIndex);
		for (let slot = 1; slot <= 7; slot += 1) clips.push({
			letter,
			slot,
			start: bySlot[slot]?.[setIndex] ?? input.seg1.start,
			duration: input.clipDuration,
			keep: null
		});
	}
	return clips;
}
var AssembleError = class extends Error {
	code;
	constructor(code, message) {
		super(message);
		this.code = code;
		this.name = "AssembleError";
	}
};
function approvedClips(candidates) {
	return candidates.filter((clip) => clip.keep === true);
}
function pickLeastUsed(pool, uses, blocked) {
	let best = null;
	let bestUses = Infinity;
	let bestID = "";
	for (const clip of pool) {
		const id = clipID(clip.letter, clip.slot);
		if (blocked.has(id)) continue;
		const count = uses.get(id) ?? 0;
		if (count < bestUses || count === bestUses && id < bestID) {
			best = clip;
			bestUses = count;
			bestID = id;
		}
	}
	return best;
}
function place(clip, role) {
	return {
		id: clipID(clip.letter, clip.slot),
		letter: clip.letter,
		slot: clip.slot,
		start: clip.start,
		duration: clip.duration,
		role
	};
}
/**
* 6 es el piso, no el techo: nunca se tira un clip propio para bajar a 6.
* Si garantizar 01 u hook empuja el total por encima de 6, se conservan.
*/
function assembleTrailers(candidates, finalCount) {
	const letters = [...new Set(candidates.map((clip) => clip.letter))].sort((a, b) => letterIndex(a) - letterIndex(b));
	if (!Number.isInteger(finalCount) || finalCount < 1 || finalCount > letters.length) throw new AssembleError("BAD_COUNT", "La cantidad de trailers tiene que estar entre 1 y la cantidad de sets.");
	const approved = approvedClips(candidates);
	if (!approved.some((clip) => clip.slot === 1)) throw new AssembleError("NO_TYPE_01", "Hace falta al menos un fragmento 01 aprobado.");
	if (!approved.some((clip) => clip.slot === 3 || clip.slot === 4)) throw new AssembleError("NO_HOOK", "Hace falta al menos un fragmento 03 o 04 aprobado para la apertura.");
	const uses = /* @__PURE__ */ new Map();
	for (const clip of approved) uses.set(clipID(clip.letter, clip.slot), 0);
	const notes = [];
	const trailers = [];
	for (let index = 0; index < finalCount; index += 1) {
		const baseLetter = letters[index] ?? letterForIndex(index);
		const selected = /* @__PURE__ */ new Map();
		const blocked = /* @__PURE__ */ new Set();
		const take = (clip, role) => {
			const placed = place(clip, role);
			selected.set(clip.slot, placed);
			blocked.add(placed.id);
			uses.set(placed.id, (uses.get(placed.id) ?? 0) + 1);
		};
		for (const clip of approved) if (clip.letter === baseLetter) take(clip, "PROPIO");
		if (!selected.has(1)) {
			const borrowed = pickLeastUsed(approved.filter((clip) => clip.slot === 1), uses, blocked);
			if (!borrowed) throw new AssembleError("NO_TYPE_01", "No quedó un 01 para prestar.");
			take(borrowed, "PRESTADO");
		}
		if (!selected.has(3) && !selected.has(4)) {
			const borrowed = pickLeastUsed(approved.filter((clip) => clip.slot === 3 || clip.slot === 4), uses, blocked);
			if (!borrowed) throw new AssembleError("NO_HOOK", "No quedó un 03 o 04 para prestar.");
			take(borrowed, "PRESTADO");
		}
		const target = approved.filter((clip) => clip.letter === baseLetter).length === 7 ? 7 : 6;
		while (selected.size < target) {
			const missing = [
				2,
				3,
				4,
				5,
				6,
				7
			].filter((slot) => !selected.has(slot));
			if (!missing.length) break;
			let best = null;
			for (const slot of missing) {
				const pick = pickLeastUsed(approved.filter((clip) => clip.slot === slot), uses, blocked);
				if (!pick) continue;
				if (!best) {
					best = pick;
					continue;
				}
				const bestUses = uses.get(clipID(best.letter, best.slot)) ?? 0;
				const pickUses = uses.get(clipID(pick.letter, pick.slot)) ?? 0;
				const pickID = clipID(pick.letter, pick.slot);
				const bestID = clipID(best.letter, best.slot);
				if (pickUses < bestUses || pickUses === bestUses && pickID < bestID) best = pick;
			}
			if (!best) {
				notes.push(`Trailer ${index + 1} (${baseLetter}) quedó en ${selected.size} clips: no había más tipos libres.`);
				break;
			}
			take(best, "PRESTADO");
		}
		const opener = [3, 4].filter((slot) => selected.get(slot)?.role === "PROPIO")[0] ?? [3, 4].find((slot) => selected.has(slot));
		if (opener == null || !selected.has(1)) throw new Error("INVARIANT");
		const order = [
			opener,
			1,
			...[
				2,
				3,
				4,
				5,
				6,
				7
			].filter((slot) => slot !== opener && selected.has(slot))
		];
		trailers.push({
			index: index + 1,
			baseLetter,
			clips: order.map((slot) => selected.get(slot))
		});
	}
	const usesRecord = {};
	for (const [id, count] of [...uses.entries()].sort((a, b) => a[0] < b[0] ? -1 : 1)) if (count > 0) usesRecord[id] = count;
	return {
		trailers,
		uses: usesRecord,
		notes
	};
}
function renderComposition(result, meta) {
	const lines = [
		"CORTE composicion.txt",
		`video: ${meta.videoName}`,
		`sets: ${meta.setCount}`,
		`clip_s: ${meta.clipDuration.toFixed(3)}`,
		`seg1: ${meta.seg1.start.toFixed(4)} ${meta.seg1.end.toFixed(4)}`,
		`seg2: ${meta.seg2.start.toFixed(4)} ${meta.seg2.end.toFixed(4)}`,
		`finales: ${result.trailers.length}`,
		""
	];
	for (const trailer of result.trailers) {
		const sequence = trailer.clips.map((clip) => String(clip.slot).padStart(2, "0")).join(" > ");
		lines.push(`TRAILER ${trailer.index} base ${trailer.baseLetter}`);
		lines.push(`clips: ${trailer.clips.length}`);
		lines.push(`orden: ${sequence}`);
		trailer.clips.forEach((clip, position) => {
			lines.push(`${position + 1} ${String(clip.slot).padStart(2, "0")} ${clip.id} ${clip.start.toFixed(4)} ${formatTimecode(clip.start)} ${clip.role}`);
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
function inventory(candidates) {
	const bySlot = {};
	for (let slot = 1; slot <= 7; slot += 1) bySlot[slot] = 0;
	let approved = 0;
	let discarded = 0;
	let pending = 0;
	for (const clip of candidates) if (clip.keep === true) {
		approved += 1;
		bySlot[clip.slot] = (bySlot[clip.slot] ?? 0) + 1;
	} else if (clip.keep === false) discarded += 1;
	else pending += 1;
	return {
		approved,
		discarded,
		pending,
		bySlot
	};
}
var STORAGE_KEY = "corte.session.v1";
var DEMO_DURATION = 180;
var emptyRange = {
	start: 0,
	end: 0
};
function Studio() {
	const [step, setStep] = (0, import_react.useState)("source");
	const [sourceKind, setSourceKind] = (0, import_react.useState)("none");
	const [sourceName, setSourceName] = (0, import_react.useState)("");
	const [duration, setDuration] = (0, import_react.useState)(0);
	const [setCount, setSetCount] = (0, import_react.useState)(14);
	const [clipDuration, setClipDuration] = (0, import_react.useState)(DEFAULT_CLIP_DURATION);
	const [seg1, setSeg1] = (0, import_react.useState)(emptyRange);
	const [seg2, setSeg2] = (0, import_react.useState)(emptyRange);
	const [seed, setSeed] = (0, import_react.useState)(1);
	const [candidates, setCandidates] = (0, import_react.useState)([]);
	const [cursor, setCursor] = (0, import_react.useState)(0);
	const [finalCount, setFinalCount] = (0, import_react.useState)(8);
	const [watermarkDataURL, setWatermarkDataURL] = (0, import_react.useState)(null);
	const [watermarkName, setWatermarkName] = (0, import_react.useState)(null);
	const [videoURL, setVideoURL] = (0, import_react.useState)(null);
	const [notice, setNotice] = (0, import_react.useState)(null);
	const [plans, setPlans] = (0, import_react.useState)(null);
	const [planError, setPlanError] = (0, import_react.useState)(null);
	const [time, setTime] = (0, import_react.useState)(0);
	const [playing, setPlaying] = (0, import_react.useState)(false);
	const [loop, setLoop] = (0, import_react.useState)(null);
	const [caption, setCaption] = (0, import_react.useState)("");
	const [ready, setReady] = (0, import_react.useState)(false);
	const videoRef = (0, import_react.useRef)(null);
	const fileRef = (0, import_react.useRef)(null);
	const markRef = (0, import_react.useRef)(null);
	const onEndedRef = (0, import_react.useRef)(null);
	const timeRef = (0, import_react.useRef)(0);
	timeRef.current = time;
	(0, import_react.useEffect)(() => {
		try {
			const raw = localStorage.getItem(STORAGE_KEY);
			if (!raw) return;
			const saved = JSON.parse(raw);
			if (!saved || saved.sourceKind === "file") {
				if (saved?.sourceKind === "file" && saved.candidates?.length) setNotice(`Había un swipe de ${saved.sourceName}. Volvé a abrir ese archivo para retomarlo.`);
				return;
			}
			setStep(saved.step === "package" ? "source" : saved.step);
			setSourceKind(saved.sourceKind);
			setSourceName(saved.sourceName);
			setDuration(saved.duration);
			setSetCount(saved.setCount);
			setClipDuration(saved.clipDuration);
			setSeg1(saved.seg1);
			setSeg2(saved.seg2);
			setSeed(saved.seed);
			setCandidates(saved.candidates ?? []);
			setCursor(saved.cursor ?? 0);
			setFinalCount(saved.finalCount ?? 8);
			setWatermarkDataURL(saved.watermarkDataURL);
			setWatermarkName(saved.watermarkName);
		} catch {} finally {
			setReady(true);
		}
	}, []);
	(0, import_react.useEffect)(() => {
		if (!ready || sourceKind === "file") return;
		const payload = {
			step,
			sourceKind,
			sourceName,
			duration,
			setCount,
			clipDuration,
			seg1,
			seg2,
			seed,
			candidates,
			cursor,
			finalCount,
			watermarkDataURL: watermarkDataURL && watermarkDataURL.length < 12e5 ? watermarkDataURL : null,
			watermarkName
		};
		localStorage.setItem(STORAGE_KEY, JSON.stringify(payload));
	}, [
		ready,
		step,
		sourceKind,
		sourceName,
		duration,
		setCount,
		clipDuration,
		seg1,
		seg2,
		seed,
		candidates,
		cursor,
		finalCount,
		watermarkDataURL,
		watermarkName
	]);
	(0, import_react.useEffect)(() => {
		if (!playing || !loop) return;
		if (sourceKind === "demo") {
			let raf = 0;
			let last = performance.now();
			let cursorTime = timeRef.current;
			const tick = (now) => {
				const dt = Math.min(.05, (now - last) / 1e3);
				last = now;
				cursorTime += dt;
				if (cursorTime >= loop.end) {
					if (loop.replay) cursorTime = loop.start;
					else {
						setTime(loop.end);
						setPlaying(false);
						onEndedRef.current?.();
						return;
					}
				}
				setTime(cursorTime);
				raf = requestAnimationFrame(tick);
			};
			raf = requestAnimationFrame(tick);
			return () => cancelAnimationFrame(raf);
		}
		const video = videoRef.current;
		if (!video) return;
		let raf = 0;
		const tick = () => {
			if (video.currentTime >= loop.end - .04) {
				if (loop.replay) video.currentTime = loop.start;
				else {
					video.pause();
					setTime(loop.end);
					setPlaying(false);
					onEndedRef.current?.();
					return;
				}
			}
			setTime(video.currentTime);
			raf = requestAnimationFrame(tick);
		};
		raf = requestAnimationFrame(tick);
		return () => cancelAnimationFrame(raf);
	}, [
		playing,
		loop,
		sourceKind
	]);
	function seek(seconds) {
		setPlaying(false);
		setTime(seconds);
		if (videoRef.current && sourceKind === "file") videoRef.current.currentTime = seconds;
	}
	function playRange(start, end, replay, onEnd) {
		onEndedRef.current = onEnd ?? null;
		setLoop({
			start,
			end,
			replay
		});
		setTime(start);
		setPlaying(true);
		const video = videoRef.current;
		if (video && sourceKind === "file") {
			video.currentTime = start;
			video.play().catch(() => setNotice("Tocá Reproducir si el navegador bloqueó el audio."));
		}
	}
	function armSource(nextDuration, kind, name) {
		const suggested = suggestSegments(nextDuration, clipDuration);
		setSourceKind(kind);
		setSourceName(name);
		setDuration(nextDuration);
		setCandidates([]);
		setCursor(0);
		setPlans(null);
		setPlanError(null);
		setCaption("");
		if (!suggested) {
			setSeg1({
				start: 0,
				end: Math.min(nextDuration, clipDuration)
			});
			setSeg2({
				start: 0,
				end: nextDuration
			});
			setNotice("El video no entra en 7 fragmentos. Probá una duración más corta.");
		} else {
			setSeg1(suggested.seg1);
			setSeg2(suggested.seg2);
			setNotice(null);
		}
		setStep("zones");
		setPlaying(false);
		setTime(suggested?.seg1.start ?? 0);
	}
	function openDemo() {
		setVideoURL(null);
		armSource(DEMO_DURATION, "demo", "Rollo demo");
	}
	function openFile(file) {
		const url = URL.createObjectURL(file);
		const probe = document.createElement("video");
		probe.preload = "metadata";
		probe.onloadedmetadata = () => {
			if (videoURL) URL.revokeObjectURL(videoURL);
			setVideoURL(url);
			armSource(probe.duration, "file", file.name);
		};
		probe.onerror = () => setNotice("No se pudo leer ese video.");
		probe.src = url;
	}
	function openMark(file) {
		if (file.size > 15e5) {
			setNotice("El PNG pesa más de 1,5 MB. Usá una marca más chica.");
			return;
		}
		const reader = new FileReader();
		reader.onload = () => {
			setWatermarkDataURL(String(reader.result));
			setWatermarkName(file.name);
			setNotice("Marca guardada. Entra sola en la pasada final.");
		};
		reader.readAsDataURL(file);
	}
	const issues = setupIssues({
		setCount,
		clipDuration,
		seg1,
		seg2,
		duration: duration || void 0
	});
	function generate() {
		if (issues.length) {
			setNotice(issues.map((issue) => issue.message).join(" "));
			return;
		}
		const nextSeed = Math.floor(Math.random() * 4294967295);
		try {
			const next = sampleCandidates({
				setCount,
				clipDuration,
				seg1,
				seg2,
				duration,
				seed: nextSeed
			});
			setSeed(nextSeed);
			setCandidates(next);
			setCursor(0);
			setPlans(null);
			setPlanError(null);
			setFinalCount(suggestedFinalCount(setCount));
			setStep("swipe");
			setNotice(`${next.length} fragmentos en memoria. Todavía no se cortó nada.`);
			const first = next[0];
			if (first) {
				setCaption(`${first.letter} · ${String(first.slot).padStart(2, "0")}`);
				playRange(first.start, first.start + first.duration, true);
			}
		} catch (error) {
			setNotice(error instanceof Error ? error.message : "No se pudo muestrear.");
		}
	}
	function decide(keep) {
		if (!candidates[cursor]) return;
		const next = candidates.map((clip, index) => index === cursor ? {
			...clip,
			keep
		} : clip);
		const nextCursor = cursor + 1;
		setCandidates(next);
		setCursor(nextCursor);
		if (nextCursor >= next.length) {
			setPlaying(false);
			setStep("build");
			setCaption("");
			return;
		}
		const clip = next[nextCursor];
		if (!clip) return;
		setCaption(`${clip.letter} · ${String(clip.slot).padStart(2, "0")}`);
		playRange(clip.start, clip.start + clip.duration, true);
	}
	function undo() {
		if (cursor <= 0) return;
		const nextCursor = cursor - 1;
		setCandidates(candidates.map((clip, index) => index === nextCursor ? {
			...clip,
			keep: null
		} : clip));
		setCursor(nextCursor);
		setStep("swipe");
		const clip = candidates[nextCursor];
		if (!clip) return;
		setCaption(`${clip.letter} · ${String(clip.slot).padStart(2, "0")}`);
		playRange(clip.start, clip.start + clip.duration, true);
	}
	function finish(approveRest) {
		if (!candidates.length) return;
		const next = candidates.map((clip, index) => index >= cursor && clip.keep == null ? {
			...clip,
			keep: approveRest
		} : clip);
		setCandidates(next);
		setCursor(next.length);
		setPlaying(false);
		setCaption("");
		setStep("build");
	}
	function buildPlans() {
		const count = Math.min(Math.max(1, finalCount), setCount);
		setFinalCount(count);
		try {
			setPlans(assembleTrailers(candidates, count));
			setPlanError(null);
		} catch (error) {
			setPlans(null);
			setPlanError(error instanceof AssembleError ? error.message : "No se pudo armar.");
		}
	}
	function playTrailer(plan) {
		let index = 0;
		const stepClip = () => {
			const clip = plan.clips[index];
			if (!clip) {
				setPlaying(false);
				setCaption(`Trailer ${plan.index} terminado`);
				return;
			}
			setCaption(`Trailer ${plan.index} · puesto ${index + 1} · ${clip.id} · ${clip.role === "PROPIO" ? "propio" : "prestado"}`);
			playRange(clip.start, clip.start + clip.duration, false, () => {
				index += 1;
				stepClip();
			});
		};
		stepClip();
	}
	function downloadReport() {
		if (!plans) return;
		const text = renderComposition(plans, {
			videoName: sourceName || "maestro",
			setCount,
			clipDuration,
			seg1,
			seg2
		});
		const blob = new Blob([text], { type: "text/plain;charset=utf-8" });
		const url = URL.createObjectURL(blob);
		const link = document.createElement("a");
		link.href = url;
		link.download = "composicion.txt";
		link.click();
		URL.revokeObjectURL(url);
	}
	const stock = inventory(candidates);
	const current = candidates[cursor];
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
		className: "min-h-screen bg-canvas text-ink",
		children: [
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("header", {
				className: "mx-auto flex w-full max-w-6xl items-end justify-between gap-3 px-4 py-4 lg:px-8",
				children: [/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", { children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
					className: "font-display text-4xl leading-none",
					children: "Corte"
				}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
					className: "mt-1 text-sm text-muted",
					children: "Trailers desde el maestro, sin pre-cortes"
				})] }), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
					type: "button",
					className: "min-h-11 rounded-full bg-accent px-4 text-sm font-semibold text-accent-ink",
					onClick: () => setStep("package"),
					children: "Paquete iOS"
				})]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("nav", {
				className: "mx-auto flex w-full max-w-6xl gap-2 overflow-x-auto px-4 pb-4 lg:px-8",
				children: [
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)(StepTab, {
						label: "Fuente",
						active: step === "source",
						onClick: () => setStep("source")
					}),
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)(StepTab, {
						label: "Zonas",
						active: step === "zones",
						disabled: !duration,
						onClick: () => setStep("zones")
					}),
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)(StepTab, {
						label: "Swipe",
						active: step === "swipe",
						disabled: !candidates.length,
						onClick: () => setStep("swipe")
					}),
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)(StepTab, {
						label: "Armar",
						active: step === "build",
						disabled: !candidates.length,
						onClick: () => setStep("build")
					})
				]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("main", {
				className: "mx-auto grid w-full max-w-6xl gap-6 px-4 pb-16 lg:grid-cols-[minmax(0,440px)_minmax(0,1fr)] lg:px-8",
				children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("div", {
					className: "lg:sticky lg:top-4 lg:self-start",
					children: /* @__PURE__ */ (0, import_jsx_runtime.jsx)(Stage, {
						sourceKind,
						sourceName,
						time,
						videoRef,
						videoURL,
						showVideo: sourceKind === "file",
						watermark: watermarkDataURL,
						caption
					})
				}), /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("section", {
					className: "min-w-0",
					children: [
						notice ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
							className: "mb-4 rounded-2xl bg-surface px-4 py-3 text-sm text-ink",
							children: notice
						}) : null,
						step === "source" ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)(SourceStep, {
							setCount,
							clipDuration,
							watermarkName,
							onSetCount: setSetCount,
							onClip: (value) => {
								setClipDuration(value);
								if (duration) {
									const suggested = suggestSegments(duration, value);
									if (suggested) {
										setSeg1(suggested.seg1);
										setSeg2(suggested.seg2);
									}
								}
							},
							onDemo: openDemo,
							onPickVideo: () => fileRef.current?.click(),
							onPickMark: () => markRef.current?.click()
						}) : null,
						step === "zones" ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)(ZonesStep, {
							duration,
							clipDuration,
							seg1,
							seg2,
							setCount,
							issues: issues.map((issue) => issue.message),
							onSeg1: setSeg1,
							onSeg2: setSeg2,
							onSeek: seek,
							onPreview1: () => playRange(seg1.start, seg1.end, false),
							onPreview2: () => playRange(seg2.start, seg2.end, false),
							onReflow: () => {
								const suggested = suggestSegments(duration, clipDuration);
								if (!suggested) return;
								setSeg1(suggested.seg1);
								setSeg2(suggested.seg2);
								seek(suggested.seg1.start);
							},
							onGenerate: generate
						}) : null,
						step === "swipe" && current ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)(SwipeStep, {
							clip: current,
							index: cursor,
							total: candidates.length,
							sirve: stock.approved,
							no: stock.discarded,
							onDecide: decide,
							onUndo: undo,
							onApproveRest: () => finish(true),
							onFinish: () => finish(false)
						}) : null,
						step === "swipe" && !current ? /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
							className: "space-y-4",
							children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("h1", {
								className: "font-display text-3xl",
								children: "Curaduría cerrada"
							}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
								type: "button",
								className: "min-h-11 w-full rounded-2xl bg-accent font-semibold text-accent-ink",
								onClick: () => setStep("build"),
								children: "Ir a armar"
							})]
						}) : null,
						step === "build" ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)(BuildStep, {
							stock,
							finalCount,
							maxCount: Math.max(1, setCount),
							plans,
							error: planError,
							onCount: setFinalCount,
							onBuild: buildPlans,
							onPlay: playTrailer,
							onReport: downloadReport
						}) : null,
						step === "package" ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)(PackageStep, {}) : null
					]
				})]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("input", {
				ref: fileRef,
				className: "sr-only",
				type: "file",
				accept: "video/mp4,video/quicktime,video/*",
				onChange: (event) => {
					const file = event.target.files?.[0];
					if (file) openFile(file);
					event.target.value = "";
				}
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("input", {
				ref: markRef,
				className: "sr-only",
				type: "file",
				accept: "image/png,image/*",
				onChange: (event) => {
					const file = event.target.files?.[0];
					if (file) openMark(file);
					event.target.value = "";
				}
			})
		]
	});
}
function StepTab({ label, active, disabled, onClick }) {
	return /* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
		type: "button",
		disabled,
		onClick,
		className: `min-h-11 shrink-0 rounded-full px-4 text-sm font-semibold ${active ? "bg-accent text-accent-ink" : "bg-surface text-muted"} disabled:opacity-40`,
		children: label
	});
}
function Stage({ sourceKind, sourceName, time, videoRef, videoURL, showVideo, watermark, caption }) {
	const shift = time % 8 / 8;
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
		className: "overflow-hidden rounded-2xl border border-line bg-surface",
		children: [/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
			className: "relative aspect-video bg-canvas",
			children: [
				videoURL ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)("video", {
					ref: videoRef,
					src: videoURL,
					playsInline: true,
					className: showVideo ? "absolute inset-0 h-full w-full object-contain" : "hidden"
				}) : null,
				sourceKind !== "file" ? /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
					className: "absolute inset-0 flex flex-col justify-between p-4",
					children: [
						/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
							className: "flex items-start justify-between gap-3",
							children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
								className: "font-display text-3xl leading-none",
								children: sourceKind === "demo" ? "Rollo demo" : "Corte"
							}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
								className: "font-mono text-sm tabular-nums text-accent",
								children: formatTimecode(time)
							})]
						}),
						/* @__PURE__ */ (0, import_jsx_runtime.jsx)("div", {
							className: "relative h-16 overflow-hidden rounded-xl bg-raised",
							children: /* @__PURE__ */ (0, import_jsx_runtime.jsx)("div", {
								className: "absolute inset-y-0 w-1/3 bg-accent",
								style: {
									left: `${shift * 70}%`,
									opacity: sourceKind === "demo" ? .9 : .35
								}
							})
						}),
						/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
							className: "max-w-xs text-sm text-muted",
							children: sourceKind === "demo" ? "No es el maestro. Sirve para recorrer zonas, swipe y armado." : "El video no se corta hasta que pedís los trailers finales."
						})
					]
				}) : /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
					className: "pointer-events-none absolute left-3 top-3 rounded-full bg-canvas px-2 py-1 font-mono text-xs tabular-nums text-ink",
					children: formatTimecode(time)
				}),
				watermark ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)("img", {
					src: watermark,
					alt: "",
					className: "pointer-events-none absolute w-1/2",
					style: {
						left: `${WATERMARK.marginLeft * 100}%`,
						bottom: `${WATERMARK.marginBottom * 100}%`,
						opacity: WATERMARK.opacity
					}
				}) : null
			]
		}), /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
			className: "flex items-center justify-between gap-3 px-4 py-3 text-sm",
			children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "truncate text-muted",
				children: sourceName || "Sin maestro"
			}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "shrink-0 text-ink",
				children: caption
			})]
		})]
	});
}
function SourceStep({ setCount, clipDuration, watermarkName, onSetCount, onClip, onDemo, onPickVideo, onPickMark }) {
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
		className: "space-y-4",
		children: [
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("h1", {
				className: "font-display text-3xl",
				children: "Un maestro, dos zonas, un swipe"
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "text-muted",
				children: "Marcás la previa y la acción, sorteás de 12 a 15 sets y te quedás con lo que sirve. Con eso se arman unos 8 trailers, prestando clips si una letra quedó incompleta."
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
				type: "button",
				className: "min-h-11 w-full rounded-2xl bg-accent px-4 font-semibold text-accent-ink",
				onClick: onPickVideo,
				children: "Abrir video maestro"
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
				type: "button",
				className: "min-h-11 w-full rounded-2xl border border-line bg-surface px-4 font-semibold",
				onClick: onDemo,
				children: "Probar con rollo demo"
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
				type: "button",
				className: "min-h-11 w-full rounded-2xl border border-line bg-surface px-4 font-semibold",
				onClick: onPickMark,
				children: watermarkName ? `Marca: ${watermarkName}` : "Marca de agua PNG"
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("label", {
				className: "block text-sm text-muted",
				children: [
					"Sets candidatos: ",
					setCount,
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)("input", {
						className: "mt-2 w-full accent-accent",
						type: "range",
						min: 1,
						max: 26,
						value: setCount,
						onChange: (event) => onSetCount(Number(event.target.value))
					})
				]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("label", {
				className: "block text-sm text-muted",
				children: [
					"Fragmento: ",
					clipDuration.toFixed(1),
					" s",
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)("input", {
						className: "mt-2 w-full accent-accent",
						type: "range",
						min: 1,
						max: 12,
						step: .5,
						value: clipDuration,
						onChange: (event) => onClip(Number(event.target.value))
					})
				]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("p", {
				className: "text-sm text-muted",
				children: [
					"La marca queda en 50% del ancho, 55% de opacidad y 5% de margen abajo a la izquierda. En el teléfono, el H.264 sale a ",
					videoBitrate(1080) / 1e6,
					" Mbps en 1080p."
				]
			})
		]
	});
}
function ZonesStep({ duration, clipDuration, seg1, seg2, setCount, issues, onSeg1, onSeg2, onSeek, onPreview1, onPreview2, onReflow, onGenerate }) {
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
		className: "space-y-5",
		children: [
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("h1", {
				className: "font-display text-3xl",
				children: "Zonas útiles"
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)(Timeline, {
				duration,
				seg1,
				seg2
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", { children: [
				/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
					className: "font-semibold",
					children: "Segmento 1 · Previa · slot 01"
				}),
				/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("p", {
					className: "mt-1 font-mono text-sm tabular-nums text-muted",
					children: [
						formatTimecode(seg1.start),
						" → ",
						formatTimecode(seg1.end)
					]
				}),
				/* @__PURE__ */ (0, import_jsx_runtime.jsx)(DualRange, {
					min: 0,
					max: Math.max(seg2.start, clipDuration),
					start: seg1.start,
					end: seg1.end,
					minGap: clipDuration,
					onChange: (start, end) => onSeg1({
						start,
						end
					}),
					onScrub: onSeek
				})
			] }),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", { children: [
				/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
					className: "font-semibold",
					children: "Segmento 2 · Acción · slots 02 a 07"
				}),
				/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("p", {
					className: "mt-1 font-mono text-sm tabular-nums text-muted",
					children: [
						formatTimecode(seg2.start),
						" → ",
						formatTimecode(seg2.end)
					]
				}),
				/* @__PURE__ */ (0, import_jsx_runtime.jsx)(DualRange, {
					min: seg1.end,
					max: Math.max(duration, seg1.end + 6 * clipDuration),
					start: seg2.start,
					end: seg2.end,
					minGap: 6 * clipDuration,
					onChange: (start, end) => onSeg2({
						start,
						end
					}),
					onScrub: onSeek
				})
			] }),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
				className: "grid grid-cols-2 gap-2",
				children: [
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)(TimeField, {
						label: "Previa in",
						value: seg1.start,
						onCommit: (start) => onSeg1({
							...seg1,
							start
						})
					}),
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)(TimeField, {
						label: "Previa out",
						value: seg1.end,
						onCommit: (end) => onSeg1({
							...seg1,
							end
						})
					}),
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)(TimeField, {
						label: "Acción in",
						value: seg2.start,
						onCommit: (start) => onSeg2({
							...seg2,
							start
						})
					}),
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)(TimeField, {
						label: "Acción out",
						value: seg2.end,
						onCommit: (end) => onSeg2({
							...seg2,
							end
						})
					})
				]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
				className: "grid grid-cols-2 gap-2",
				children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
					type: "button",
					className: "min-h-11 rounded-2xl border border-line bg-surface px-3 text-sm font-semibold",
					onClick: onPreview1,
					children: "Previsualizar previa"
				}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
					type: "button",
					className: "min-h-11 rounded-2xl border border-line bg-surface px-3 text-sm font-semibold",
					onClick: onPreview2,
					children: "Previsualizar acción"
				})]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
				type: "button",
				className: "min-h-11 w-full rounded-2xl border border-line px-4 text-sm font-semibold",
				onClick: onReflow,
				children: "Reacomodar zonas"
			}),
			issues.map((issue) => /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "text-sm text-ink",
				children: issue
			}, issue)),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("button", {
				type: "button",
				disabled: issues.length > 0,
				className: "min-h-11 w-full rounded-2xl bg-accent px-4 font-semibold text-accent-ink disabled:opacity-40",
				onClick: onGenerate,
				children: [
					"Generar ",
					setCount,
					" sets"
				]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("p", {
				className: "text-sm text-muted",
				children: [
					"No se crean ",
					setCount * 7,
					" archivos. Solo la tabla de tiempos."
				]
			})
		]
	});
}
function SwipeStep({ clip, index, total, sirve, no, onDecide, onUndo, onApproveRest, onFinish }) {
	const [drag, setDrag] = (0, import_react.useState)(0);
	const origin = (0, import_react.useRef)(null);
	(0, import_react.useEffect)(() => {
		function onKey(event) {
			const target = event.target;
			if (target && (target.tagName === "INPUT" || target.tagName === "TEXTAREA")) return;
			if (event.key === "ArrowRight") onDecide(true);
			if (event.key === "ArrowLeft") onDecide(false);
			if (event.key === "Backspace") onUndo();
		}
		window.addEventListener("keydown", onKey);
		return () => window.removeEventListener("keydown", onKey);
	}, [onDecide, onUndo]);
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
		className: "space-y-4",
		children: [
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
				className: "flex items-end justify-between gap-3",
				children: [/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("h1", {
					className: "font-display text-5xl leading-none",
					children: [
						clip.letter,
						" · ",
						String(clip.slot).padStart(2, "0")
					]
				}), /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("p", {
					className: "font-mono text-sm tabular-nums text-muted",
					children: [
						index + 1,
						"/",
						total
					]
				})]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("p", {
				className: "text-sm text-muted",
				children: [
					SLOT_NAME[clip.slot],
					" · Sirve ",
					sirve,
					" · No ",
					no
				]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
				className: "touch-pan-y rounded-2xl border border-line bg-surface px-4 py-8 text-center",
				style: { transform: `translateX(${drag}px) rotate(${drag / 18}deg)` },
				onPointerDown: (event) => {
					origin.current = event.clientX;
					event.currentTarget.setPointerCapture(event.pointerId);
				},
				onPointerMove: (event) => {
					if (origin.current == null) return;
					setDrag(event.clientX - origin.current);
				},
				onPointerUp: () => {
					if (drag > 72) onDecide(true);
					else if (drag < -72) onDecide(false);
					origin.current = null;
					setDrag(0);
				},
				children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
					className: "font-display text-2xl",
					children: drag > 24 ? "Sirve" : drag < -24 ? "No" : "Deslizá"
				}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
					className: "mt-2 font-mono text-sm tabular-nums text-muted",
					children: formatTimecode(clip.start)
				})]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
				className: "grid grid-cols-2 gap-2",
				children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
					type: "button",
					className: "min-h-11 rounded-2xl border border-line bg-surface font-semibold",
					onClick: () => onDecide(false),
					children: "No"
				}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
					type: "button",
					className: "min-h-11 rounded-2xl bg-accent font-semibold text-accent-ink",
					onClick: () => onDecide(true),
					children: "Sirve"
				})]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
				className: "grid grid-cols-2 gap-2",
				children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
					type: "button",
					className: "min-h-11 rounded-2xl border border-line text-sm font-semibold",
					onClick: onUndo,
					children: "Deshacer"
				}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
					type: "button",
					className: "min-h-11 rounded-2xl border border-line text-sm font-semibold",
					onClick: onApproveRest,
					children: "Aprobar resto"
				})]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
				type: "button",
				className: "min-h-11 w-full rounded-2xl border border-line text-sm font-semibold",
				onClick: onFinish,
				children: "Terminar y armar"
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "text-sm text-muted",
				children: "También con las flechas del teclado. Retroceso deshace."
			})
		]
	});
}
function BuildStep({ stock, finalCount, maxCount, plans, error, onCount, onBuild, onPlay, onReport }) {
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
		className: "space-y-4",
		children: [
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("h1", {
				className: "font-display text-3xl",
				children: [
					stock.approved,
					" sirven · ",
					stock.discarded,
					" no"
				]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("div", {
				className: "grid grid-cols-4 gap-2",
				children: Array.from({ length: 7 }, (_, slot) => /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
					className: "rounded-xl bg-surface px-3 py-2",
					children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
						className: "font-mono text-xs text-muted",
						children: String(slot + 1).padStart(2, "0")
					}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
						className: "text-lg font-semibold tabular-nums",
						children: stock.bySlot[slot + 1] ?? 0
					})]
				}, slot + 1))
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("label", {
				className: "block text-sm text-muted",
				children: [
					"Trailers finales: ",
					finalCount,
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)("input", {
						className: "mt-2 w-full accent-accent",
						type: "range",
						min: 1,
						max: maxCount,
						value: Math.min(finalCount, maxCount),
						onChange: (event) => onCount(Number(event.target.value))
					})
				]
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "text-sm text-muted",
				children: "Apertura con 03 o 04, después el 01, y el resto en orden. Si falta un tipo se presta el fragmento menos usado."
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("button", {
				type: "button",
				className: "min-h-11 w-full rounded-2xl bg-accent font-semibold text-accent-ink",
				onClick: onBuild,
				children: ["Armar ", Math.min(finalCount, maxCount)]
			}),
			error ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "text-sm",
				children: error
			}) : null,
			plans?.notes.map((note) => /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "text-sm text-muted",
				children: note
			}, note)),
			plans?.trailers.map((trailer) => /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("article", {
				className: "rounded-2xl bg-surface p-4",
				children: [
					/* @__PURE__ */ (0, import_jsx_runtime.jsxs)("h2", {
						className: "font-semibold",
						children: [
							"Trailer ",
							trailer.index,
							" · base ",
							trailer.baseLetter,
							" · ",
							trailer.clips.length,
							" clips"
						]
					}),
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)("ol", {
						className: "mt-2 space-y-1",
						children: trailer.clips.map((clip, position) => /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("li", {
							className: "font-mono text-xs tabular-nums text-muted",
							children: [
								position + 1,
								". ",
								clip.id,
								" ",
								formatTimecode(clip.start),
								" ",
								clip.role === "PROPIO" ? "propio" : "prestado"
							]
						}, `${trailer.index}-${position}`))
					}),
					/* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
						type: "button",
						className: "mt-3 min-h-11 rounded-full border border-line px-4 text-sm font-semibold",
						onClick: () => onPlay(trailer),
						children: "Reproducir sobre el maestro"
					})
				]
			}, trailer.index)),
			plans ? /* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
				type: "button",
				className: "min-h-11 w-full rounded-2xl border border-line font-semibold",
				onClick: onReport,
				children: "Descargar composicion.txt"
			}) : null,
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "text-sm text-muted",
				children: "En el iPhone esa reproducción es el render: H.264, AAC 192 kbps y la marca en la misma pasada. Acá el maestro no se vuelve a codificar."
			})
		]
	});
}
function PackageStep() {
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
		className: "space-y-4",
		children: [
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("h1", {
				className: "font-display text-3xl",
				children: "Fuentes para Xcode"
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "text-muted",
				children: "Carpeta lista para la persona que monta la app. Si el proyecto ya existe, el grupo Domain entra primero: no depende de las pantallas."
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("a", {
				href: "/TrailerCorte-iOS.zip",
				download: true,
				className: "inline-flex min-h-11 w-full items-center justify-center rounded-2xl bg-accent px-4 font-semibold text-accent-ink",
				children: "Descargar TrailerCorte-iOS.zip"
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("ol", {
				className: "space-y-3",
				children: [
					["Domain", "Muestreo, validación, préstamo de clips y composicion.txt. Sin UIKit."],
					["Playback", "Loop del maestro entre dos tiempos y la marca encima."],
					["Render", "Una pasada AVFoundation: corte, unión, PNG, HDR a SDR."],
					["Persistence", "corte-memoria.json y bookmark del video."],
					["Features", "Importar, dos sliders, swipe, armar y compartir."],
					["TrailerCorteTests", "Los mismos casos que el banco, semilla 42 incluida."]
				].map(([title, copy]) => /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("li", {
					className: "rounded-2xl bg-surface px-4 py-3",
					children: [/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
						className: "font-semibold",
						children: title
					}), /* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
						className: "text-sm text-muted",
						children: copy
					})]
				}, title))
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("p", {
				className: "text-sm text-muted",
				children: "En la Mac: instalá XcodeGen, entrá a la carpeta y corré xcodegen generate. iOS 17, solo iPhone. El README de adentro tiene el mapa y las reglas de armado."
			})
		]
	});
}
function Timeline({ duration, seg1, seg2 }) {
	const safe = Math.max(duration, .001);
	const block = (start, end, className, key) => /* @__PURE__ */ (0, import_jsx_runtime.jsx)("span", {
		className: `absolute inset-y-0 ${className}`,
		style: {
			left: `${start / safe * 100}%`,
			width: `${(end - start) / safe * 100}%`
		}
	}, key);
	const sixth = seg2.end > seg2.start ? (seg2.end - seg2.start) / 6 : 0;
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
		className: "relative h-8 overflow-hidden rounded-full bg-raised",
		children: [block(seg1.start, seg1.end, "bg-accent", "s1"), Array.from({ length: 6 }, (_, index) => block(seg2.start + sixth * index, seg2.start + sixth * (index + 1), index % 2 ? "bg-accent/40" : "bg-accent/70", `z${index}`))]
	});
}
function DualRange({ min, max, start, end, minGap, onChange, onScrub }) {
	const ref = (0, import_react.useRef)(null);
	const drag = (0, import_react.useRef)(null);
	const span = Math.max(.001, max - min);
	const left = (Math.min(Math.max(start, min), max) - min) / span * 100;
	const right = (Math.min(Math.max(end, min), max) - min) / span * 100;
	function at(clientX) {
		const rect = ref.current?.getBoundingClientRect();
		if (!rect || rect.width <= 0) return min;
		return min + Math.min(1, Math.max(0, (clientX - rect.left) / rect.width)) * (max - min);
	}
	function move(clientX) {
		const value = at(clientX);
		if (drag.current === "start") {
			const next = Math.min(Math.max(min, value), end - minGap);
			onChange(next, end);
			onScrub(next);
		} else if (drag.current === "end") {
			const next = Math.max(Math.min(max, value), start + minGap);
			onChange(start, next);
			onScrub(next);
		}
	}
	function begin(which) {
		drag.current = which;
		const onMove = (event) => move(event.clientX);
		const onUp = () => {
			drag.current = null;
			window.removeEventListener("pointermove", onMove);
			window.removeEventListener("pointerup", onUp);
		};
		window.addEventListener("pointermove", onMove);
		window.addEventListener("pointerup", onUp);
	}
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("div", {
		ref,
		className: "relative mt-3 h-11 touch-none",
		onPointerUp: () => {
			drag.current = null;
		},
		children: [
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("div", { className: "absolute top-1/2 h-1.5 w-full -translate-y-1/2 rounded-full bg-raised" }),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)("div", {
				className: "absolute top-1/2 h-1.5 -translate-y-1/2 rounded-full bg-accent",
				style: {
					left: `${left}%`,
					width: `${Math.max(0, right - left)}%`
				}
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)(Thumb, {
				label: "Inicio",
				percent: left,
				onDown: () => begin("start")
			}),
			/* @__PURE__ */ (0, import_jsx_runtime.jsx)(Thumb, {
				label: "Fin",
				percent: right,
				onDown: () => begin("end")
			})
		]
	});
}
function Thumb({ percent, label, onDown }) {
	return /* @__PURE__ */ (0, import_jsx_runtime.jsx)("button", {
		type: "button",
		"aria-label": label,
		className: "absolute top-1/2 h-11 w-11 -translate-x-1/2 -translate-y-1/2 rounded-full",
		style: { left: `${percent}%` },
		onPointerDown: onDown,
		children: /* @__PURE__ */ (0, import_jsx_runtime.jsx)("span", { className: "mx-auto block h-5 w-5 rounded-full border-4 border-canvas bg-accent" })
	});
}
function TimeField({ label, value, onCommit }) {
	const [text, setText] = (0, import_react.useState)(formatTimecode(value));
	(0, import_react.useEffect)(() => setText(formatTimecode(value)), [value]);
	return /* @__PURE__ */ (0, import_jsx_runtime.jsxs)("label", {
		className: "block text-xs text-muted",
		children: [label, /* @__PURE__ */ (0, import_jsx_runtime.jsx)("input", {
			className: "mt-1 w-full rounded-xl bg-surface px-3 py-3 font-mono text-sm tabular-nums text-ink",
			value: text,
			onChange: (event) => setText(event.target.value),
			onBlur: () => {
				const parsed = parseTimecode(text);
				if (parsed == null) setText(formatTimecode(value));
				else onCommit(parsed);
			}
		})]
	});
}
function Home() {
	return /* @__PURE__ */ (0, import_jsx_runtime.jsx)(Studio, {});
}
//#endregion
export { Home as component };
