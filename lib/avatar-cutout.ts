// Recorte de la cabeza (con algo de hombros) sin fondo, todo en el navegador (MediaPipe desde public/mediapipe).
import type { FaceDetector as Detector, ImageSegmenter as Segmenter } from "@mediapipe/tasks-vision";

const OUT = 512;
const TIMEOUT_MS = 90_000; // el modelo pesa 16 MB
const BASE = "/mediapipe";

/** Cuadrado de recorte a partir de la caja de la cara: sitio arriba para el pelo y abajo para los hombros. */
export function headCrop(face: { originX: number; originY: number; width: number; height: number }) {
  const h = Math.max(face.width, face.height);
  const side = h * 2.6;
  return { x: face.originX + face.width / 2 - side / 2, y: face.originY - h * 0.7, side };
}

async function process(file: Blob): Promise<Blob | null> {
  const { FilesetResolver, FaceDetector, ImageSegmenter } = await import("@mediapipe/tasks-vision");
  const vision = await FilesetResolver.forVisionTasks(`${BASE}/wasm`);
  const bmp = await createImageBitmap(file);
  let detector: Detector | undefined;
  let segmenter: Segmenter | undefined;
  try {
    detector = await FaceDetector.createFromOptions(vision, {
      baseOptions: { modelAssetPath: `${BASE}/blaze_face_short_range.tflite` },
      runningMode: "IMAGE",
    });
    const face = detector
      .detect(bmp)
      .detections.map((d) => d.boundingBox)
      .filter((b) => !!b)
      .sort((a, b) => b.width * b.height - a.width * a.height)[0];
    if (!face) return null;

    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = OUT;
    const ctx = canvas.getContext("2d", { willReadFrequently: true })!;
    const { x, y, side } = headCrop(face);
    const k = OUT / side;
    ctx.drawImage(bmp, -x * k, -y * k, bmp.width * k, bmp.height * k);

    segmenter = await ImageSegmenter.createFromOptions(vision, {
      baseOptions: { modelAssetPath: `${BASE}/selfie_multiclass_256x256.tflite` },
      runningMode: "IMAGE",
      outputConfidenceMasks: true,
      outputCategoryMask: false,
    });
    const img = ctx.getImageData(0, 0, OUT, OUT);
    const result = segmenter.segment(canvas);
    try {
      const mask = result.confidenceMasks?.[0]; // clase 0 = fondo
      if (!mask || mask.width !== OUT || mask.height !== OUT) return null;
      const background = mask.getAsFloat32Array();
      // Borde más limpio: por debajo de 0,2 es fondo y por encima de 0,8 es persona.
      for (let i = 0; i < background.length; i++) img.data[i * 4 + 3] *= Math.min(1, Math.max(0, (1 - background[i] - 0.2) / 0.6));
    } finally {
      result.close();
    }
    ctx.putImageData(img, 0, 0);

    const toBlob = (type: string) => new Promise<Blob | null>((r) => canvas.toBlob(r, type, 0.9));
    const webp = await toBlob("image/webp");
    // Sin webp (Safari): PNG, nunca jpeg (perdería la transparencia).
    const out = webp?.type === "image/webp" ? webp : await toBlob("image/png");
    return out && out.size < 2 * 1024 * 1024 ? out : null;
  } finally {
    detector?.close();
    segmenter?.close();
    bmp.close();
  }
}

/** Blob 512x512 con alfa, o null si no hay cara, falla o tarda demasiado. */
export async function cutoutAvatar(file: Blob): Promise<Blob | null> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  try {
    return await Promise.race([
      process(file),
      new Promise<never>((_, reject) => (timer = setTimeout(() => reject(new Error("timeout")), TIMEOUT_MS))),
    ]);
  } catch (e) {
    console.warn("[avatar-cutout]", e);
    return null;
  } finally {
    clearTimeout(timer);
  }
}

// Nombre nuevo en cada recorte: así nunca pisa una foto guardada a la vez desde otro sitio.
export const cutoutPath = (uid: string, blob: Blob) => `${uid}/cutout2-${Date.now()}.${blob.type === "image/webp" ? "webp" : "png"}`;
