import Link from "next/link";
import type { createClient } from "@/lib/supabase/server";
import { Delta, fmtEur, marketValues } from "@/lib/market";

type Db = Awaited<ReturnType<typeof createClient>>;
type Wrapped = {
  played: number; avg_score: number | null; rank: number | null; ranked: number;
  awards: { mvp: number; dandy: number; vaya_dia: number };
  reports: Record<string, number> | null; // solo el propio jugador
};
type Item = { icon: string; label: string; value: React.ReactNode };

const ES = (v: number) => Number(v).toLocaleString("es-ES", { maximumFractionDigits: 2 });
const wrap = "card flex min-h-10 min-w-[120px] flex-1 basis-[120px] items-center overflow-hidden !p-0";

// Franja de datos propios que gira como el ticker de la bolsa. Solo usa RPCs existentes; lo que falle o no tenga dato se omite.
export async function ProfileTicker({ supabase, playerId }: { supabase: Db; playerId: string }) {
  const year = new Date().getFullYear();
  const [market, wr, tr] = await Promise.all([
    marketValues(supabase).catch(() => ({})),
    supabase.rpc("season_wrapped", { p_year: year, p_player: playerId }),
    supabase.rpc("my_trophies", { p_year: year }),
  ]);
  const mv = (market as Awaited<ReturnType<typeof marketValues>>)[playerId];
  const w = wr.error ? null : (wr.data as Wrapped | null);
  const trophies = tr.error ? null : ((tr.data ?? []) as { unlocked_at: string | null }[]);
  const r = w?.reports;
  const items: (Item | false | null | undefined)[] = [
    mv && { icon: "💶", label: "Valor", value: <>{fmtEur(mv.value)} <Delta d={mv.delta_last} /></> },
    !!mv?.status && { icon: "📈", label: "Estado", value: mv.status },
    w?.avg_score != null && { icon: "⭐", label: "Nota media", value: ES(w.avg_score) },
    w?.rank != null && w.ranked > 0 && { icon: "🏅", label: "Puesto", value: `${w.rank}º de ${w.ranked}` },
    !!w?.awards.mvp && { icon: "🏆", label: "MVP", value: w.awards.mvp },
    !!w?.awards.vaya_dia && { icon: "🗑️", label: "ÑVP", value: w.awards.vaya_dia },
    !!w?.awards.dandy && { icon: "🎩", label: "Dandy", value: w.awards.dandy },
    !!r?.goals && { icon: "⚽", label: "Goles", value: r.goals },
    !!r?.assists_given && { icon: "🅰️", label: "Asist.", value: r.assists_given },
    !!r?.yellows && { icon: "🟨", label: "Amarillas", value: r.yellows },
    !!r?.reds && { icon: "🟥", label: "Rojas", value: r.reds },
    trophies && trophies.length > 0 && { icon: "🎖️", label: "Trofeos", value: `${trophies.filter((t) => t.unlocked_at).length} de ${trophies.length}` },
    !!w?.played && { icon: "⚔️", label: "Partidos", value: w.played },
  ];
  const list = items.filter(Boolean) as Item[];
  if (!list.length) return null;

  const row = (hidden: boolean) => (
    <ul className="ticker-list" aria-hidden={hidden || undefined}>
      {list.map((it) => (
        <li key={it.label} className="ticker-item">
          <span aria-hidden>{it.icon}</span>
          <span className="text-muted">{it.label}</span>
          <strong className="font-semibold">{it.value}</strong>
          <span aria-hidden className="text-muted">•</span>
        </li>
      ))}
    </ul>
  );
  return (
    <Link href="/perfil" aria-label="Resumen de tu perfil" className={`${wrap} ticker-wrap focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--color-brand)]`}>
      <div className="ticker-track" style={{ animationDuration: `${Math.min(35, Math.max(25, list.length * 3))}s` }}>
        {row(false)}
        <span className="ticker-dup">{row(true)}</span>
      </div>
    </Link>
  );
}

export function ProfileTickerSkeleton() {
  return <div className={`${wrap} shimmer`} aria-hidden />;
}
