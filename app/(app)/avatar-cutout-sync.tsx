"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { createClient } from "@/lib/supabase/client";
import { cutoutAvatar, cutoutPath } from "@/lib/avatar-cutout";

// Fotos ya subidas: recorta una vez la foto propia. La original no se toca.
export function AvatarCutoutSync({ uid, path }: { uid: string; path: string | null }) {
  const router = useRouter();
  useEffect(() => {
    if (!path || path.startsWith(`${uid}/cutout`)) return;
    const key = `rajit:cutout:${path}`;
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
        const file = await supabase.storage.from("avatars").download(path);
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
