import { notFound } from "next/navigation";
import { Suspense, type ReactNode } from "react";
import { XpBar } from "../../xp-bar";
import { requireMember, signAvatars, type Player } from "@/lib/session";
import { normalizePositions, positionLabel } from "@/lib/positions";
import { Avatar } from "../../../ui";
import { PlayerFeedback, type Feedback } from "./feedback";
import { LivePoll } from "../../live-poll";
import { dataSignature } from "@/lib/live-signature";
import { myOpenVotes } from "@/lib/live-votes";
import { REPORT_COLS, type MatchReport } from "@/lib/matches";
import { FormArrow, MarketCard, StatusIcon, marketValues } from "@/lib/market";

import { RetosCard } from "./retos-card";
import { AdnCard } from "./adn-card";
import { VitrinaCard } from "./vitrina-card";
import { TrofeosCard, type ShowcaseTrophy } from "./trofeos-card";
import type { Showcase } from "@/lib/museum";
import { FormCard } from "./form-card";
import { QuimicaCard } from "./quimica-card";
import { GoalsCard } from "./goals-card";
import { ContratoCard } from "./contrato-card";
import { HumometroCard } from "./humometro-card";
import { contractNote, type PlayerHumometer } from "@/lib/humometro";
import type { Contract, ContractOffer } from "@/lib/contract";
import { CartaCard } from "./carta-card";
import type { PlayerCard } from "@/lib/cards";
import { RecordsCard } from "./records-card";
import type { FormPoint, PlayerForm } from "@/lib/form";
import type { Season } from "@/lib/seasons";
import type { PlayerChallenges } from "@/lib/challenges";
import { StatsCard, type StatsActions, type StatsWrapped as Wrapped } from "./stats-card";

// Firma del feedback sin la lista de comentarios (va en orden aleatorio).
const FB_KEYS = ["n_matches", "n_ratings", "n_comments", "avg_score", "badges"];

