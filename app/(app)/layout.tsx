import { Suspense } from "react";
import { requireMember } from "@/lib/session";
import { Brand, TabBar } from "../ui";
import { ThemeToggle } from "../theme-toggle";
import { RajadaAlert } from "./rajada-alert";

// El layout es estático: la sesión (cookies) se lee dentro de Suspense para no bloquear la navegación.
export default function AppLayout({ children }: LayoutProps<"/">) {
  return (
    <>
      <main className="page-in flex flex-1 flex-col gap-4 p-4 pb-24">
        <header className="flex items-center justify-between">
          <Brand size={24} />
          <ThemeToggle compact />
        </header>
        {children}
      </main>
      <Suspense fallback={null}>
        <MemberTabBar />
      </Suspense>
    </>
  );
}

// Guard de sesión (redirige si no es miembro) + barra de pestañas.
async function MemberTabBar() {
  const { supabase, player } = await requireMember();
  const { count } = player.is_admin
    ? await supabase.from("match_signups").select("match_id", { count: "exact", head: true }).eq("status", "pending")
    : { count: 0 };
  return (
    <>
      <TabBar isAdmin={player.is_admin} pendingSignups={count ?? 0} />
      <RajadaAlert />
    </>
  );
}
