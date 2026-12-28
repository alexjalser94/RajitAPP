// El wasm de MediaPipe se sirve desde el propio origen; se copia de node_modules en predev/prebuild (no se commitea).
import { cpSync } from "node:fs";

cpSync(
  new URL("../node_modules/@mediapipe/tasks-vision/wasm/", import.meta.url),
  new URL("../public/mediapipe/wasm/", import.meta.url),
  { recursive: true },
);
