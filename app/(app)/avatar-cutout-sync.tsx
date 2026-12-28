"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { createClient } from "@/lib/supabase/client";
import { cutoutAvatar, cutoutPath } from "@/lib/avatar-cutout";

// Fotos ya subidas: recorta una vez la foto propia. La original no se toca.
// Los recortes del modelo anterior (1.1.4) se rehacen desde la original; uno posterior a esta fecha no tiene original fiable.
const V1_UNTIL = 1798449420000;
export function AvatarCutoutSync({ uid, path }: { uid: string; path: string | null }) {
  const router = useRouter();
  useEffect(() => {
    if (!path || path.startsWith(`${uid}/cutout2-`)) return;
    const v1 = path.startsWith(`${uid}/cutout-`);
    if (v1 && Number(path.slice(`${uid}/cutout-`.length).split(".")[0]) > V1_UNTIL) return;
    const key = `rajit:cutout2:${path}`;
    // Se marca antes de empezar: si el móvil mata la pestaña por memoria, no se repite en cada apertura.
    const forget = () => localStorage.removeItem(key);
    try {
      if (localStorage.getItem(key)) return;
      localStorage.setItem(key, "1");
    } catch {
      return; // sin almacenamiento no se puede garantizar el «una sola vez»
    }
    // Cerrar o recargar a medias no es un fallo: se reintenta la próxima vez.
    window.addEventListener("pagehide", forget);
    void (async () => {
      try {
        const supabase = createClient();
        let source = path;
        if (v1) {
          const list = await supabase.storage.from("avatars").list(uid, { sortBy: { column: "updated_at", order: "desc" } });
          if (list.error) throw list.error;
          const original = list.data.find((f) => /^(original|avatar)\./.test(f.name));
          if (!original) return;
          source = `${uid}/${original.name}`;
        }
        const file = await supabase.storage.from("avatars").download(source);
        if (file.error) throw file.error;
        const blob = await cutoutAvatar(file.data);
        if (!blob) return;
        const next = cutoutPath(uid, blob);
        const up = await supabase.storage.from("avatars").upload(next, blob, { upsert: true, contentType: blob.type });
        if (up.error) throw up.error;
        // Se relee justo antes de guardar: el perfil puede haber cambiado mientras se recortaba.
        const me = await supabase.from("players").select("display_name,positions,avatar_path").eq("user_id", uid).single();
        if (me.error) throw me.error;
        if (me.data.avatar_path !== path) return;
        const { error } = await supabase.rpc("update_profile", { p_display_name: me.data.display_name, p_positions: me.data.positions, p_avatar_path: next });
        if (error) throw error;
        router.refresh();
      } catch (e) {
        console.warn("[avatar-cutout]", e);
      } finally {
        window.removeEventListener("pagehide", forget);
      }
    })();
  }, [uid, path, router]);
  return null;
}
