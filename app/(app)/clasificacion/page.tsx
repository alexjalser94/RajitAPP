import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { Avatar } from "../../ui";

type Row = {
  player_id: string;
  display_name: string;
  avatar_path: string | null;
  played: number;
  rated: number;
  avg_score: number | null;
  mvp: number;
  dandy: number;
  vaya_dia: number;
  pos_badges: number;
  neg_badges: number;
};

const TABS = {
  medias: { label: "Medias", value: (r: Row) => r.avg_score ?? -1, fmt: (r: Row) => (r.avg_score == null ? "—" : Number(r.avg_score).toFixed(2)) },
  mvp: { label: "MVP 🏆", value: (r: Row) => r.mvp, fmt: (r: Row) => `${r.mvp}` },
  nvp: { label: "ÑVP 💩", value: (r: Row) => r.vaya_dia, fmt: (r: Row) => `${r.vaya_dia}` },
} as const;

export default async function ClasificacionPage({ searchParams }: PageProps<"/clasificacion">) {
  const sp = await searchParams;
  const tab = (typeof sp.t === "string" && sp.t in TABS ? sp.t : "medias") as keyof typeof TABS;
  const { supabase, player } = await requireMember();
  const year = new Date().getFullYear();
  const { data } = await supabase.rpc("season_rankings", { p_year: year });
  const { value, fmt } = TABS[tab];
  const rows = ((data ?? []) as Row[])
    .filter((r) => (tab === "medias" ? r.avg_score != null : value(r) > 0))
    // Desempate de MVP: mejor media de puntos.
    .sort((a, b) => value(b) - value(a) || (tab === "mvp" ? (b.avg_score ?? -1) - (a.avg_score ?? -1) : 0) || a.display_name.localeCompare(b.display_name));
  const top = Math.max(1, ...rows.map(value));
  const urls = await signAvatars(supabase, rows.map((r) => r.avatar_path));

  return (
    <>
      <h1>Clasificación {year}</h1>
      <nav className="flex gap-2" aria-label="Clasificaciones">
        {(Object.keys(TABS) as (keyof typeof TABS)[]).map((k) => (
          <Link key={k} href={`/clasificacion?t=${k}`} className="chip flex-1 justify-center" aria-pressed={k === tab}>
            {TABS[k].label}
          </Link>
        ))}
      </nav>
      {!rows.length ? (
        <p className="card text-sm text-muted">Aún no hay datos visibles esta temporada.</p>
      ) : (
        <ol className="card flex flex-col gap-1">
          {rows.map((r, i) => {
            const me = r.player_id === player.id;
            const medal = i < 3 ? ["🥇", "🥈", "🥉"][i] : null;
            return (
              <li key={r.player_id} className={`row rounded-xl px-2 py-2 ${me ? "bg-[var(--brand-tint)] font-semibold text-accent" : ""}`}>
                <div className="flex items-center gap-3">
                  <span className={`w-6 text-center font-mono ${medal ? "text-lg" : "text-muted"}`} aria-label={`Puesto ${i + 1}`}>{medal ?? i + 1}</span>
                  <Avatar url={urls[r.avatar_path ?? ""]} name={r.display_name} size={i < 3 ? 40 : 32} />
                  <Link href={`/jugadores/${r.player_id}`} className="flex min-h-11 min-w-0 flex-1 items-center truncate">{r.display_name}{me ? " (tú)" : ""}</Link>
                  <span className="text-xs text-muted">{r.played} PJ</span>
                  <span className={`w-12 text-right font-mono font-extrabold ${i < 3 ? "text-xl" : ""}`}>{fmt(r)}</span>
                </div>
                {tab !== "medias" && (
                  <div className="bar mt-2" aria-hidden>
                    <i style={{ transform: `scaleX(${value(r) / top})` }} />
                  </div>
                )}
              </li>
            );
          })}
        </ol>
      )}
      <div className="flex gap-2">
        <Link href="/mes" className="btn-ghost flex-1">Jugador del mes</Link>
      </div>
    </>
  );
}
