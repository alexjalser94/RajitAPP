"use client";

import { useRouter } from "next/navigation";
import { useRef, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { cutoutAvatar, cutoutPath } from "@/lib/avatar-cutout";
import { POSITIONS, normalizePositions, positionLabel, setFavorite, togglePosition, type PosResult } from "@/lib/positions";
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
  const name = props.name; // el mote (usuario) no se edita; la RPC ignora p_display_name
  // 1-3 posiciones; la primera es la favorita (códigos antiguos agrupados).
  const [positions, setPositions] = useState(() => normalizePositions(props.positions));
  const [posMsg, setPosMsg] = useState("");
  const apply = (r: PosResult) => {
    setPositions(r.positions);
    setPosMsg(r.error ?? "");
  };
  // Mantener pulsado ~500 ms = favorita; el clic que sigue al pulsado largo se ignora.
  const hold = useRef<{ t?: ReturnType<typeof setTimeout>; long: boolean }>({ long: false });
  const press = (p: string) => {
    hold.current.long = false;
    hold.current.t = setTimeout(() => {
      hold.current.long = true;
      apply(setFavorite(positions, p));
      navigator.vibrate?.(20);
    }, 500);
  };
  const release = () => clearTimeout(hold.current.t);
  const [photoMenu, setPhotoMenu] = useState(false);
  const [photo, setPhoto] = useState<Blob | null>(null);
  const [preview, setPreview] = useState(props.avatarUrl);
  const [processing, setProcessing] = useState(false);
  const [notice, setNotice] = useState("");
  const original = useRef<Blob | null>(null); // solo si la foto elegida se ha recortado
  const [error, setError] = useState("");
  const [pending, setPending] = useState(false);

  async function onFile(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;
    setError("");
    setNotice("");
    setProcessing(true);
    try {
      const cutout = await cutoutAvatar(file);
      const resized = await resize(file);
      const blob = cutout ?? resized;
      original.current = cutout ? resized : null;
      setPhoto(blob);
      setPreview(URL.createObjectURL(blob));
      if (!cutout) setNotice("No se pudo quitar el fondo; se usará la foto tal cual.");
    } catch {
      setError("No se pudo leer la foto. Prueba con otra.");
    } finally {
      setProcessing(false);
    }
  }

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    const n = name.trim();
    if (!n || n.length > 40) return setError("Mote: 1-40 caracteres.");
    if (!positions.length) return setError("Elige al menos una posición.");
    if (!photo && !props.avatarPath) return setError("La foto es obligatoria.");
    setPending(true);
    setError("");
    const supabase = createClient();
    let path = props.avatarPath;
    if (photo) {
      const plain = original.current ?? photo;
      // Con recorte, la original va como original.*: nunca es la foto de perfil y solo la lee su dueño (0174).
      path = `${props.userId}/${original.current ? "original" : "avatar"}.${plain.type === "image/webp" ? "webp" : "jpg"}`;
      let { error } = await supabase.storage.from("avatars").upload(path, plain, { upsert: true, contentType: plain.type });
      if (!error && original.current) {
        path = cutoutPath(props.userId, photo);
        ({ error } = await supabase.storage.from("avatars").upload(path, photo, { upsert: true, contentType: photo.type }));
      }
      if (error) {
        setPending(false);
        return setError("No se pudo subir la foto. Prueba con otra o inténtalo de nuevo.");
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
      return setError(e.code === "23505" ? "Ese nombre de usuario ya existe." : "No se pudo guardar el perfil. Inténtalo de nuevo.");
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
      disabled={pending || processing}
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
        <div className="relative shrink-0" onKeyDown={(e) => e.key === "Escape" && setPhotoMenu(false)}>
          <button type="button" className="relative block size-24 rounded-full focus-visible:shadow-[var(--me-focus)]" aria-label="Cambiar foto" aria-haspopup="menu" aria-expanded={photoMenu} disabled={processing} title="Cambiar foto" onClick={() => setPhotoMenu((v) => !v)}>
            <Avatar url={preview} name={name || "?"} size={96} />
            <span aria-hidden="true" className="absolute bottom-0 right-0 flex size-8 items-center justify-center rounded-full border border-line bg-[var(--me-brand)] text-[var(--me-on-brand)]">
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M14.5 4h-5L8 6H5a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-3z" />
                <circle cx="12" cy="13" r="3.5" />
              </svg>
            </span>
          </button>
          {photoMenu && (
            <>
              <button type="button" aria-label="Cerrar menú" tabIndex={-1} className="fixed inset-0 z-10 cursor-default" onClick={() => setPhotoMenu(false)} />
              <div role="menu" className="card absolute left-0 top-full z-20 mt-2 flex w-56 flex-col gap-1 !p-2 shadow-lg">
                <label role="menuitem" className="flex min-h-11 cursor-pointer items-center gap-2 rounded-[var(--me-radius-sm)] px-3 font-semibold focus-within:shadow-[var(--me-focus)]">
                  🖼️ Elegir de la galería
                  <input type="file" accept="image/*" onChange={(e) => { setPhotoMenu(false); void onFile(e); }} className="sr-only" />
                </label>
                <label role="menuitem" className="flex min-h-11 cursor-pointer items-center gap-2 rounded-[var(--me-radius-sm)] px-3 font-semibold focus-within:shadow-[var(--me-focus)]">
                  📷 Hacer una foto
                  <input type="file" accept="image/*" capture="user" onChange={(e) => { setPhotoMenu(false); void onFile(e); }} className="sr-only" />
                </label>
              </div>
            </>
          )}
        </div>
        <div className="flex min-w-0 flex-1 flex-col gap-3">
          <div className="flex items-center gap-2">
            <div className="min-w-0 flex-1">
              <p className="label">Mote</p>
              <p className="break-words text-lg font-semibold">{name}</p>
              <p className="text-xs text-muted">Es tu usuario; no se puede cambiar.</p>
            </div>
            {!complete && save}
          </div>
        </div>
      </div>
      <fieldset>
        <legend className="label">Posiciones</legend>
        <p className="mb-1.5 text-xs text-muted">Toca para añadir otras posiciones · mantén pulsado para tu favorita (máx. 3)</p>
        <div className="grid grid-cols-[repeat(auto-fit,minmax(8.5rem,1fr))] gap-1.5">
          {POSITIONS.map((p) => {
            const on = positions.includes(p);
            const fav = positions[0] === p;
            return (
              <div key={p} className="flex min-w-0 items-stretch gap-1">
                <button
                  type="button"
                  className="chip !min-h-11 min-w-0 flex-1 select-none justify-center text-center !px-1 !text-[13px] [-webkit-touch-callout:none] [touch-action:manipulation]"
                  aria-pressed={on}
                  aria-label={`${positionLabel(p)}${fav ? " (favorita)" : ""}`}
                  onPointerDown={() => press(p)}
                  onPointerUp={release}
                  onPointerLeave={release}
                  onPointerCancel={release}
                  onContextMenu={(e) => e.preventDefault()}
                  onClick={() => (hold.current.long ? (hold.current.long = false) : apply(togglePosition(positions, p)))}
                >
                  <span className="break-words">{fav && "⭐ "}{positionLabel(p)}</span>
                </button>
                {on && !fav && (
                  <button type="button" className="min-h-11 min-w-11 shrink-0 rounded-full border border-line text-base" aria-label={`Hacer ${positionLabel(p)} tu favorita`} title="Hacer favorita"
                    onClick={() => apply(setFavorite(positions, p))}>☆</button>
                )}
              </div>
            );
          })}
        </div>
        {positions[0] && <p className="mt-1.5 text-xs text-muted">⭐ Favorita: {positionLabel(positions[0])}</p>}
        {posMsg && <p role="status" className="mt-1 text-xs text-danger font-semibold">{posMsg}</p>}
      </fieldset>
      {(processing || notice) && <p role="status" className="text-sm text-muted">{processing ? "Procesando la foto…" : notice}</p>}
      {error && <p role="alert" className="text-sm text-danger font-semibold">{error}</p>}
      {complete && save}
    </form>
  );
}
