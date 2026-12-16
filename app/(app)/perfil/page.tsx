import { requireMember, signAvatars } from "@/lib/session";
import { signOut } from "../../actions";
import { ProfileForm } from "../../profile-form";
<<<<<<< Updated upstream
=======
import { ThemeToggle } from "../../theme-toggle";
import Link from "next/link";
import { wrappedAvailable } from "@/lib/wrapped-availability";
>>>>>>> Stashed changes

type Trophy = { key: string; label: string; emoji: string; descripcion: string; unlocked_at: string | null };

export default async function PerfilPage() {
  const { supabase, user, player } = await requireMember();
  const [{ data: trophies }, urls, canSeeWrapped] = await Promise.all([
    supabase.rpc("my_trophies", { p_year: new Date().getFullYear() }),
    signAvatars(supabase, [player.avatar_path]),
    wrappedAvailable(supabase),
  ]);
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
      <section aria-labelledby="trofeos-t" className="flex flex-col gap-2">
        <h2 id="trofeos-t">Trofeos</h2>
        <ul className="grid grid-cols-2 gap-2">
          {((trophies ?? []) as Trophy[]).map((t) => (
            <li key={t.key} className={`card flex flex-col gap-1 ${t.unlocked_at ? "" : "opacity-50 grayscale"}`}>
              <span className="text-3xl" aria-hidden="true">{t.unlocked_at ? t.emoji : "🔒"}</span>
              <span className="font-bold">{t.label}</span>
              <span className="text-xs text-muted">{t.descripcion}</span>
              {t.unlocked_at && (
                <span className="text-xs text-accent">
                  {new Date(t.unlocked_at).toLocaleDateString("es-ES", { day: "numeric", month: "short", year: "numeric" })}
                </span>
              )}
            </li>
          ))}
        </ul>
      </section>
<<<<<<< Updated upstream
=======
      <section className="card">
        <h2 className="font-semibold">Wrapped de temporada</h2>
        {canSeeWrapped ? <Link className="btn-ghost mt-2 block text-center" href={`/wrapped/${new Date().getFullYear()}`}>Ver mi Wrapped</Link> : <p className="mt-1 text-sm text-muted">Estará disponible cuando termine la temporada, se jueguen todos los partidos y cierren las votaciones.</p>}
      </section>
      <ThemeToggle />
>>>>>>> Stashed changes
      <form action={signOut}>
        <button className="btn-ghost w-full">Cerrar sesión</button>
      </form>
    </>
  );
}
