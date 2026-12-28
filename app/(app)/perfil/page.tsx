import { requireMember, signAvatars } from "@/lib/session";
import { LogoutForm } from "../logout-form";
import { ProfileForm } from "../../profile-form";
import Link from "next/link";
import { Suspense } from "react";
import { MyComments } from "./my-comments";
import { ActionForm } from "../../ui";
import { changePassword, sendSuggestion } from "./actions";
import { wrappedAvailable } from "@/lib/wrapped-availability";
import { TrophyPages, type ProfileTrophy } from "./trophy-pages";
import { MarketCard, marketValues } from "@/lib/market";
import { APP_VERSION } from "@/lib/changelog";
import { ChangelogButton } from "./changelog-button";
import { XpBar } from "../xp-bar";
import Loading from "../loading";

export default async function PerfilPage() {
  const { supabase, user, player } = await requireMember();
  const [urls, canSeeWrapped, market] = await Promise.all([
    signAvatars(supabase, [player.avatar_path]),
    wrappedAvailable(supabase),
    marketValues(supabase),
  ]);
  return (
    <>
      <header className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <h1>Mi perfil</h1>
          <p className="text-sm text-muted">Usuario: @{player.username}</p>
        </div>
        <LogoutForm className="shrink-0">
          <button
            type="submit"
            aria-label="Cerrar sesión"
            className="inline-flex min-h-10 items-center gap-1.5 rounded-full border border-line px-3 text-sm font-semibold text-muted transition-colors hover:text-ink focus-visible:outline-2"
          >
            <svg aria-hidden viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" width={18} height={18}>
              <path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9" />
            </svg>
            Salir
          </button>
        </LogoutForm>
      </header>
      <ProfileForm
        mode="edit"
        userId={user.id}
        username={player.username}
        name={player.display_name}
        positions={player.positions}
        avatarPath={player.avatar_path}
        avatarUrl={urls[player.avatar_path ?? ""]}
      />
      <Suspense fallback={null}>
        <XpBar supabase={supabase} playerId={player.id} link />
      </Suspense>
      <MarketCard supabase={supabase} playerId={player.id} mv={market[player.id]} info />
      <Suspense fallback={<Loading />}>
        <Trofeos supabase={supabase} />
      </Suspense>
      <Suspense fallback={null}>
        <MyComments />
      </Suspense>
      <Link className="btn-ghost w-full" href={`/jugadores/${player.id}`}>Lo que dicen de ti</Link>
      <Link className="btn-ghost w-full" href="/perfil/cartas">Mis cartas</Link>
      <Link className="btn-ghost w-full" href="/perfil/notificaciones">🔔 Notificaciones</Link>
      <section className="card">
        <h2 className="font-semibold">Wrapped de temporada</h2>
        {canSeeWrapped ? <Link className="btn-ghost mt-2 block text-center" href={`/wrapped/${new Date().getFullYear()}`}>Ver mi Wrapped</Link> : <p className="mt-1 text-sm text-muted">Estará disponible cuando termine la temporada, se jueguen todos los partidos y cierren las votaciones.</p>}
      </section>
      <section className="card">
        <h2 className="mb-2 font-semibold">Cambiar contraseña</h2>
        <ActionForm reset action={changePassword} className="flex flex-col gap-2">
          <input name="password" type="password" minLength={8} required aria-label="Nueva contraseña" placeholder="Nueva contraseña" autoComplete="new-password" className="input" />
          <input name="password2" type="password" minLength={8} required aria-label="Repite la nueva contraseña" placeholder="Repite la contraseña" autoComplete="new-password" className="input" />
          <button className="btn-ghost">Guardar</button>
        </ActionForm>
      </section>
      <section className="card">
        <h2 className="mb-2 font-semibold">Buzón de rajadas de la app</h2>
        <ActionForm reset action={sendSuggestion} className="flex flex-col gap-2">
          <textarea name="body" required maxLength={1000} rows={4} aria-label="Tu sugerencia" placeholder="¿Qué mejorarías de la app?" className="input py-3" />
          <button className="btn-ghost">Enviar a los administradores</button>
        </ActionForm>
      </section>
      <div className="flex items-center justify-center gap-2 pb-2 text-xs text-muted">
        RajitAPP v{APP_VERSION}
        <ChangelogButton />
      </div>
    </>
  );
}

// my_trophies recalcula y es la consulta más lenta del perfil: no retiene el resto.
async function Trofeos({ supabase }: Pick<Awaited<ReturnType<typeof requireMember>>, "supabase">) {
  const { data, error } = await supabase.rpc("my_trophies", { p_year: new Date().getFullYear() });
  if (error) {
    console.error("my_trophies:", error.code, error.message);
    return <p className="card text-sm text-muted" role="alert">No se han podido cargar los trofeos. Vuelve a entrar en un momento.</p>;
  }
  return <TrophyPages trophies={(data ?? []) as ProfileTrophy[]} />;
}
