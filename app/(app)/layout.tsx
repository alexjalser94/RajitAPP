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
  const { player } = await requireMember();
  return (
    <>
      <TabBar isAdmin={player.is_admin} />
      <RajadaAlert />
    </>
  );
}
