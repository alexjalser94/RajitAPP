import { redirect } from "next/navigation";
import { getSession, signAvatars } from "@/lib/session";
import { LogoutForm } from "../../(app)/logout-form";
import { ProfileForm } from "../../profile-form";
import { ClaimStep } from "./claim-step";

export default async function CompletarPage({ searchParams }: PageProps<"/perfil/completar">) {
  const { supabase, user, player } = await getSession();
  if (!user) redirect("/login");
  if (player?.active && player.profile_completed) redirect("/");
  // Perfiles pendientes de la convocatoria (0060): si falla o no hay, flujo normal.
  const skip = (await searchParams).nuevo === "1";
  const pending = player?.active && !skip
    ? await Promise.resolve(supabase.rpc("pending_players")).then((r) => (r.error ? [] : ((r.data ?? []) as { id: string; display_name: string }[])), () => [])
    : [];
  const others = pending.filter((p) => p.id !== player?.id);

  return (
    <main className="flex flex-col gap-6 p-6">
      <h1>Completa tu perfil</h1>
      {player?.active && others.length ? (
        <ClaimStep motes={[player.username, player.display_name]} pending={others} />
      ) : player?.active ? (
        <ProfileForm
          mode="complete"
          userId={user.id}
          username={player.username}
          name={player.display_name}
          positions={player.positions}
          avatarPath={player.avatar_path}
          avatarUrl={(await signAvatars(supabase, [player.avatar_path]))[player.avatar_path ?? ""]}
        />
      ) : (
        <p className="card text-muted">Tu cuenta no tiene un jugador activo. Usa el enlace de invitación que te dio el admin.</p>
      )}
      <LogoutForm>
        <button className="btn-ghost w-full">Cerrar sesión</button>
      </LogoutForm>
    </main>
  );
}
