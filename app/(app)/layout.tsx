import Link from "next/link";
import { Suspense } from "react";
import { requireMember } from "@/lib/session";
import { Brand, ProfileLink, TabBar } from "../ui";
import { AvatarCutoutSync } from "./avatar-cutout-sync";
import { ThemeToggle } from "../theme-toggle";
import { InstallPrompt } from "./install-button";
import { MusicToggle } from "./music-toggle";
import { OtroDiaPopup } from "./otro-dia-popup";
import { RajadaAlert } from "./rajada-alert";
import { NotifBell } from "./notif-bell";
import { NotifToast } from "./notif-toast";
import { TrophyEnvelope } from "./trophy-envelope";
import { UpdateWatcher } from "./update-watcher";

// La sesión depende de cookies (dinámica): se lee dentro de Suspense para que el layout no bloquee la navegación.
export default function AppLayout({ children }: LayoutProps<"/">) {
  return (
    <>
      <main className="page-in flex flex-1 flex-col gap-4 p-4 pb-28">
        <header className="flex items-center justify-between gap-x-2">
          <Link href="/" aria-label="Ir al inicio" className="mr-auto min-w-0 overflow-hidden"><Brand size={24} /></Link>
          <NotifBell />
          <ThemeToggle compact />
          <MusicToggle />
          <ProfileLink />
        </header>
        {children}
      </main>
      <InstallPrompt />
      <UpdateWatcher />
      <Suspense fallback={null}>
        <MemberTabBar />
      </Suspense>
    </>
  );
}

// Guard de sesión (redirige si no es miembro) + barra de pestañas.
async function MemberTabBar() {
  const { supabase, user, player } = await requireMember();
  const [signups, tickets] = player.is_admin
    ? await Promise.all([
        supabase.from("match_signups").select("match_id", { count: "exact", head: true }).eq("status", "pending"),
        supabase.from("suggestions").select("id", { count: "exact", head: true }).eq("done", false),
      ])
    : [{ count: 0 }, { count: 0 }];
  const count = (signups.count ?? 0) + (tickets.count ?? 0);
  // Solo para el usuario "atrapasueños" (sin tildes ni eñe): vídeo de bienvenida en cada apertura.
  const esAtrapasuenos = player.username.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().startsWith("atrapasue");
  return (
    <>
      <TabBar isAdmin={player.is_admin} pendingSignups={count} />
      <RajadaAlert />
      <NotifToast />
      {esAtrapasuenos && <OtroDiaPopup />}

      <TrophyEnvelope />
      <AvatarCutoutSync uid={user.id} path={player.avatar_path} />
    </>
  );
}
