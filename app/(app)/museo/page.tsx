import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { GALA_STATUS, LEGENDS, type LegendRow, type MuseumSeason } from "@/lib/museum";
import { ActionForm, Avatar } from "../../ui";
import { certifySeason } from "./actions";

// Museo (0100): temporadas certificadas, galería de leyendas y acceso a la gala.
export default async function MuseoPage() {
  const { supabase, player } = await requireMember();
  const [{ data: seasons }, { data: legends }] = await Promise.all([
    supabase.rpc("museum_seasons"),
    supabase.rpc("museum_legends"),
  ]);
  const ss = (seasons ?? []) as MuseumSeason[];
  const ls = ((legends ?? []) as LegendRow[]).filter((l) => l.holders.length);
  const urls = await signAvatars(supabase, ls.flatMap((l) => l.holders.map((h) => h.avatar_path)));
  return (
    <>
      <Link href="/clasificacion" className="inline-flex min-h-11 items-center text-sm text-muted">← Clasificación</Link>
      <h1>Museo del club</h1>
      <Link href="/museo/gala" className="btn w-full">🎤 Gala del vestuario</Link>

      <section className="space-y-2">
        <h2 className="font-semibold">Temporadas</h2>
        {!ss.length && <p className="card text-muted">Aún no hay temporadas.</p>}
        {ss.map((s) => (
          <div key={s.season_id} className="card flex items-center gap-3">
            <span className="min-w-0 flex-1">
              <span className="block font-semibold">{s.label}</span>
              <span className="block text-xs text-muted">
                {s.published ? "Palmarés publicado" : s.gala_status ? GALA_STATUS[s.gala_status] : s.certified ? "Certificada" : "Sin certificar"}
              </span>
            </span>
            {s.certified && <Link href={`/museo/${s.season_id}`} className="btn-ghost">Ver</Link>}
            {player.is_admin && !s.published && !s.gala_status && (
              <ActionForm action={certifySeason.bind(null, s.season_id)}>
                <button className="btn-ghost">{s.certified ? "Recertificar" : "Certificar"}</button>
              </ActionForm>
            )}
          </div>
        ))}
      </section>

      <section className="space-y-2">
        <h2 className="font-semibold">Galería de leyendas</h2>
        {!ls.length && <p className="card text-muted">Nadie ha entrado todavía en la galería.</p>}
        {ls.map((l) => {
          const def = LEGENDS[l.key] ?? { label: l.key, emoji: "🏛️" };
          return (
            <article key={l.key} className="card space-y-2" data-testid={`legend-${l.key}`}>
              <p className="font-semibold">
                <span aria-hidden>{def.emoji}</span> {def.label}{" "}
                <span className="text-xs font-normal text-muted">({l.threshold} {def.unit}{l.shame ? " · vergüenza" : ""})</span>
              </p>
              <ul className="space-y-1 text-sm">
                {l.holders.map((h) => (
                  <li key={h.player_id} className="flex items-center gap-2">
                    <Avatar url={h.avatar_path ? urls[h.avatar_path] : undefined} name={h.display_name} size={28} />
                    <span className="flex-1">{h.display_name}</span>
                    <span className="font-mono text-muted">{Number(h.value).toLocaleString("es-ES")}</span>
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
