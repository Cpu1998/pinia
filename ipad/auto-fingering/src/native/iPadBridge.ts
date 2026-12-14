declare global {
  interface Window {
    webkit?: { messageHandlers?: { pianoPad?: { postMessage(message: object): void } } };
  }
}

export type PianoInputEvent =
  | { type: "started" | "stopped"; session: number }
  | { type: "error"; session: number; message: string }
  | { type: "level" | "pitch"; session: number; value: number };

export const hasIPadBridge = typeof window !== "undefined" && Boolean(window.webkit?.messageHandlers?.pianoPad);
let microphoneActive = false;

export function setMicrophoneActive(active: boolean) { microphoneActive = active; }
export function isMicrophoneActive() { return microphoneActive; }

export function postToIPad(message: object) {
  window.webkit?.messageHandlers?.pianoPad?.postMessage(message);
}

export function downloadFile(blob: Blob, name: string) {
  if (hasIPadBridge) {
    const reader = new FileReader();
    reader.onload = () => {
      if (typeof reader.result !== "string") return;
      postToIPad({ action: "export", name, data: reader.result.split(",", 2)[1] });
    };
    reader.onerror = () => window.alert("无法读取导出文件");
    reader.readAsDataURL(blob);
    return;
  }
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = name;
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
