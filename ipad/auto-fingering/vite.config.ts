import { readFileSync } from "node:fs";
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";

export default defineConfig({
  plugins: [react(), tailwindcss(), {
    name: "pianopad-resources",
    apply: "build",
    generateBundle() {
      for (const name of ["LICENSE", "NOTICE"]) {
        const source = readFileSync(new URL(name, import.meta.url));
        this.emitFile({ type: "asset", fileName: name, source });
      }
      for (let midi = 60; midi <= 83; midi++) {
        const name = `piano_${midi}.wav`;
        const source = readFileSync(new URL(`../../app/src/main/res/raw/${name}`, import.meta.url));
        this.emitFile({ type: "asset", fileName: `piano/${name}`, source });
      }
    },
  }],
  worker: { format: "es" },
  build: { outDir: "../build/Studio", emptyOutDir: true, target: "safari18" },
});
