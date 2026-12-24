import { requireMember } from "@/lib/session";
import { Inbox, type InboxRow } from "./inbox";

export const metadata = { title: "Notificaciones" };

export default async function NotificacionesPage({ searchParams }: PageProps<"/notificaciones">) {
  const { supabase } = await requireMember();
  const sp = await searchParams;
  const id = typeof sp.id === "string" ? sp.id : null;
  const { data, error } = await supabase.rpc("my_inbox");
  if (error) console.error("my_inbox:", error.message);
  return (
    <>
      <h1>Notificaciones</h1>
      <Inbox initial={(data ?? []) as InboxRow[]} openRef={id} />
    </>
  );
}
