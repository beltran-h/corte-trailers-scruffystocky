import { useEffect, useRef, useState, type RefObject } from "react";
import {
  AssembleError,
  DEFAULT_CLIP_DURATION,
  DEFAULT_SETS,
  MAX_SETS,
  MIN_SETS,
  SLOT_NAME,
  WATERMARK,
  assembleTrailers,
  formatTimecode,
  inventory,
  parseTimecode,
  renderComposition,
  sampleCandidates,
  setupIssues,
  suggestSegments,
  suggestedFinalCount,
  videoBitrate,
  type AssemblyResult,
  type ClipCandidate,
  type TimeRange,
  type TrailerPlan,
} from "@/lib/corte/engine";

type Step = "source" | "zones" | "swipe" | "build" | "package";
type SourceKind = "none" | "demo" | "file";
type Loop = { start: number; end: number; replay: boolean };

const STORAGE_KEY = "corte.session.v1";
const DEMO_DURATION = 180;

type Saved = {
  step: Step;
  sourceKind: SourceKind;
  sourceName: string;
  duration: number;
  setCount: number;
  clipDuration: number;
  seg1: TimeRange;
  seg2: TimeRange;
  seed: number;
  candidates: ClipCandidate[];
  cursor: number;
  finalCount: number;
  watermarkDataURL: string | null;
  watermarkName: string | null;
};

const emptyRange: TimeRange = { start: 0, end: 0 };

