"use client";

import { useRouter } from "next/navigation";
import { useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { POSITIONS, positionLabel } from "@/lib/positions";
import { Avatar } from "./ui";

// Recorte cuadrado centrado a 512px; webp si el navegador lo soporta (Safari antiguo: jpeg).
async function resize(file: File): Promise<Blob> {
  const bmp = await createImageBitmap(file);
  const side = Math.min(bmp.width, bmp.height);
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = 512;
  canvas.getContext("2d")!.drawImage(bmp, (bmp.width - side) / 2, (bmp.height - side) / 2, side, side, 0, 0, 512, 512);
  bmp.close();
  const toBlob = (type: string) => new Promise<Blob | null>((r) => canvas.toBlob(r, type, 0.85));
  const webp = await toBlob("image/webp");
  const blob = webp?.type === "image/webp" ? webp : await toBlob("image/jpeg");
  if (!blob) throw new Error("No se pudo procesar la imagen.");
  return blob;
}

export function ProfileForm(props: {
  mode: "complete" | "edit";
  userId: string;
  username: string;
  name: string;
  positions: string[];
  avatarPath: string | null;
  avatarUrl?: string;
}) {
  const router = useRouter();
  const [name, setName] = useState(props.name);
  // Códigos antiguos (LD, MCD...) → grupo (DFC, MC) para que los chips reflejen la selección.
  const toGroup = (p: string) => ({ LD: "DFC", LI: "DFC", MCD: "MC", MCO: "MC", MP: "MC", ED: "MC", EI: "MC" } as Record<string, string>)[p] ?? p;
  const [positions, setPositions] = useState<string[]>([...new Set(props.positions.map(toGroup))]);
  const [photo, setPhoto] = useState<Blob | null>(null);
  const [preview, setPreview] = useState(props.avatarUrl);
  const [error, setError] = useState("");
  const [pending, setPending] = useState(false);

  async function onFile(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;
    setError("");
    try {
      const blob = await resize(file);
      setPhoto(blob);
      setPreview(URL.createObjectURL(blob));
    } catch {
      setError("No se pudo leer la foto. Prueba con otra.");
    }
  }

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    const n = name.trim();
    if (!n || n.length > 40) return setError("Nombre: 1-40 caracteres.");
    if (!positions.length) return setError("Elige al menos una posición.");
    if (!photo && !props.avatarPath) return setError("La foto es obligatoria.");
    setPending(true);
    setError("");
    const supabase = createClient();
    let path = props.avatarPath;
    if (photo) {
      path = `${props.userId}/avatar.${photo.type === "image/webp" ? "webp" : "jpg"}`;
      const { error } = await supabase.storage.from("avatars").upload(path, photo, { upsert: true, contentType: photo.type });
      if (error) {
        setPending(false);
        return setError(`Error subiendo la foto: ${error.message}`);
      }
    }
    const { error } =
      props.mode === "complete"
        ? await supabase.rpc("complete_profile", { p_username: props.username, p_positions: positions, p_avatar_path: path })
        : await supabase.rpc("update_profile", { p_display_name: n, p_positions: positions, p_avatar_path: path });
    // complete_profile no toca el nombre: si cambió, se actualiza ya como miembro.
    const { error: nameError } =
      !error && props.mode === "complete" && n !== props.name
        ? await supabase.rpc("update_profile", { p_display_name: n, p_positions: positions, p_avatar_path: path })
        : { error: null };
    setPending(false);
    if (error || nameError) return setError((error ?? nameError)!.message);
    router.replace(props.mode === "complete" ? "/" : "/perfil");
    router.refresh();
  }

  const toggle = (p: string) => setPositions((s) => (s.includes(p) ? s.filter((x) => x !== p) : [...s, p]));

  return (
    <form onSubmit={onSubmit} className="flex flex-col gap-5">
      <div className="flex items-center gap-4">
        <Avatar url={preview} name={name || "?"} size={80} />
        <label className="btn-ghost cursor-pointer">
          {preview ? "Cambiar foto" : "Hacer foto"}
          <input type="file" accept="image/*" capture="user" onChange={onFile} className="sr-only" />
        </label>
      </div>
      <div>
        <label htmlFor="name" className="label">Nombre</label>
        <input id="name" value={name} onChange={(e) => setName(e.target.value)} required maxLength={40} className="input" />
      </div>
      <fieldset>
        <legend className="label">Posiciones (mín. 1)</legend>
        <div className="flex flex-wrap gap-2">
          {POSITIONS.map((p) => (
            <button key={p} type="button" className="chip" aria-pressed={positions.includes(p)} onClick={() => toggle(p)}>
              {positionLabel(p)}
            </button>
          ))}
        </div>
      </fieldset>
      {error && <p role="alert" className="text-sm text-danger font-semibold">{error}</p>}
      <button className="btn" disabled={pending}>{pending ? "Guardando…" : "Guardar perfil"}</button>
    </form>
  );
}
