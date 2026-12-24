import Link from "next/link";
import { requireMember } from "@/lib/session";
import { PushSettings } from "./push-settings";

export const metadata = { title: "Notificaciones" };

export default async function PerfilNotificacionesPage() {
  const { supabase } = await requireMember();
  const { data, error } = await supabase.rpc("my_notification_prefs");
  if (error) console.error("my_notification_prefs:", error.message);
  const prefs = (data ?? { push_off: [], quiet: true }) as { push_off: string[]; quiet: boolean };
  return (
    <>
      <header>
        <h1>Notificaciones</h1>
        <Link href="/notificaciones" className="text-sm text-muted underline">Ver mi bandeja</Link>
      </header>
      <PushSettings pushOff={prefs.push_off} quiet={prefs.quiet} />
    </>
  );
}
