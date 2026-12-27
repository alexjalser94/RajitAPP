import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { fmtDate } from "@/lib/matches";
import { XP_FAMILIES, prestigeLabel, rankLabel, xpConcept } from "@/lib/xp";
import { ActionForm, Avatar } from "../../ui";
import { RankBadge } from "../rank-badge";
import { XpBar, xpFmt, type XpProfile } from "../xp-bar";
import { markXpSeen, saveCosmetics } from "./actions";

const PAGE = 50;
const SCOPES = { history: "Histórica", season: "Temporada", prestige: "Prestigio" } as const;
const KINDS = { frame: "Marco", background: "Fondo", title: "Título" } as const;

type Entry = {
  rule: string; amount: number; ref: string | null; label: string | null; emoji: string | null; grade: number | null;
  jornada: number | null; opponent: string | null; effective_on: string | null;
};
type Rank = { pos: number; player_id: string; xp: number; prestige: number; level: number };
type Cosmetic = { id: string; kind: keyof typeof KINDS; level: number; name: string; unlocked: boolean; selected: boolean };

export default async function TrayectoriaPage({ searchParams }: PageProps<"/trayectoria">) {
  const sp = await searchParams;
  const family = typeof sp.f === "string" && sp.f in XP_FAMILIES ? sp.f : null;
  const scope = (typeof sp.r === "string" && sp.r in SCOPES ? sp.r : "history") as keyof typeof SCOPES;
  const page = Math.min(1000, Math.max(1, Math.trunc(Number(sp.p)) || 1));
  const { supabase, player } = await requireMember();
  // El perfil va primero: pone el libro al día antes de leer el historial y las clasificaciones.
  const profile = await supabase.rpc("xp_profile");
  if (profile.error) console.error("xp_profile:", profile.error.message);
  const x = profile.data as XpProfile | null;
  const [history, ranking, cosmetics, players] = await Promise.all([
    supabase.rpc("xp_history", { p_family: family, p_limit: PAGE, p_offset: (page - 1) * PAGE }),
    supabase.rpc("xp_rankings", { p_scope: scope }),
    supabase.rpc("my_cosmetics"),
    supabase.from("players").select("id,display_name,avatar_path").eq("active", true),
  ]);
  if (history.error) console.error("xp_history:", history.error.message);
  if (ranking.error) console.error("xp_rankings:", ranking.error.message);
  if (cosmetics.error) console.error("my_cosmetics:", cosmetics.error.message);
  const rows = (history.data ?? []) as Entry[];
  const ranks = (ranking.data ?? []) as Rank[];
  const cos = (cosmetics.data ?? []) as Cosmetic[];
  const byId = new Map(((players.data ?? []) as { id: string; display_name: string; avatar_path: string | null }[]).map((p) => [p.id, p]));
  const urls = await signAvatars(supabase, ranks.map((r) => byId.get(r.player_id)?.avatar_path ?? null));
  // Sin resumen visto: el desglose inicial por familia; después, solo lo ganado desde la última visita.
  const fresh = x && x.seen_xp != null ? x.total - x.seen_xp : 0;
  const summary = Object.entries(x?.summary ?? {});
  const href = (q: Record<string, string | number | null>) => {
    const all = { f: family, r: scope === "history" ? null : scope, ...q };
    const s = new URLSearchParams(Object.entries(all).flatMap(([k, v]) => (v ? [[k, String(v)]] : []))).toString();
    return `/trayectoria${s ? `?${s}` : ""}`;
  };

  return (
    <>
      <h1>Mi trayectoria</h1>
      <XpBar supabase={supabase} playerId={player.id} />
      {!x && <p role="alert" className="card text-sm text-muted">No se pudo cargar tu experiencia.</p>}
      {(summary.length > 0 || fresh > 0) && (
        <section className="card space-y-2" aria-label="Novedades de experiencia">
          <h2 className="font-semibold">{summary.length ? "Tu carrera hasta hoy" : `+${xpFmt(fresh)} XP desde tu última visita`}</h2>
          {summary.length > 0 && (
            <ul className="text-sm">{summary.map(([k, v]) => <li key={k}>{XP_FAMILIES[k] ?? k}: {xpFmt(v)} XP</li>)}</ul>
          )}
          <ActionForm action={markXpSeen}><button className="btn-ghost">Visto</button></ActionForm>
        </section>
      )}
      {x && (
        <section className="card space-y-1 text-sm">
          <p>Esta temporada: <strong>{xpFmt(x.season_xp)} XP</strong></p>
          {x.last_match && (
            <p><Link href={`/partidos/${x.last_match.match_id}/resumen`} className="inline-flex min-h-11 items-center">
              Último partido ({x.last_match.jornada ? `J${x.last_match.jornada} · ` : ""}{x.last_match.opponent}): +{xpFmt(x.last_match.xp)} XP
            </Link></p>
          )}
          {!!x.pending_votes && <p className="text-muted">Por votar, pendiente de abonar al acabar la temporada: +{xpFmt(x.pending_votes)} XP</p>}
        </section>
      )}

      <section className="card space-y-2" aria-labelledby="historial">
        <h2 id="historial" className="font-semibold">Historial</h2>
        <nav className="flex flex-wrap gap-2" aria-label="Filtrar historial">
          {[["", "Todo"], ...Object.entries(XP_FAMILIES)].map(([k, label]) => (
            <Link key={k} href={href({ f: k })} scroll={false} className="chip min-h-11 text-xs" aria-pressed={k === (family ?? "")}>{label}</Link>
          ))}
        </nav>
        {history.error ? (
          <p role="alert" className="text-sm text-muted">No se pudo cargar el historial.</p>
        ) : !rows.length ? (
          <p className="text-sm text-muted">Nada por aquí todavía.</p>
        ) : (
          <ul className="space-y-2 text-sm">
            {rows.map((r, i) => (
              <li key={i} className="flex items-center gap-3">
                <span className="min-w-0 flex-1">{xpConcept(r)}
                  <span className="block text-xs text-muted">
                    {[r.jornada ? `J${r.jornada}` : null, r.opponent, r.effective_on ? fmtDate(r.effective_on) : "Sin fecha"].filter(Boolean).join(" · ")}
                  </span>
                </span>
                <span className="shrink-0 font-mono font-semibold">+{xpFmt(r.amount)}</span>
              </li>
            ))}
          </ul>
        )}
        <div className="flex gap-2">
          {page > 1 && <Link href={href({ p: page - 1 })} className="btn-ghost flex-1 text-center">Más recientes</Link>}
          {rows.length === PAGE && <Link href={href({ p: page + 1 })} className="btn-ghost flex-1 text-center">Más antiguos</Link>}
        </div>
      </section>

      <section className="card space-y-2" aria-labelledby="clasificaciones">
        <h2 id="clasificaciones" className="font-semibold">Clasificaciones</h2>
        <nav className="flex gap-2" aria-label="Tipo de clasificación">
          {Object.entries(SCOPES).map(([k, label]) => (
            <Link key={k} href={href({ r: k === "history" ? null : k })} scroll={false} className="chip min-h-11 flex-1 justify-center text-xs" aria-pressed={k === scope}>{label}</Link>
          ))}
        </nav>
        {ranking.error ? (
          <p role="alert" className="text-sm text-muted">No se pudo cargar la clasificación.</p>
        ) : (
          <ol className="space-y-1" aria-label={`Clasificación ${SCOPES[scope]}`}>
            {ranks.map((r) => {
              const p = byId.get(r.player_id);
              return p && (
                <li key={r.player_id} className={`flex items-center gap-3 rounded-xl px-2 py-1 ${p.id === player.id ? "bg-[var(--brand-tint)] font-semibold text-accent" : ""}`}>
                  <span className="min-w-6 shrink-0 text-center font-mono text-muted" aria-label={`Puesto ${r.pos}`}>{r.pos}</span>
                  <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={32} />
                  <Link href={`/jugadores/${p.id}`} className="flex min-h-11 min-w-0 flex-1 flex-col justify-center">
                    <span className="line-clamp-2 [overflow-wrap:anywhere]">{p.display_name}{p.id === player.id ? " (tú)" : ""}</span>
                    <span className="truncate text-xs text-muted">{[rankLabel(r.level), prestigeLabel(r.prestige)].filter(Boolean).join(" · ")}</span>
                  </Link>
                  <RankBadge level={r.level} prestige={r.prestige} />
                  <span className="shrink-0 font-mono text-sm">{xpFmt(r.xp)} XP</span>
                </li>
              );
            })}
          </ol>
        )}
      </section>

      <section className="card space-y-2" aria-labelledby="cosmeticos">
        <h2 id="cosmeticos" className="font-semibold">Colección de cosméticos</h2>
        {cosmetics.error ? (
          <p role="alert" className="text-sm text-muted">No se pudo cargar la colección.</p>
        ) : (
          <>
            <ul className="space-y-1 text-sm">
              {cos.map((c) => (
                <li key={c.id} className={c.unlocked ? "" : "text-muted"}>
                  <span aria-hidden>{c.unlocked ? "✅" : "🔒"}</span> {c.name.startsWith(KINDS[c.kind]) ? c.name : `${KINDS[c.kind]}: ${c.name}`}
                  <span className="text-xs text-muted"> · {c.unlocked ? "desbloqueado" : `nivel ${c.level}`}</span>
                </li>
              ))}
            </ul>
            {/* La key rehace los desplegables con lo guardado: React reinicia el formulario tras la acción. */}
            <ActionForm key={cos.filter((c) => c.selected).map((c) => c.id).join()} action={saveCosmetics} className="flex flex-col gap-2">
              {Object.entries(KINDS).map(([k, label]) => (
                <label key={k} className="flex flex-col gap-1 text-sm">
                  {label}
                  <select name={k} className="input" defaultValue={cos.find((c) => c.kind === k && c.selected)?.id ?? ""}>
                    <option value="">Predeterminado</option>
                    {cos.filter((c) => c.kind === k && c.unlocked).map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                  </select>
                </label>
              ))}
              <button className="btn-ghost">Guardar</button>
            </ActionForm>
          </>
        )}
      </section>
    </>
  );
}
