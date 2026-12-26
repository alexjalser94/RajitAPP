import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { MOMENTS, MOMENT_MAX, type Moment, type MomentStatus, type SeasonMoments } from "@/lib/museum";
import { ActionForm, ConfirmButton } from "../../../../ui";
import { closeMoments, moderateMoment, openMoments, proposeMoment, voteMoment } from "../../actions";

const STATUS: Record<MomentStatus, string> = {
  proposals: "Propuestas abiertas",
  voting: "Votación abierta",
  counting: "Recuento pendiente",
  closed: "Votación cerrada",
};
const REVIEW = { pending: "Pendiente de revisión", approved: "Aprobada", rejected: "Rechazada" };
const day = (d: string) => new Date(`${d}T00:00:00Z`).toLocaleDateString("es-ES", { timeZone: "UTC", dateStyle: "medium" });

function MomentBody({ m }: { m: Moment }) {
  return (
    <>
      <span className="block whitespace-pre-line break-words">{m.winner && <span aria-hidden>🏆 </span>}{m.body}</span>
      <span className="block text-xs text-muted">
        {m.winner && "Ganador · "}Propuesto por {m.author}
        {m.match && m.played_on && ` · ${m.match}, ${day(m.played_on)}`}
        {m.players.length > 0 && ` · Con ${m.players.map((p) => p.display_name).join(", ")}`}
        {m.status && ` · ${REVIEW[m.status]}`}
      </span>
    </>
  );
}

