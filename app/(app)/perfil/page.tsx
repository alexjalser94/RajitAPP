import { requireMember, signAvatars } from "@/lib/session";
import { signOut } from "../../actions";
import { ProfileForm } from "../../profile-form";
import Link from "next/link";
import { Suspense } from "react";
import { MyComments } from "./my-comments";
import { ActionForm } from "../../ui";
import { changePassword, sendSuggestion } from "./actions";
import { wrappedAvailable } from "@/lib/wrapped-availability";
import { TROPHY_ANIM, TrophyIcon } from "@/lib/trophies";
import { TrophyCard } from "./trophy-card";

type Trophy = { key: string; label: string; emoji: string; unlocked_at: string | null };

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
              <TrophyCard label={t.label} anim={t.unlocked_at ? TROPHY_ANIM[t.key] ?? "boing" : "shake"}>
                {t.unlocked_at ? <TrophyIcon k={t.key} emoji={t.emoji} /> : "🔒"}
              </TrophyCard>
              <span className="font-bold">{t.label}</span>
              {t.unlocked_at && (
                <span className="text-xs text-accent">
                  {new Date(t.unlocked_at).toLocaleDateString("es-ES", { day: "numeric", month: "short", year: "numeric" })}
                </span>
              )}
            </li>
          ))}
        </ul>
      </section>
      <Suspense fallback={null}>
        <MyComments />
      </Suspense>
      <Link className="btn-ghost w-full" href={`/jugadores/${player.id}`}>Lo que dicen de ti</Link>
      <section className="card">
        <h2 className="font-semibold">Wrapped de temporada</h2>
        {canSeeWrapped ? <Link className="btn-ghost mt-2 block text-center" href={`/wrapped/${new Date().getFullYear()}`}>Ver mi Wrapped</Link> : <p className="mt-1 text-sm text-muted">Estará disponible cuando termine la temporada, se jueguen todos los partidos y cierren las votaciones.</p>}
      </section>
      <section className="card">
        <h2 className="mb-2 font-semibold">Cambiar contraseña</h2>
        <ActionForm action={changePassword} className="flex flex-col gap-2">
          <input name="password" type="password" minLength={8} required aria-label="Nueva contraseña" placeholder="Nueva contraseña" autoComplete="new-password" className="input" />
          <input name="password2" type="password" minLength={8} required aria-label="Repite la nueva contraseña" placeholder="Repite la contraseña" autoComplete="new-password" className="input" />
          <button className="btn-ghost">Guardar</button>
        </ActionForm>
      </section>
      <section className="card">
        <h2 className="mb-2 font-semibold">Buzón de mejoras y sugerencias</h2>
        <ActionForm action={sendSuggestion} className="flex flex-col gap-2">
          <textarea name="body" required maxLength={1000} rows={4} aria-label="Tu sugerencia" placeholder="¿Qué mejorarías de la app?" className="input py-3" />
          <button className="btn-ghost">Enviar a los administradores</button>
        </ActionForm>
      </section>
      <details className="card">
        <summary className="cursor-pointer font-semibold">Privacidad de tus votos</summary>
        <p className="mt-2 text-sm text-muted">Tus notas, chapas y comentarios son anónimos. Para el trofeo Chupapollas la app cuenta internamente cuántos 10 das a cada compañero (hasta 3), sin partido, fecha ni comentario. Nadie puede verlo en la app, tampoco los administradores. El voto no se puede cambiar después.</p>
        <p className="mt-2 text-sm text-muted">Ese recuento empezó a contar con la actualización de diciembre de 2026; los votos anteriores no cuentan. Quien gestiona técnicamente la base de datos podría consultarlo directamente en el servidor.</p>
      </details>
      <form action={signOut}>
        <button className="btn-ghost w-full">Cerrar sesión</button>
      </form>
    </>
  );
}