// Cuerpo de la ficha, compartido por /jugadores/[id] y /perfil. Con `trofeos` es el perfil propio: sin cabecera
// (ya está el formulario), su colección en lugar de la vitrina y sin la lista de comentarios (van en MyComments).
export async function Ficha({ id, trofeos }: { id: string; trofeos?: ReactNode }) {
  const own = trofeos !== undefined;
  const { supabase, player: me } = await requireMember();
  const year = new Date().getFullYear();
  const seasonsReq = supabase.rpc("season_list").then((r) => r);
  // Informe público del partido (match_reports: sin autor de voto), solo partidos publicados y terminados de la temporada actual (0098).
  const reportsReq = seasonsReq.then(async ({ data, error }) => {
    // Sin temporadas los informes saldrían vacíos y desaparecerían en silencio goles y tarjetas: que salte error.tsx.
    if (error) throw new Error(`season_list: ${error.message}`);
    // season_list viene de más reciente a más antigua: la primera temporada se extiende hacia atrás y la última hacia delante.
    const list = (data ?? []) as Season[];
    const i = list.findIndex((s) => s.is_current);
    if (i < 0) return { data: [] };
    let q = supabase.from("matches").select("id").eq("published", true).eq("finished", true);
    if (i < list.length - 1) q = q.gte("played_on", list[i].starts_on);
    if (i > 0) q = q.lt("played_on", list[i - 1].starts_on);
    const { data: ms, error: msErr } = await q;
    if (msErr) console.error("matches", msErr.message);
    if (!ms?.length) return { data: [] };
    const res = await supabase.from("match_reports").select(REPORT_COLS).eq("player_id", id).in("match_id", ms.map((m) => m.id));
    if (res.error) console.error("match_reports", res.error.message);
    return res;
  });
  // Lenta (~2 s): arranca ya, pero la espera RecordsCard para no retener la ficha.
  const recordsReq = supabase.rpc("player_records", { p_player: id }).then((r) => r);
  const [{ data: p }, { data: fb }, market, wrRes,{ data: reps }, live, { data: retos }, { data: pf }, { data: fh }, { data: pc }, { data: ct }, { data: hm }, { data: of }, { data: vi, error: viErr }, { data: tr, error: trErr }, { data: seasons }] = await Promise.all([
    supabase.from("players").select("id,display_name,positions,avatar_path,pending").eq("id", id).maybeSingle<Pick<Player, "id" | "display_name" | "positions" | "avatar_path" | "pending">>(),
    supabase.rpc("player_feedback", { p_player: id }),
    marketValues(supabase).catch(() => ({} as Awaited<ReturnType<typeof marketValues>>)),
    supabase.rpc("season_wrapped", { p_year: year, p_player: id }).then((r) => r, () => ({ data: null, error: true as unknown as null })),
    reportsReq,
    myOpenVotes(supabase, me.id),
    supabase.rpc("player_challenges", { p_player: id }),
    supabase.rpc("player_form", { p_player: id }),
    supabase.rpc("form_history", { p_player: id }),
    supabase.rpc("player_card", { p_player: id }),
    supabase.rpc("player_contract", { p_player: id }),
    supabase.rpc("player_humometer", { p_player: id }),
    supabase.rpc("player_contract_offer", { p_player: id }),
    supabase.rpc("player_showcase", { p_player: id }),
    own ? { data: null, error: null } : supabase.rpc("trophy_showcase", { p_player: id }),
    seasonsReq,
  ]);
  if (!p) notFound();
  if (viErr) console.error("player_showcase", viErr.message);
  if (trErr) console.error("trophy_showcase", trErr.message);
  const hum = hm as PlayerHumometer | null;
  // La etiqueta del Wrapped son años naturales ("2026"); el resto de la app usa la de la temporada ("2026/27").
  const season = ((seasons ?? []) as Season[]).find((s) => s.is_current)?.label;
  const w = wrRes.error || !wrRes.data ? null : { ...(wrRes.data as Wrapped), ...(season && { season }) };
  const rs = (reps ?? []) as unknown as MatchReport[];
  const sum = (k: keyof MatchReport) => rs.reduce((a, x) => a + (Number(x[k]) || 0), 0);
  const reds = rs.filter((x) => x.red_card).length;
  const keeper = sum("pen_saved") + sum("goals_conceded") > 0;
  const acts: StatsActions | null = rs.length ? {
    goals: sum("goals"), assists: sum("assists"), yellow: sum("yellow_cards"), reds,
    penScored: sum("pen_scored"), penMissed: sum("pen_missed"), own: sum("own_goals"),
    keeper: keeper ? { saved: sum("pen_saved"), conceded: sum("goals_conceded") } : null,
  } : null;
  const urls = await signAvatars(supabase, [p.avatar_path]);
  const pos = normalizePositions(p.positions);
  return (
    <>
      {!own && <header className="flex items-center gap-3">
        <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={64} />
        <div className="min-w-0">
          <h1 className="flex items-center"><span className="truncate">{p.display_name}</span><FormArrow avg={market[p.id]?.form_avg} /></h1>
          {p.pending && <p className="text-xs text-muted">Pendiente de alta</p>}
          {!!pos.length && (
            <p className="mt-1 flex flex-wrap items-center gap-1 text-sm">
              <span className="font-semibold">⭐ {positionLabel(pos[0])}</span>
              {pos.slice(1).map((x) => <span key={x} className="chip !min-h-0 !py-0.5 text-xs text-muted">{positionLabel(x)}</span>)}
            </p>
          )}
          {market[p.id] && (
            <p className="mt-1 flex items-center gap-1.5 text-sm"><StatusIcon status={market[p.id].status} size={32} /><span className="truncate">{market[p.id].status}</span></p>
          )}
        </div>
      </header>}
      {!p.pending && (
        <Suspense fallback={null}>
          <XpBar supabase={supabase} playerId={p.id} link={p.id === me.id} />
        </Suspense>
      )}
      <MarketCard supabase={supabase} playerId={p.id} mv={market[p.id]} />
      {!p.pending && <FormCard f={((pf ?? []) as PlayerForm[])[0] ?? null} hist={(fh ?? []) as FormPoint[]} />}
      {!p.pending && <ContratoCard offer={of as ContractOffer | null} c={ct as Contract | null} value={market[p.id]?.value} humo={hum && hum.n > 0 ? contractNote(hum) : undefined} />}
      {!p.pending && <AdnCard supabase={supabase} playerId={p.id} />}
      {!p.pending && <HumometroCard h={hum} id={p.id} />}
      {!p.pending && <CartaCard c={pc as PlayerCard | null} name={p.display_name} position={pos[0] ?? null} self={p.id === me.id} photo={urls[p.avatar_path ?? ""]} />}
      {!p.pending && <VitrinaCard s={vi as Showcase | null} self={p.id === me.id} />}
      {own ? trofeos : !p.pending && <TrofeosCard trophies={(tr ?? []) as ShowcaseTrophy[]} />}
      {!!w && <StatsCard w={w} acts={acts} />}
      <Suspense fallback={null}>
        <RecordsCard req={recordsReq} />
      </Suspense>
      {!p.pending && <QuimicaCard supabase={supabase} playerId={p.id} />}
      {!p.pending && <GoalsCard supabase={supabase} playerId={p.id} />}
      {!!retos && <RetosCard c={retos as PlayerChallenges} />}
      <PlayerFeedback data={own && fb ? { ...(fb as Feedback), comments: [], comment_items: [] } : (fb as Feedback | null)} self={p.id === me.id} name={p.display_name} />
      {/* Comentarios en vivo (0069): solo de partidos abiertos con 3 o más comentarios que ya votaste. */}
      {!own && live.pending.length > 0 && <p className="card text-sm text-muted">Vota para ver los comentarios en directo.</p>}
      {!own && live.voted.length > 0 && (
        <LivePoll rpc="player_feedback" args={{ p_player: id }} keys={FB_KEYS} signature={dataSignature(fb, FB_KEYS)} />
      )}
    </>
  );
}
