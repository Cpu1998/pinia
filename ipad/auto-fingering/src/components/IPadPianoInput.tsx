import { useEffect, useRef, useState } from "react";
import { hasIPadBridge, postToIPad, setMicrophoneActive, type PianoInputEvent } from "../native/iPadBridge";
import { midiToPitchLabel } from "../solver/keyboard";

interface Props {
  score: object | null;
  canListen: boolean;
  waiting: boolean;
  stopped: boolean;
  expected: readonly number[] | undefined;
  onArm(): boolean;
  onPitch(midi: number): void;
}

export function IPadPianoInput({ score, canListen, waiting, stopped, expected, onArm, onPitch }: Props) {
  const [state, setState] = useState<"off" | "starting" | "listening">("off");
  const [level, setLevel] = useState(0);
  const [lastPitch, setLastPitch] = useState<number | null>(null);
  const [error, setError] = useState("");
  const nextSession = useRef(0);
  const activeSession = useRef<number | null>(null);
  const handlePitch = useRef(onPitch);
  handlePitch.current = onPitch;

  const clearInput = () => {
    activeSession.current = null;
    setMicrophoneActive(false);
    setState("off");
    setLevel(0);
    setLastPitch(null);
  };
  const stop = () => {
    const session = activeSession.current;
    if (session === null) return;
    clearInput();
    postToIPad({ action: "stop", session });
  };

  useEffect(() => {
    if (!hasIPadBridge) return;
    const receive = (event: Event) => {
      const input = (event as CustomEvent<PianoInputEvent>).detail;
      if (input.session !== activeSession.current) return;
      switch (input.type) {
        case "started": setState("listening"); break;
        case "stopped": clearInput(); break;
        case "error": clearInput(); setError(input.message); break;
        case "level": setLevel(input.value); break;
        case "pitch":
          setLastPitch(input.value);
          handlePitch.current(input.value);
          break;
      }
    };
    window.addEventListener("pianopad:input", receive);
    return () => {
      window.removeEventListener("pianopad:input", receive);
      const session = activeSession.current;
      if (session !== null) postToIPad({ action: "stop", session });
      setMicrophoneActive(false);
    };
  }, []);

  useEffect(() => { stop(); setError(""); }, [score]);
  useEffect(() => {
    if (!canListen || !waiting || stopped) stop();
  }, [canListen, waiting, stopped]);

  if (!hasIPadBridge || !score) return null;
  const start = () => {
    if (!onArm()) return;
    const session = ++nextSession.current;
    activeSession.current = session;
    setError("");
    setMicrophoneActive(true);
    setState("starting");
    postToIPad({ action: "start", session });
  };

  return (
    <div className="flex shrink-0 flex-wrap items-center gap-x-3 gap-y-1 border-y border-slate-200 bg-white px-4 py-1 text-sm text-slate-700">
      <button type="button" onClick={state === "off" ? start : stop}
        disabled={!canListen && state === "off"} aria-pressed={state !== "off"}
        className="min-h-11 rounded-lg bg-teal-800 px-3 font-semibold text-white disabled:opacity-50">
        {state === "off" ? "真琴跟弹" : "停止真琴"}
      </button>
      <span role="status">
        {error || (state === "starting" ? "正在开启麦克风…" : state === "listening"
          ? expected && expected.length > 1 ? "正在监听 · 请依次弹出这一步的各个音" : "正在监听 · 请单独弹一个琴键"
          : canListen ? "使用 iPad 麦克风逐音跟弹" : "返回自由练琴后可开启真琴跟弹")}
      </span>
      {state === "listening" && (
        <>
          <meter aria-label="麦克风输入音量" min={0} max={1}
            value={Math.min(1, Math.max(0, (20 * Math.log10(level) + 75) / 60))} />
          {lastPitch !== null && <span>最近识别 {midiToPitchLabel(lastPitch)}</span>}
        </>
      )}
    </div>
  );
}
