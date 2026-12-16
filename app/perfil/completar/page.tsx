import { redirect } from "next/navigation";
import { getSession, signAvatars } from "@/lib/session";
import { signOut } from "../../actions";
import { ProfileForm } from "../../profile-form";

export default async function CompletarPage() {
  const { supabase, user, player } = await getSession();
  if (!user) redirect("/login");
  if (player?.active && player.profile_completed) redirect("/");

  return (
    <main className="flex flex-col gap-6 p-6">
      <h1>Completa tu perfil</h1>
      {player?.active ? (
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
      <form action={signOut}>
        <button className="btn-ghost w-full">Cerrar sesión</button>
      </form>
    </main>
  );
}