export function Studio() {
  const [step, setStep] = useState<Step>("source");
  const [sourceKind, setSourceKind] = useState<SourceKind>("none");
  const [sourceName, setSourceName] = useState("");
  const [duration, setDuration] = useState(0);
  const [setCount, setSetCount] = useState(DEFAULT_SETS);
  const [clipDuration, setClipDuration] = useState(DEFAULT_CLIP_DURATION);
  const [seg1, setSeg1] = useState<TimeRange>(emptyRange);
  const [seg2, setSeg2] = useState<TimeRange>(emptyRange);
  const [seed, setSeed] = useState(1);
  const [candidates, setCandidates] = useState<ClipCandidate[]>([]);
  const [cursor, setCursor] = useState(0);
  const [finalCount, setFinalCount] = useState(8);
  const [watermarkDataURL, setWatermarkDataURL] = useState<string | null>(null);
  const [watermarkName, setWatermarkName] = useState<string | null>(null);
  const [videoURL, setVideoURL] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [plans, setPlans] = useState<AssemblyResult | null>(null);
  const [planError, setPlanError] = useState<string | null>(null);
  const [time, setTime] = useState(0);
  const [playing, setPlaying] = useState(false);
  const [loop, setLoop] = useState<Loop | null>(null);
  const [caption, setCaption] = useState("");
  const [ready, setReady] = useState(false);

  const videoRef = useRef<HTMLVideoElement>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const markRef = useRef<HTMLInputElement>(null);
  const onEndedRef = useRef<(() => void) | null>(null);
  const timeRef = useRef(0);
  timeRef.current = time;

  useEffect(() => {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      if (!raw) return;
      const saved = JSON.parse(raw) as Saved;
      if (!saved || saved.sourceKind === "file") {
        if (saved?.sourceKind === "file" && saved.candidates?.length) {
          setNotice(`Había un swipe de ${saved.sourceName}. Volvé a abrir ese archivo para retomarlo.`);
        }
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
    } catch {
      /* sesión vieja ilegible */
    } finally {
      setReady(true);
    }
  }, []);

  useEffect(() => {
    if (!ready || sourceKind === "file") return;
    const payload: Saved = {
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
      watermarkDataURL: watermarkDataURL && watermarkDataURL.length < 1_200_000 ? watermarkDataURL : null,
      watermarkName,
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
    watermarkName,
  ]);

  useEffect(() => {
    if (!playing || !loop) return;
    if (sourceKind === "demo") {
      let raf = 0;
      let last = performance.now();
      let cursorTime = timeRef.current;
      const tick = (now: number) => {
        const dt = Math.min(0.05, (now - last) / 1000);
        last = now;
        cursorTime += dt;
        if (cursorTime >= loop.end) {
          if (loop.replay) {
            cursorTime = loop.start;
          } else {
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
      if (video.currentTime >= loop.end - 0.04) {
        if (loop.replay) {
          video.currentTime = loop.start;
        } else {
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
  }, [playing, loop, sourceKind]);

  function seek(seconds: number) {
    setPlaying(false);
    setTime(seconds);
    if (videoRef.current && sourceKind === "file") videoRef.current.currentTime = seconds;
  }

  function playRange(start: number, end: number, replay: boolean, onEnd?: () => void) {
    onEndedRef.current = onEnd ?? null;
    setLoop({ start, end, replay });
    setTime(start);
    setPlaying(true);
    const video = videoRef.current;
    if (video && sourceKind === "file") {
      video.currentTime = start;
      void video.play().catch(() => setNotice("Tocá Reproducir si el navegador bloqueó el audio."));
    }
  }

  function armSource(nextDuration: number, kind: SourceKind, name: string) {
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
      setSeg1({ start: 0, end: Math.min(nextDuration, clipDuration) });
      setSeg2({ start: 0, end: nextDuration });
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

  function openFile(file: File) {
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

  function openMark(file: File) {
    if (file.size > 1_500_000) {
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
    duration: duration || undefined,
  });

  function generate() {
    if (issues.length) {
      setNotice(issues.map((issue) => issue.message).join(" "));
      return;
    }
    const nextSeed = Math.floor(Math.random() * 0xffffffff);
    try {
      const next = sampleCandidates({ setCount, clipDuration, seg1, seg2, duration, seed: nextSeed });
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

  function decide(keep: boolean) {
    if (!candidates[cursor]) return;
    const next = candidates.map((clip, index) => (index === cursor ? { ...clip, keep } : clip));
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
    setCandidates(candidates.map((clip, index) => (index === nextCursor ? { ...clip, keep: null } : clip)));
    setCursor(nextCursor);
    setStep("swipe");
    const clip = candidates[nextCursor];
    if (!clip) return;
    setCaption(`${clip.letter} · ${String(clip.slot).padStart(2, "0")}`);
    playRange(clip.start, clip.start + clip.duration, true);
  }

  function finish(approveRest: boolean) {
    if (!candidates.length) return;
    const next = candidates.map((clip, index) => (index >= cursor && clip.keep == null ? { ...clip, keep: approveRest } : clip));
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

  function playTrailer(plan: TrailerPlan) {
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
      seg2,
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

  return (
    <div className="min-h-screen bg-canvas text-ink">
      <header className="mx-auto flex w-full max-w-6xl items-end justify-between gap-3 px-4 py-4 lg:px-8">
        <div>
          <p className="font-display text-4xl leading-none">Corte</p>
          <p className="mt-1 text-sm text-muted">Trailers desde el maestro, sin pre-cortes</p>
        </div>
        <button
          type="button"
          className="min-h-11 rounded-full bg-accent px-4 text-sm font-semibold text-accent-ink"
          onClick={() => setStep("package")}
        >
          Paquete iOS
        </button>
      </header>

      <nav className="mx-auto flex w-full max-w-6xl gap-2 overflow-x-auto px-4 pb-4 lg:px-8">
        <StepTab label="Fuente" active={step === "source"} onClick={() => setStep("source")} />
        <StepTab label="Zonas" active={step === "zones"} disabled={!duration} onClick={() => setStep("zones")} />
        <StepTab label="Swipe" active={step === "swipe"} disabled={!candidates.length} onClick={() => setStep("swipe")} />
        <StepTab label="Armar" active={step === "build"} disabled={!candidates.length} onClick={() => setStep("build")} />
      </nav>

      <main className="mx-auto grid w-full max-w-6xl gap-6 px-4 pb-16 lg:grid-cols-[minmax(0,440px)_minmax(0,1fr)] lg:px-8">
        <div className="lg:sticky lg:top-4 lg:self-start">
          <Stage
            sourceKind={sourceKind}
            sourceName={sourceName}
            time={time}
            videoRef={videoRef}
            videoURL={videoURL}
            showVideo={sourceKind === "file"}
            watermark={watermarkDataURL}
            caption={caption}
          />
        </div>

        <section className="min-w-0">
          {notice ? (
            <p className="mb-4 rounded-2xl bg-surface px-4 py-3 text-sm text-ink">{notice}</p>
          ) : null}

          {step === "source" ? (
            <SourceStep
              setCount={setCount}
              clipDuration={clipDuration}
              watermarkName={watermarkName}
              onSetCount={setSetCount}
              onClip={(value) => {
                setClipDuration(value);
                if (duration) {
                  const suggested = suggestSegments(duration, value);
                  if (suggested) {
                    setSeg1(suggested.seg1);
                    setSeg2(suggested.seg2);
                  }
                }
              }}
              onDemo={openDemo}
              onPickVideo={() => fileRef.current?.click()}
              onPickMark={() => markRef.current?.click()}
            />
          ) : null}

          {step === "zones" ? (
            <ZonesStep
              duration={duration}
              clipDuration={clipDuration}
              seg1={seg1}
              seg2={seg2}
              setCount={setCount}
              issues={issues.map((issue) => issue.message)}
              onSeg1={setSeg1}
              onSeg2={setSeg2}
              onSeek={seek}
              onPreview1={() => playRange(seg1.start, seg1.end, false)}
              onPreview2={() => playRange(seg2.start, seg2.end, false)}
              onReflow={() => {
                const suggested = suggestSegments(duration, clipDuration);
                if (!suggested) return;
                setSeg1(suggested.seg1);
                setSeg2(suggested.seg2);
                seek(suggested.seg1.start);
              }}
              onGenerate={generate}
            />
          ) : null}

          {step === "swipe" && current ? (
            <SwipeStep
              clip={current}
              index={cursor}
              total={candidates.length}
              sirve={stock.approved}
              no={stock.discarded}
              onDecide={decide}
              onUndo={undo}
              onApproveRest={() => finish(true)}
              onFinish={() => finish(false)}
            />
          ) : null}
          {step === "swipe" && !current ? (
            <div className="space-y-4">
              <h1 className="font-display text-3xl">Curaduría cerrada</h1>
              <button type="button" className="min-h-11 w-full rounded-2xl bg-accent font-semibold text-accent-ink" onClick={() => setStep("build")}>
                Ir a armar
              </button>
            </div>
          ) : null}

          {step === "build" ? (
            <BuildStep
              stock={stock}
              finalCount={finalCount}
              maxCount={Math.max(1, setCount)}
              plans={plans}
              error={planError}
              onCount={setFinalCount}
              onBuild={buildPlans}
              onPlay={playTrailer}
              onReport={downloadReport}
            />
          ) : null}

          {step === "package" ? <PackageStep /> : null}
        </section>
      </main>

      <input
        ref={fileRef}
        className="sr-only"
        type="file"
        accept="video/mp4,video/quicktime,video/*"
        onChange={(event) => {
          const file = event.target.files?.[0];
          if (file) openFile(file);
          event.target.value = "";
        }}
      />
      <input
        ref={markRef}
        className="sr-only"
        type="file"
        accept="image/png,image/*"
        onChange={(event) => {
          const file = event.target.files?.[0];
          if (file) openMark(file);
          event.target.value = "";
        }}
      />
    </div>
  );
}

function StepTab({
  label,
  active,
  disabled,
  onClick,
}: {
  label: string;
  active: boolean;
  disabled?: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      disabled={disabled}
      onClick={onClick}
      className={`min-h-11 shrink-0 rounded-full px-4 text-sm font-semibold ${
        active ? "bg-accent text-accent-ink" : "bg-surface text-muted"
      } disabled:opacity-40`}
    >
      {label}
    </button>
  );
}

function Stage({
  sourceKind,
  sourceName,
  time,
  videoRef,
  videoURL,
  showVideo,
  watermark,
  caption,
}: {
  sourceKind: SourceKind;
  sourceName: string;
  time: number;
  videoRef: RefObject<HTMLVideoElement | null>;
  videoURL: string | null;
  showVideo: boolean;
  watermark: string | null;
  caption: string;
}) {
  const shift = (time % 8) / 8;
  return (
    <div className="overflow-hidden rounded-2xl border border-line bg-surface">
      <div className="relative aspect-video bg-canvas">
        {videoURL ? (
          <video
            ref={videoRef}
            src={videoURL}
            playsInline
            className={showVideo ? "absolute inset-0 h-full w-full object-contain" : "hidden"}
          />
        ) : null}
        {sourceKind !== "file" ? (
          <div className="absolute inset-0 flex flex-col justify-between p-4">
            <div className="flex items-start justify-between gap-3">
              <p className="font-display text-3xl leading-none">{sourceKind === "demo" ? "Rollo demo" : "Corte"}</p>
              <p className="font-mono text-sm tabular-nums text-accent">{formatTimecode(time)}</p>
            </div>
            <div className="relative h-16 overflow-hidden rounded-xl bg-raised">
              <div
                className="absolute inset-y-0 w-1/3 bg-accent"
                style={{ left: `${shift * 70}%`, opacity: sourceKind === "demo" ? 0.9 : 0.35 }}
              />
            </div>
            <p className="max-w-xs text-sm text-muted">
              {sourceKind === "demo"
                ? "No es el maestro. Sirve para recorrer zonas, swipe y armado."
                : "El video no se corta hasta que pedís los trailers finales."}
            </p>
          </div>
        ) : (
          <p className="pointer-events-none absolute left-3 top-3 rounded-full bg-canvas px-2 py-1 font-mono text-xs tabular-nums text-ink">
            {formatTimecode(time)}
          </p>
        )}
        {watermark ? (
          <img
            src={watermark}
            alt=""
            className="pointer-events-none absolute w-1/2"
            style={{
              left: `${WATERMARK.marginLeft * 100}%`,
              bottom: `${WATERMARK.marginBottom * 100}%`,
              opacity: WATERMARK.opacity,
            }}
          />
        ) : null}
      </div>
      <div className="flex items-center justify-between gap-3 px-4 py-3 text-sm">
        <p className="truncate text-muted">{sourceName || "Sin maestro"}</p>
        <p className="shrink-0 text-ink">{caption}</p>
      </div>
    </div>
  );
}

function SourceStep({
  setCount,
  clipDuration,
  watermarkName,
  onSetCount,
  onClip,
  onDemo,
  onPickVideo,
  onPickMark,
}: {
  setCount: number;
  clipDuration: number;
  watermarkName: string | null;
  onSetCount: (value: number) => void;
  onClip: (value: number) => void;
  onDemo: () => void;
  onPickVideo: () => void;
  onPickMark: () => void;
}) {
  return (
    <div className="space-y-4">
      <h1 className="font-display text-3xl">Un maestro, dos zonas, un swipe</h1>
      <p className="text-muted">
        Marcás la previa y la acción, sorteás de 12 a 15 sets y te quedás con lo que sirve. Con eso se arman unos 8 trailers, prestando clips si una letra quedó incompleta.
      </p>
      <button type="button" className="min-h-11 w-full rounded-2xl bg-accent px-4 font-semibold text-accent-ink" onClick={onPickVideo}>
        Abrir video maestro
      </button>
      <button type="button" className="min-h-11 w-full rounded-2xl border border-line bg-surface px-4 font-semibold" onClick={onDemo}>
        Probar con rollo demo
      </button>
      <button type="button" className="min-h-11 w-full rounded-2xl border border-line bg-surface px-4 font-semibold" onClick={onPickMark}>
        {watermarkName ? `Marca: ${watermarkName}` : "Marca de agua PNG"}
      </button>
      <label className="block text-sm text-muted">
        Sets candidatos: {setCount}
        <input
          className="mt-2 w-full accent-accent"
          type="range"
          min={MIN_SETS}
          max={MAX_SETS}
          value={setCount}
          onChange={(event) => onSetCount(Number(event.target.value))}
        />
      </label>
      <label className="block text-sm text-muted">
        Fragmento: {clipDuration.toFixed(1)} s
        <input
          className="mt-2 w-full accent-accent"
          type="range"
          min={1}
          max={12}
          step={0.5}
          value={clipDuration}
          onChange={(event) => onClip(Number(event.target.value))}
        />
      </label>
      <p className="text-sm text-muted">
        La marca queda en 50% del ancho, 55% de opacidad y 5% de margen abajo a la izquierda. En el teléfono, el H.264 sale a {videoBitrate(1080) / 1_000_000} Mbps en 1080p.
      </p>
    </div>
  );
}

function ZonesStep({
  duration,
  clipDuration,
  seg1,
  seg2,
  setCount,
  issues,
  onSeg1,
  onSeg2,
  onSeek,
  onPreview1,
  onPreview2,
  onReflow,
  onGenerate,
}: {
  duration: number;
  clipDuration: number;
  seg1: TimeRange;
  seg2: TimeRange;
  setCount: number;
  issues: string[];
  onSeg1: (range: TimeRange) => void;
  onSeg2: (range: TimeRange) => void;
  onSeek: (seconds: number) => void;
  onPreview1: () => void;
  onPreview2: () => void;
  onReflow: () => void;
  onGenerate: () => void;
}) {
  return (
    <div className="space-y-5">
      <h1 className="font-display text-3xl">Zonas útiles</h1>
      <Timeline duration={duration} seg1={seg1} seg2={seg2} />
      <div>
        <p className="font-semibold">Segmento 1 · Previa · slot 01</p>
        <p className="mt-1 font-mono text-sm tabular-nums text-muted">
          {formatTimecode(seg1.start)} → {formatTimecode(seg1.end)}
        </p>
        <DualRange
          min={0}
          max={Math.max(seg2.start, clipDuration)}
          start={seg1.start}
          end={seg1.end}
          minGap={clipDuration}
          onChange={(start, end) => onSeg1({ start, end })}
          onScrub={onSeek}
        />
      </div>
      <div>
        <p className="font-semibold">Segmento 2 · Acción · slots 02 a 07</p>
        <p className="mt-1 font-mono text-sm tabular-nums text-muted">
          {formatTimecode(seg2.start)} → {formatTimecode(seg2.end)}
        </p>
        <DualRange
          min={seg1.end}
          max={Math.max(duration, seg1.end + 6 * clipDuration)}
          start={seg2.start}
          end={seg2.end}
          minGap={6 * clipDuration}
          onChange={(start, end) => onSeg2({ start, end })}
          onScrub={onSeek}
        />
      </div>
      <div className="grid grid-cols-2 gap-2">
        <TimeField label="Previa in" value={seg1.start} onCommit={(start) => onSeg1({ ...seg1, start })} />
        <TimeField label="Previa out" value={seg1.end} onCommit={(end) => onSeg1({ ...seg1, end })} />
        <TimeField label="Acción in" value={seg2.start} onCommit={(start) => onSeg2({ ...seg2, start })} />
        <TimeField label="Acción out" value={seg2.end} onCommit={(end) => onSeg2({ ...seg2, end })} />
      </div>
      <div className="grid grid-cols-2 gap-2">
        <button type="button" className="min-h-11 rounded-2xl border border-line bg-surface px-3 text-sm font-semibold" onClick={onPreview1}>
          Previsualizar previa
        </button>
        <button type="button" className="min-h-11 rounded-2xl border border-line bg-surface px-3 text-sm font-semibold" onClick={onPreview2}>
          Previsualizar acción
        </button>
      </div>
      <button type="button" className="min-h-11 w-full rounded-2xl border border-line px-4 text-sm font-semibold" onClick={onReflow}>
        Reacomodar zonas
      </button>
      {issues.map((issue) => (
        <p key={issue} className="text-sm text-ink">
          {issue}
        </p>
      ))}
      <button
        type="button"
        disabled={issues.length > 0}
        className="min-h-11 w-full rounded-2xl bg-accent px-4 font-semibold text-accent-ink disabled:opacity-40"
        onClick={onGenerate}
      >
        Generar {setCount} sets
      </button>
      <p className="text-sm text-muted">No se crean {setCount * 7} archivos. Solo la tabla de tiempos.</p>
    </div>
  );
}

function SwipeStep({
  clip,
  index,
  total,
  sirve,
  no,
  onDecide,
  onUndo,
  onApproveRest,
  onFinish,
}: {
  clip: ClipCandidate;
  index: number;
  total: number;
  sirve: number;
  no: number;
  onDecide: (keep: boolean) => void;
  onUndo: () => void;
  onApproveRest: () => void;
  onFinish: () => void;
}) {
  const [drag, setDrag] = useState(0);
  const origin = useRef<number | null>(null);

  useEffect(() => {
    function onKey(event: KeyboardEvent) {
      const target = event.target as HTMLElement | null;
      if (target && (target.tagName === "INPUT" || target.tagName === "TEXTAREA")) return;
      if (event.key === "ArrowRight") onDecide(true);
      if (event.key === "ArrowLeft") onDecide(false);
      if (event.key === "Backspace") onUndo();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onDecide, onUndo]);

  return (
    <div className="space-y-4">
      <div className="flex items-end justify-between gap-3">
        <h1 className="font-display text-5xl leading-none">
          {clip.letter} · {String(clip.slot).padStart(2, "0")}
        </h1>
        <p className="font-mono text-sm tabular-nums text-muted">
          {index + 1}/{total}
        </p>
      </div>
      <p className="text-sm text-muted">
        {SLOT_NAME[clip.slot]} · Sirve {sirve} · No {no}
      </p>
      <div
        className="touch-pan-y rounded-2xl border border-line bg-surface px-4 py-8 text-center"
        style={{ transform: `translateX(${drag}px) rotate(${drag / 18}deg)` }}
        onPointerDown={(event) => {
          origin.current = event.clientX;
          event.currentTarget.setPointerCapture(event.pointerId);
        }}
        onPointerMove={(event) => {
          if (origin.current == null) return;
          setDrag(event.clientX - origin.current);
        }}
        onPointerUp={() => {
          if (drag > 72) onDecide(true);
          else if (drag < -72) onDecide(false);
          origin.current = null;
          setDrag(0);
        }}
      >
        <p className="font-display text-2xl">{drag > 24 ? "Sirve" : drag < -24 ? "No" : "Deslizá"}</p>
        <p className="mt-2 font-mono text-sm tabular-nums text-muted">{formatTimecode(clip.start)}</p>
      </div>
      <div className="grid grid-cols-2 gap-2">
        <button type="button" className="min-h-11 rounded-2xl border border-line bg-surface font-semibold" onClick={() => onDecide(false)}>
          No
        </button>
        <button type="button" className="min-h-11 rounded-2xl bg-accent font-semibold text-accent-ink" onClick={() => onDecide(true)}>
          Sirve
        </button>
      </div>
      <div className="grid grid-cols-2 gap-2">
        <button type="button" className="min-h-11 rounded-2xl border border-line text-sm font-semibold" onClick={onUndo}>
          Deshacer
        </button>
        <button type="button" className="min-h-11 rounded-2xl border border-line text-sm font-semibold" onClick={onApproveRest}>
          Aprobar resto
        </button>
      </div>
      <button type="button" className="min-h-11 w-full rounded-2xl border border-line text-sm font-semibold" onClick={onFinish}>
        Terminar y armar
      </button>
      <p className="text-sm text-muted">También con las flechas del teclado. Retroceso deshace.</p>
    </div>
  );
}

function BuildStep({
  stock,
  finalCount,
  maxCount,
  plans,
  error,
  onCount,
  onBuild,
  onPlay,
  onReport,
}: {
  stock: ReturnType<typeof inventory>;
  finalCount: number;
  maxCount: number;
  plans: AssemblyResult | null;
  error: string | null;
  onCount: (value: number) => void;
  onBuild: () => void;
  onPlay: (plan: TrailerPlan) => void;
  onReport: () => void;
}) {
  return (
    <div className="space-y-4">
      <h1 className="font-display text-3xl">
        {stock.approved} sirven · {stock.discarded} no
      </h1>
      <div className="grid grid-cols-4 gap-2">
        {Array.from({ length: 7 }, (_, slot) => (
          <div key={slot + 1} className="rounded-xl bg-surface px-3 py-2">
            <p className="font-mono text-xs text-muted">{String(slot + 1).padStart(2, "0")}</p>
            <p className="text-lg font-semibold tabular-nums">{stock.bySlot[slot + 1] ?? 0}</p>
          </div>
        ))}
      </div>
      <label className="block text-sm text-muted">
        Trailers finales: {finalCount}
        <input
          className="mt-2 w-full accent-accent"
          type="range"
          min={1}
          max={maxCount}
          value={Math.min(finalCount, maxCount)}
          onChange={(event) => onCount(Number(event.target.value))}
        />
      </label>
      <p className="text-sm text-muted">
        Apertura con 03 o 04, después el 01, y el resto en orden. Si falta un tipo se presta el fragmento menos usado.
      </p>
      <button type="button" className="min-h-11 w-full rounded-2xl bg-accent font-semibold text-accent-ink" onClick={onBuild}>
        Armar {Math.min(finalCount, maxCount)}
      </button>
      {error ? <p className="text-sm">{error}</p> : null}
      {plans?.notes.map((note) => (
        <p key={note} className="text-sm text-muted">
          {note}
        </p>
      ))}
      {plans?.trailers.map((trailer) => (
        <article key={trailer.index} className="rounded-2xl bg-surface p-4">
          <h2 className="font-semibold">
            Trailer {trailer.index} · base {trailer.baseLetter} · {trailer.clips.length} clips
          </h2>
          <ol className="mt-2 space-y-1">
            {trailer.clips.map((clip, position) => (
              <li key={`${trailer.index}-${position}`} className="font-mono text-xs tabular-nums text-muted">
                {position + 1}. {clip.id} {formatTimecode(clip.start)} {clip.role === "PROPIO" ? "propio" : "prestado"}
              </li>
            ))}
          </ol>
          <button type="button" className="mt-3 min-h-11 rounded-full border border-line px-4 text-sm font-semibold" onClick={() => onPlay(trailer)}>
            Reproducir sobre el maestro
          </button>
        </article>
      ))}
      {plans ? (
        <button type="button" className="min-h-11 w-full rounded-2xl border border-line font-semibold" onClick={onReport}>
          Descargar composicion.txt
        </button>
      ) : null}
      <p className="text-sm text-muted">
        En el iPhone esa reproducción es el render: H.264, AAC 192 kbps y la marca en la misma pasada. Acá el maestro no se vuelve a codificar.
      </p>
    </div>
  );
}

function PackageStep() {
  const groups = [
    ["Domain", "Muestreo, validación, préstamo de clips y composicion.txt. Sin UIKit."],
    ["Playback", "Loop del maestro entre dos tiempos y la marca encima."],
    ["Render", "Una pasada AVFoundation: corte, unión, PNG, HDR a SDR."],
    ["Persistence", "corte-memoria.json y bookmark del video."],
    ["Features", "Importar, dos sliders, swipe, armar y compartir."],
    ["TrailerCorteTests", "Los mismos casos que el banco, semilla 42 incluida."],
  ];
  return (
    <div className="space-y-4">
      <h1 className="font-display text-3xl">Fuentes para Xcode</h1>
      <p className="text-muted">
        Carpeta lista para la persona que monta la app. Si el proyecto ya existe, el grupo Domain entra primero: no depende de las pantallas.
      </p>
      <a
        href="/TrailerCorte-iOS.zip"
        download
        className="inline-flex min-h-11 w-full items-center justify-center rounded-2xl bg-accent px-4 font-semibold text-accent-ink"
      >
        Descargar TrailerCorte-iOS.zip
      </a>
      <ol className="space-y-3">
        {groups.map(([title, copy]) => (
          <li key={title} className="rounded-2xl bg-surface px-4 py-3">
            <p className="font-semibold">{title}</p>
            <p className="text-sm text-muted">{copy}</p>
          </li>
        ))}
      </ol>
      <p className="text-sm text-muted">
        En la Mac: instalá XcodeGen, entrá a la carpeta y corré xcodegen generate. iOS 17, solo iPhone. El README de adentro tiene el mapa y las reglas de armado.
      </p>
    </div>
  );
}

function Timeline({ duration, seg1, seg2 }: { duration: number; seg1: TimeRange; seg2: TimeRange }) {
  const safe = Math.max(duration, 0.001);
  const block = (start: number, end: number, className: string, key: string) => (
    <span
      key={key}
      className={`absolute inset-y-0 ${className}`}
      style={{ left: `${(start / safe) * 100}%`, width: `${((end - start) / safe) * 100}%` }}
    />
  );
  const sixth = seg2.end > seg2.start ? (seg2.end - seg2.start) / 6 : 0;
  return (
    <div className="relative h-8 overflow-hidden rounded-full bg-raised">
      {block(seg1.start, seg1.end, "bg-accent", "s1")}
      {Array.from({ length: 6 }, (_, index) =>
        block(seg2.start + sixth * index, seg2.start + sixth * (index + 1), index % 2 ? "bg-accent/40" : "bg-accent/70", `z${index}`),
      )}
    </div>
  );
}

function DualRange({
  min,
  max,
  start,
  end,
  minGap,
  onChange,
  onScrub,
}: {
  min: number;
  max: number;
  start: number;
  end: number;
  minGap: number;
  onChange: (start: number, end: number) => void;
  onScrub: (seconds: number) => void;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const drag = useRef<"start" | "end" | null>(null);
  const span = Math.max(0.001, max - min);
  const left = ((Math.min(Math.max(start, min), max) - min) / span) * 100;
  const right = ((Math.min(Math.max(end, min), max) - min) / span) * 100;

  function at(clientX: number) {
    const rect = ref.current?.getBoundingClientRect();
    if (!rect || rect.width <= 0) return min;
    const ratio = Math.min(1, Math.max(0, (clientX - rect.left) / rect.width));
    return min + ratio * (max - min);
  }

  function move(clientX: number) {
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

  function begin(which: "start" | "end") {
    drag.current = which;
    const onMove = (event: PointerEvent) => move(event.clientX);
    const onUp = () => {
      drag.current = null;
      window.removeEventListener("pointermove", onMove);
      window.removeEventListener("pointerup", onUp);
    };
    window.addEventListener("pointermove", onMove);
    window.addEventListener("pointerup", onUp);
  }

  return (
    <div
      ref={ref}
      className="relative mt-3 h-11 touch-none"
      onPointerUp={() => {
        drag.current = null;
      }}
    >
      <div className="absolute top-1/2 h-1.5 w-full -translate-y-1/2 rounded-full bg-raised" />
      <div
        className="absolute top-1/2 h-1.5 -translate-y-1/2 rounded-full bg-accent"
        style={{ left: `${left}%`, width: `${Math.max(0, right - left)}%` }}
      />
      <Thumb
        label="Inicio"
        percent={left}
        onDown={() => begin("start")}
      />
      <Thumb
        label="Fin"
        percent={right}
        onDown={() => begin("end")}
      />
    </div>
  );
}

function Thumb({
  percent,
  label,
  onDown,
}: {
  percent: number;
  label: string;
  onDown: () => void;
}) {
  return (
    <button
      type="button"
      aria-label={label}
      className="absolute top-1/2 h-11 w-11 -translate-x-1/2 -translate-y-1/2 rounded-full"
      style={{ left: `${percent}%` }}
      onPointerDown={onDown}
    >
      <span className="mx-auto block h-5 w-5 rounded-full border-4 border-canvas bg-accent" />
    </button>
  );
}

function TimeField({ label, value, onCommit }: { label: string; value: number; onCommit: (seconds: number) => void }) {
  const [text, setText] = useState(formatTimecode(value));
  useEffect(() => setText(formatTimecode(value)), [value]);
  return (
    <label className="block text-xs text-muted">
      {label}
      <input
        className="mt-1 w-full rounded-xl bg-surface px-3 py-3 font-mono text-sm tabular-nums text-ink"
        value={text}
        onChange={(event) => setText(event.target.value)}
        onBlur={() => {
          const parsed = parseTimecode(text);
          if (parsed == null) setText(formatTimecode(value));
          else onCommit(parsed);
        }}
      />
    </label>
  );
}