// Momentos inolvidables (0153): propuestas con autor, moderación del admin y voto anónimo definitivo. Sin recuentos.
export default async function MomentosPage({ params }: { params: Promise<{ season: string }> }) {
  const season = Number((await params).season);
  if (!Number.isInteger(season) || season < 1 || season > 32767) notFound();
  const { supabase, player } = await requireMember();
  const { data, error } = await supabase.rpc("season_moments", { p_season: season });
  if (error) {
    console.error("season_moments", error.message);
    throw new Error("No se han podido cargar los momentos.");
  }
  const s = data as SeasonMoments | null;
  if (!s) notFound();
  const auto = [
    { key: "noche_magica", label: "Noche Mágica", emoji: "🌟", empty: "Ninguna victoria" },
    { key: "tragedia", label: "Tragedia", emoji: "🎭", empty: "Ninguna derrota" },
  ];
  return (
    <>
      <Link href="/museo" className="inline-flex min-h-11 items-center text-sm text-muted">← Museo</Link>
      <h1>Momentos {s.label}</h1>
      <p className="text-sm text-muted">{STATUS[s.status]}</p>

      {s.status === "proposals" && (
        <p className="card text-sm text-muted">
          Propón un momento por categoría. Sale con tu nombre cuando el admin lo aprueba. Solo hechos reales y con permiso de sus protagonistas.
        </p>
      )}
      {s.status === "voting" && s.closes_at && (
        <p className="card text-sm text-muted">
          Voto anónimo y definitivo: no se puede cambiar. Cierra el {new Date(s.closes_at).toLocaleString("es-ES", { timeZone: "Europe/Madrid", dateStyle: "medium", timeStyle: "short" })}.
          Con menos de 5 votos la categoría queda desierta.{!s.can_vote && " Solo votan quienes participaron en la temporada."}
        </p>
      )}

      {player.is_admin && s.status !== "closed" && (
        <section className="card space-y-2">
          <h2 className="font-semibold">Admin</h2>
          {s.status === "counting" && (
            <ActionForm action={closeMoments.bind(null, season)}><button className="btn w-full">Cerrar votación y contar</button></ActionForm>
          )}
          {s.certified ? (
            <ActionForm action={openMoments.bind(null, season)} className="flex flex-wrap items-end gap-2">
              <label className="flex-1 text-sm">Días de votación
                <input name="days" type="number" min={1} max={30} defaultValue={7} className="input w-full" />
              </label>
              <button className="btn">{s.status === "proposals" ? "Abrir votación" : "Cambiar plazo"}</button>
            </ActionForm>
          ) : (
            <p className="text-sm text-muted">La votación se abre con la temporada certificada.</p>
          )}
        </section>
      )}

      <section className="space-y-2">
        <h2 className="font-semibold">Por el marcador{!s.certified && " (provisional)"}</h2>
        {auto.map((a) => {
          const list = s.auto.filter((x) => x.key === a.key);
          return (
            <article key={a.key} className="card space-y-1" data-testid={`momento-${a.key}`}>
              <h3 className="font-semibold"><span aria-hidden>{a.emoji}</span> {a.label}</h3>
              {!list.length && <p className="text-sm text-muted">{a.empty}</p>}
              {list.map((x) => (
                <Link key={x.match_id} href={`/partidos/${x.match_id}`} className="flex min-h-11 items-center gap-2 text-sm">
                  <span className="min-w-0 flex-1">{x.opponent} · {day(x.played_on)}</span>
                  <span className="font-mono">{x.goals_for}-{x.goals_against}</span>
                </Link>
              ))}
            </article>
          );
        })}
      </section>

      <section className="space-y-2">
        <h2 className="font-semibold">Del vestuario</h2>
        {s.categories.map((c) => {
          const def = MOMENTS[c.key] ?? { label: c.key, emoji: "📖", hint: "" };
          const mine = c.moments.find((m) => m.mine);
          const voting = s.status === "voting" && s.can_vote && !c.voted;
          const votable = c.moments.filter((m) => m.status === undefined || m.status === "approved");
          return (
            <article key={c.key} className="card space-y-2" data-testid={`momento-${c.key}`}>
              <h3 className="font-semibold"><span aria-hidden>{def.emoji}</span> {def.label}</h3>
              <p className="text-xs text-muted">{def.hint}</p>
              {c.deserted && <p className="text-sm text-muted">Desierto</p>}
              {!c.moments.length && !c.deserted && <p className="text-sm text-muted">Sin propuestas</p>}
              {voting && votable.length > 0 ? (
                <ActionForm action={voteMoment} className="space-y-2">
                  {votable.map((m) => (
                    <label key={m.id} className="flex min-h-11 items-start gap-2 text-sm">
                      <input type="radio" name="moment" value={m.id} required className="mt-1" />
                      <span className="min-w-0 flex-1"><MomentBody m={m} /></span>
                    </label>
                  ))}
                  <ConfirmButton message="Tu voto no se puede cambiar. ¿Confirmas?" className="btn w-full">Votar</ConfirmButton>
                </ActionForm>
              ) : (
                <ul className="space-y-2 text-sm">{c.moments.map((m) => <li key={m.id}><MomentBody m={m} /></li>)}</ul>
              )}
              {c.voted && <p className="text-sm text-accent">Ya has votado.</p>}
              {player.is_admin && c.moments.map((m) => (
                <div key={m.id} className="flex flex-wrap items-center gap-2 text-xs">
                  <span className="min-w-0 flex-1 truncate">{m.author}: {m.body}</span>
                  {m.status !== "approved" && (s.status === "proposals" || s.status === "closed") && (
                    <ActionForm action={moderateMoment.bind(null, m.id, true, m.rev!)}><button className="btn-ghost" aria-label={`Aprobar la propuesta de ${m.author}`}>Aprobar</button></ActionForm>
                  )}
                  {m.status !== "rejected" && (
                    <ActionForm action={moderateMoment.bind(null, m.id, false, m.rev!)}>
                      <ConfirmButton message={s.status === "voting" || s.status === "counting" ? "Dejará de ser candidata y no podrás volver a aprobarla hasta el cierre. ¿Rechazar?" : "¿Rechazar esta propuesta?"} className="btn-ghost text-danger" aria-label={`Rechazar la propuesta de ${m.author}`}>Rechazar</ConfirmButton>
                    </ActionForm>
                  )}
                </div>
              ))}
              {s.status === "proposals" && (
                <details>
                  <summary className="min-h-11 content-center text-sm text-accent">{mine ? "Editar mi propuesta" : "Proponer"}</summary>
                  <ActionForm action={proposeMoment.bind(null, season, c.key)} className="space-y-2">
                    <textarea name="body" maxLength={MOMENT_MAX} rows={3} className="input w-full" aria-label={`Propuesta para ${def.label}`}
                      placeholder="Cuenta qué pasó (vacío = retirar)" defaultValue={mine?.body ?? ""} />
                    <select name="match" aria-label="Partido (opcional)" className="input w-full" defaultValue={mine?.match_id ?? ""}>
                      <option value="">Sin partido</option>
                      {s.matches.map((x) => <option key={x.id} value={x.id}>{x.opponent} · {day(x.played_on)}</option>)}
                    </select>
                    <details>
                      <summary className="min-h-11 content-center text-sm">Protagonistas (máximo 5)</summary>
                      {s.people.map((p) => (
                        <label key={p.player_id} className="flex min-h-11 items-center gap-2 text-sm">
                          <input type="checkbox" name="players" value={p.player_id} defaultChecked={mine?.players.some((x) => x.player_id === p.player_id)} />
                          {p.display_name}
                        </label>
                      ))}
                    </details>
                    <button className="btn w-full">{mine ? "Guardar (vuelve a revisión)" : "Enviar propuesta"}</button>
                  </ActionForm>
                </details>
              )}
            </article>
          );
        })}
      </section>
    </>
  );
}
