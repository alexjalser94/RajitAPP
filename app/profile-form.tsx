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
  // Una sola favorita: si tenía varias, la primera.
  const [position, setPosition] = useState(props.positions[0] ? toGroup(props.positions[0]) : "");
  const positions = position ? [position] : [];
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
    if (!positions.length) return setError("Elige tu posición favorita.");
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
    if (error || nameError) {
      const e = (error ?? nameError)!;
      return setError(e.code === "23505" ? "Ese nombre de usuario ya existe." : e.message);
    }
    router.replace(props.mode === "complete" ? "/" : "/perfil");
    router.refresh();
  }

  const complete = props.mode === "complete";
  const floppy = (
    <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2z" />
      <path d="M17 21v-8H7v8" />
      <path d="M7 3v5h8" />
    </svg>
  );
  const save = (
    <button
      className={`btn shrink-0 ${complete ? "w-full" : "!px-0 w-11"}`}
      disabled={pending}
      aria-busy={pending}
      aria-label="Guardar perfil"
      title="Guardar perfil"
    >
      {floppy}
      {complete && (pending ? "Guardando…" : "Guardar")}
    </button>
  );

  return (
    <form onSubmit={onSubmit} className={`flex flex-col gap-4 ${complete ? "" : "card"}`}>
      <div className="flex items-start gap-3">
        <label className="relative block size-24 shrink-0 cursor-pointer rounded-full focus-within:shadow-[var(--me-focus)]" aria-label="Cambiar foto" title="Cambiar foto">
          <Avatar url={preview} name={name || "?"} size={96} />
          <span aria-hidden="true" className="absolute bottom-0 right-0 flex size-8 items-center justify-center rounded-full border border-line bg-[var(--me-brand)] text-[var(--me-on-brand)]">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="M14.5 4h-5L8 6H5a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-3z" />
              <circle cx="12" cy="13" r="3.5" />
            </svg>
          </span>
          <input type="file" accept="image/*" onChange={onFile} className="sr-only" />
        </label>
        <div className="flex min-w-0 flex-1 flex-col gap-3">
          <div className="flex flex-wrap items-end gap-2">
            <div className="min-w-[7rem] flex-1">
              <label htmlFor="name" className="label">Nombre</label>
              <input id="name" value={name} onChange={(e) => setName(e.target.value)} required maxLength={40} className="input" />
            </div>
            {!complete && save}
          </div>
        </div>
      </div>
      <fieldset>
        <legend className="label">Posición favorita</legend>
        <p className="mb-1.5 text-xs text-muted">La que más sueles jugar</p>
        <div className="grid grid-cols-[repeat(auto-fit,minmax(4.5rem,1fr))] gap-1.5">
          {POSITIONS.map((p) => (
            <button key={p} type="button" className="chip !min-h-10 justify-center text-center !px-1 !text-[13px]" aria-pressed={position === p} onClick={() => setPosition(p)}>
              {positionLabel(p)}
            </button>
          ))}
        </div>
      </fieldset>
      {error && <p role="alert" className="text-sm text-danger font-semibold">{error}</p>}
      {complete && save}
    </form>
  );
}
