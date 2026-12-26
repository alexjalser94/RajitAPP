import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { GALA_STATUS, SPEECH_MAX, awardDef, type AwardItem, type MuseumSeason, type SeasonBalance } from "@/lib/museum";
import { fmtEur } from "@/lib/market";
import { ActionForm } from "../../../ui";
import { AwardCard, avatarPaths } from "../award-card";
import { galaAction, hideSpeech, publishWithoutGala, saveSpeech, scheduleGala } from "../actions";

// Palmarés de una temporada (season_awards): fama, vergüenza, selecciones y votados. Sin posiciones en las selecciones.
export default async function MuseoSeasonPage({ params }: { params: Promise<{ season: string }> }) {
  const { season: raw } = await params;
  const season = Number(raw);
  if (!Number.isInteger(season)) notFound();
  const { supabase, player } = await requireMember();
  const [{ data: seasons }, { data }, { data: bal, error }] = await Promise.all([
    supabase.rpc("museum_seasons"),
    supabase.rpc("season_awards", { p_season: season }),
    supabase.rpc("season_balance", { p_season: season }),
  ]);
  if (error) console.error("season_balance", error.message);
  const balance = (bal ?? []) as SeasonBalance;
  const signed = (v: number) => `${v > 0 ? "+" : ""}${fmtEur(v)}`;
  const info = ((seasons ?? []) as MuseumSeason[]).find((s) => s.season_id === season);
  if (!info?.certified) notFound();
  const items = (data ?? []) as AwardItem[];
  const urls = await signAvatars(supabase, avatarPaths(items));
  const groups = [
    { title: "Salón de la Fama", list: items.filter((i) => !i.shame && i.source === "auto" && i.key !== "los_7_magnificos") },
    { title: "Salón de la Vergüenza", list: items.filter((i) => i.shame && i.source === "auto" && i.key !== "los_7_jinetes") },
    { title: "Selecciones", list: items.filter((i) => i.key === "los_7_magnificos" || i.key === "los_7_jinetes") },
    { title: "Premios del vestuario", list: items.filter((i) => i.source === "vote") },
  ];
  const status = info.gala_status;
  return (
    <>
      <Link href="/museo" className="inline-flex min-h-11 items-center text-sm text-muted">← Museo</Link>
      <h1>Temporada {info.label}</h1>
      {status && <p className="text-sm text-muted">{GALA_STATUS[status]}</p>}
      <Link href={`/museo/${season}/momentos`} className="btn-ghost w-full">📖 Momentos inolvidables</Link>
      {!info.published && (
        <p className="card text-sm text-muted">Los ganadores se desvelan en la gala. Con poca gente elegible los podios se encogen y algún premio puede quedar desierto.</p>
      )}

      {player.is_admin && !info.published && (
        <section className="card space-y-2">
          <h2 className="font-semibold">Admin</h2>
          {(!status || status === "scheduled" || status === "voting") && (
            <ActionForm action={scheduleGala.bind(null, season)} className="flex items-end gap-2">
              <label className="flex-1 text-sm">Días de votación
                <input name="days" type="number" min={1} max={30} defaultValue={7} className="input w-full" />
              </label>
              <button className="btn">{status ? "Reprogramar" : "Abrir votación"}</button>
            </ActionForm>
          )}
          {status === "counting" && (
            <ActionForm action={galaAction.bind(null, season, "close_votes")}><button className="btn w-full">Cerrar votación y contar</button></ActionForm>
          )}
          {!status && (
            <ActionForm action={publishWithoutGala.bind(null, season)}><button className="btn-ghost w-full">Publicar sin gala (sin premios votados)</button></ActionForm>
          )}
          {(status === "ready" || status === "live") && <Link href="/museo/gala" className="btn w-full">Ir al modo presentador</Link>}
        </section>
      )}

      {balance.length > 0 && (
        <section className="card space-y-2" data-testid="gala-balance">
          <h2 className="font-semibold">Balance de la gala</h2>
          <p className="text-xs text-muted">Cambia el valor final de esta temporada; la siguiente empieza en 100 €.</p>
          <ul className="text-sm">
            {balance.map((b) => (
              <li key={b.player_id} className="border-b border-line py-1.5 last:border-0">
                <span className="flex flex-wrap items-center justify-between gap-x-2">
                  <span className="font-semibold">{b.display_name}</span>
                  <span className="font-mono">{fmtEur(b.before)} → {fmtEur(b.after)}</span>
                </span>
                <span className="block text-xs text-muted">
                  {b.awards.map((a) => `${awardDef(a.key).label} ${signed(a.delta)}`).join(" · ")}
                  {b.floor !== 0 && ` · Ajuste por el mínimo de 0 € ${signed(b.floor)}`}
                </span>
              </li>
            ))}
          </ul>
        </section>
      )}

      {groups.map((g) => g.list.length > 0 && (
        <section key={g.title} className="space-y-2">
          <h2 className="font-semibold">{g.title}</h2>
          {g.list.map((item) => {
            const mine = item.revealed && item.winners?.some((w) => w.player_id === player.id);
            return (
              <AwardCard key={item.key} item={item} urls={urls}>
                {mine && (
                  <ActionForm action={saveSpeech.bind(null, season, item.key)} className="space-y-2">
                    <textarea name="body" maxLength={SPEECH_MAX} rows={3} className="input w-full" placeholder="Escribir discurso (vacío = borrar)"
                      defaultValue={item.speeches?.find((s) => s.player_id === player.id)?.body ?? ""} />
                    <button className="btn-ghost">Guardar discurso</button>
                  </ActionForm>
                )}
                {player.is_admin && item.speeches?.map((s) => (
                  <ActionForm key={s.player_id} action={hideSpeech.bind(null, season, item.key, s.player_id, true)}>
                    <button className="text-xs text-danger underline">Ocultar discurso de {s.display_name}</button>
                  </ActionForm>
                ))}
              </AwardCard>
            );
          })}
        </section>
      ))}
    </>
  );
}
