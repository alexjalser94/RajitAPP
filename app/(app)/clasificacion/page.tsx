import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { monthKey } from "@/lib/matches";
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
  mvp: { label: "MVP 🏆", value: (r: Row) => r.mvp, fmt: (r: Row) => `${r.mvp}` },
  nvp: { label: "ÑVP 💩", value: (r: Row) => r.vaya_dia, fmt: (r: Row) => `${r.vaya_dia}` },
  medias: { label: "Medias", value: (r: Row) => r.avg_score ?? -1, fmt: (r: Row) => (r.avg_score == null ? "—" : Number(r.avg_score).toFixed(2)) },
} as const;

export default async function ClasificacionPage({ searchParams }: PageProps<"/clasificacion">) {
  const sp = await searchParams;
  const tab = (typeof sp.t === "string" && sp.t in TABS ? sp.t : "mvp") as keyof typeof TABS;
  const { supabase, player } = await requireMember();
  const year = new Date().getFullYear();
  const { data } = await supabase.rpc("season_rankings", { p_year: year });
  const { value, fmt } = TABS[tab];
  const rows = ((data ?? []) as Row[])
    .filter((r) => (tab === "medias" ? r.avg_score != null : value(r) > 0))
    .sort((a, b) => value(b) - value(a) || a.display_name.localeCompare(b.display_name));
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
        <ol className="card flex flex-col gap-2">
          {rows.map((r, i) => (
            <li key={r.player_id} className={`flex items-center gap-3 ${r.player_id === player.id ? "font-semibold text-accent" : ""}`}>
              <span className="w-6 text-right font-mono text-muted">{i + 1}</span>
              <Avatar url={urls[r.avatar_path ?? ""]} name={r.display_name} size={32} />
              <span className="flex-1">{r.display_name}</span>
              <span className="text-xs text-muted">{r.played} PJ</span>
              <span className="w-12 text-right font-mono font-bold">{fmt(r)}</span>
            </li>
          ))}
        </ol>
      )}
      <div className="flex gap-2">
        <Link href={`/mes/${monthKey()}`} className="btn-ghost flex-1">Jugador del mes</Link>
        <Link href={`/wrapped/${year}`} className="btn-ghost flex-1">Tu Wrapped</Link>
      </div>
    </>
  );
}
