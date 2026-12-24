import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { NotifAdmin, type PushStats } from "./notif-admin";

export const metadata = { title: "Notificaciones · Admin" };

export default async function AdminNotificacionesPage() {
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const [stats, players] = await Promise.all([
    supabase.rpc("admin_push_stats"),
    supabase.from("players").select("id,display_name").eq("active", true).order("display_name"),
  ]);
  if (stats.error) console.error("admin_push_stats:", stats.error.message);
  return (
    <>
      <header>
        <h1>Notificaciones</h1>
        <Link href="/admin" className="text-sm text-muted underline">Volver a Admin</Link>
      </header>
      <NotifAdmin stats={(stats.data ?? null) as PushStats | null} players={(players.data ?? []) as { id: string; display_name: string }[]} />
    </>
  );
}
