"use server";

import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export async function signOut(fd?: FormData) {
  const supabase = await createClient();
  // Baja de este dispositivo antes de cerrar sesion (si falla, el traspaso por endpoint lo corrige al siguiente login).
  const endpoint = fd?.get("push_endpoint");
  if (typeof endpoint === "string" && endpoint) {
    const { error } = await supabase.rpc("push_unsubscribe", { p_endpoint: endpoint });
    if (error) console.error("push_unsubscribe:", error.message);
  }
  await supabase.auth.signOut();
  redirect("/login");
}
