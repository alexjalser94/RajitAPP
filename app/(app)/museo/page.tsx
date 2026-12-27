import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { GALA_STATUS, LEGENDS, RANKINGS, matchesAward, type AwardItem, type LegendRow, type MuseumSeason, type Ranking } from "@/lib/museum";
import { ActionForm, Avatar } from "../../ui";
import { certifySeason } from "./actions";
import { AwardCard, avatarPaths } from "./award-card";

// Museo (0100): temporadas certificadas, buscador, rankings (0152), galería de leyendas y acceso a la gala.
export default async function MuseoPage({ searchParams }: { searchParams: Promise<{ q?: string | string[] }> }) {
  const { q: raw } = await searchParams;
  const q = typeof raw === "string" ? raw.trim().slice(0, 80) : "";
  const { supabase, player } = await requireMember();
  const [{ data: seasons }, { data: legends }, { data: rankings, error: rkErr }] = await Promise.all([
    supabase.rpc("museum_seasons"),
    supabase.rpc("museum_legends"),
    supabase.rpc("palmares_rankings"),
  ]);
  if (rkErr) console.error("palmares_rankings", rkErr.message);
  const ss = (seasons ?? []) as MuseumSeason[];
  const ls = ((legends ?? []) as LegendRow[]).filter((l) => l.holders.length);
  const rks = ((rankings ?? []) as Ranking[]).filter((r) => r.rows.length);
  const found = q ? (await Promise.all(ss.filter((s) => s.certified).map(async (s) => {
    const { data, error } = await supabase.rpc("season_awards", { p_season: s.season_id });
    if (error) console.error("season_awards", error.message);
    return ((data ?? []) as AwardItem[]).filter((i) => matchesAward(i, s.label, q)).map((item) => ({ season: s, item }));
  }))).flat() : [];
  const urls = await signAvatars(supabase, [
    ...ls.flatMap((l) => l.holders.map((h) => h.avatar_path)), ...avatarPaths(found.map((f) => f.item)),
  ]);
  return (
    <>
      <Link href="/clasificacion" className="inline-flex min-h-11 items-center text-sm text-muted">← Clasificación</Link>
      <h1>Museo del club</h1>
      <Link href="/museo/gala" className="btn w-full">🎤 Gala del vestuario</Link>

      <form className="flex gap-2" role="search">
        <input type="search" name="q" defaultValue={q} maxLength={80} className="input min-w-0 flex-1" aria-label="Buscar en el palmarés" placeholder="Año, premio o jugador" />
        <button className="btn">Buscar</button>
      </form>
      {q && (
        <section className="space-y-2" data-testid="museo-resultados">
          <h2 className="font-semibold">Resultados ({found.length})</h2>
          {!found.length && <p className="card break-words text-muted">Nada publicado coincide con «{q}».</p>}
          {found.map(({ season, item }) => (
            <AwardCard key={`${season.season_id}-${item.key}`} item={item} urls={urls}>
              <Link href={`/museo/${season.season_id}`} className="inline-flex min-h-11 items-center text-sm text-accent underline">Temporada {season.label}</Link>
            </AwardCard>
          ))}
        </section>
      )}

      <section className="space-y-2">
        <h2 className="font-semibold">Temporadas</h2>
        {!ss.length && <p className="card text-muted">Aún no hay temporadas.</p>}
        {ss.map((s) => (
          <div key={s.season_id} className="card flex flex-wrap items-center gap-3">
            <span className="flex-1 basis-32">
              <span className="block font-semibold">{s.label}</span>
              <span className="block text-xs text-muted">
                {s.published ? "Palmarés publicado" : s.gala_status ? GALA_STATUS[s.gala_status] : s.certified ? "Certificada" : "Sin certificar"}
              </span>
            </span>
            <Link href={`/museo/${s.season_id}/momentos`} className="btn-ghost">Momentos</Link>
            {s.certified && <Link href={`/museo/${s.season_id}`} className="btn-ghost">Ver</Link>}
            {player.is_admin && !s.published && !s.gala_status && (
              <ActionForm action={certifySeason.bind(null, s.season_id)}>
                <button className="btn-ghost">{s.certified ? "Recertificar" : "Certificar"}</button>
              </ActionForm>
            )}
          </div>
        ))}
      </section>

      {rks.length > 0 && (
        <section className="card space-y-2" data-testid="museo-rankings">
          <h2 className="font-semibold">Rankings históricos</h2>
          <p className="text-xs text-muted">Solo premios revelados. Las selecciones no suman y los premios del mes van aparte.</p>
          {rks.map((r) => (
            <details key={r.key}>
              <summary className="min-h-11 content-center font-semibold">{RANKINGS[r.key]?.label ?? r.key}</summary>
              <p className="text-xs text-muted">{RANKINGS[r.key]?.unit}</p>
              <ul className="text-sm">
                {r.rows.map((p) => (
                  <li key={p.player_id}>
                    <Link href={`/jugadores/${p.player_id}`} className="flex min-h-11 items-center gap-2">
                      <span className="w-6 font-mono text-muted">{p.rank}.º</span>
                      <span className="min-w-0 flex-1 truncate">{p.display_name}</span>
                      <span className="font-mono">{p.value}</span>
                    </Link>
                  </li>
                ))}
              </ul>
            </details>
          ))}
        </section>
      )}

      <section className="space-y-2">
        <h2 className="font-semibold">Galería de leyendas</h2>
        {!ls.length && <p className="card text-muted">Nadie ha entrado todavía en la galería.</p>}
        {ls.map((l) => {
          const def = LEGENDS[l.key] ?? { label: l.key, emoji: "🏛️" };
          return (
            <article key={l.key} className="card space-y-2" data-testid={`legend-${l.key}`}>
              <p className="font-semibold">
                <span aria-hidden>{def.emoji}</span> {def.label}{" "}
                <span className="text-xs font-normal text-muted">({l.threshold} {def.unit}{l.special ? " · especial" : l.shame ? " · vergüenza" : ""})</span>
              </p>
              <ul className="space-y-1 text-sm">
                {l.holders.map((h) => (
                  <li key={h.player_id} className="flex items-center gap-2">
                    <Avatar url={h.avatar_path ? urls[h.avatar_path] : undefined} name={h.display_name} size={28} />
                    <span className="flex-1">{h.display_name}</span>
                    {!l.special && <span className="font-mono text-muted">{Number(h.value).toLocaleString("es-ES")}</span>}
                  </li>
                ))}
              </ul>
            </article>
          );
        })}
      </section>
    </>
  );
}
