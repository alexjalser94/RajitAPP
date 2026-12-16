import { requireMember, signAvatars } from "@/lib/session";
import { signOut } from "../../actions";
import { ProfileForm } from "../../profile-form";
import { ThemeToggle } from "../../theme-toggle";

export default async function PerfilPage() {
  const { supabase, user, player } = await requireMember();
  const urls = await signAvatars(supabase, [player.avatar_path]);
  return (
    <>
      <h1>Mi perfil</h1>
      <p className="text-sm text-muted">Usuario: @{player.username}</p>
      <ProfileForm
        mode="edit"
        userId={user.id}
        username={player.username}
        name={player.display_name}
        positions={player.positions}
        avatarPath={player.avatar_path}
        avatarUrl={urls[player.avatar_path ?? ""]}
      />
      <ThemeToggle />
      <form action={signOut}>
        <button className="btn-ghost w-full">Cerrar sesión</button>
      </form>
    </>
  );
}
