import { notFound } from "next/navigation";
import { requireMember, signAvatars, type Player } from "@/lib/session";
import { positionsText } from "@/lib/positions";
import { Avatar } from "../../../ui";
import { PlayerFeedback, type Feedback } from "./feedback";
import { REPORT_COLS, type MatchReport } from "@/lib/matches";
import { FormArrow, MarketCard, StatusIcon, marketValues } from "@/lib/market";

import { StatsCard, type StatsActions, type StatsWrapped as Wrapped } from "./stats-card";

// Perfil público dentro del equipo (cualquier miembro ve a cualquier jugador). Trofeos: solo los propios (RLS).
export default async function JugadorPage({ params }: PageProps<"/jugadores/[id]">) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const { supabase, player: me } = await requireMember();
  const year = new Date().getFullYear();
  // Informe público del partido (match_reports: sin autor de voto), solo partidos publicados y terminados del año.
  const { data: ms } = await supabase.from("matches").select("id").eq("published", true).eq("finished", true)
    .gte("played_on", `${year}-01-01`).lte("played_on", `${year}-12-31`);
  const [{ data: p }, { data: fb }, market, wrRes,{ data: reps }] = await Promise.all([
    supabase.from("players").select("id,display_name,positions,avatar_path").eq("id", id).maybeSingle<Pick<Player, "id" | "display_name" | "positions" | "avatar_path">>(),
    supabase.rpc("player_feedback", { p_player: id }),
    marketValues(supabase).catch(() => ({} as Awaited<ReturnType<typeof marketValues>>)),
    supabase.rpc("season_wrapped", { p_year: year, p_player: id }).then((r) => r, () => ({ data: null, error: true as unknown as null })),
    ms?.length ? supabase.from("match_reports").select(REPORT_COLS).eq("player_id", id).in("match_id", ms.map((m) => m.id)) : { data: [] },
  ]);
  if (!p) notFound();
  const w = wrRes.error ? null : (wrRes.data as Wrapped | null);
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
  return (
    <>
      <header className="flex items-center gap-3">
        <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={64} />
        <div className="min-w-0">
          <h1 className="flex items-center"><span className="truncate">{p.display_name}</span><FormArrow avg={market[p.id]?.form_avg} /></h1>
          {!!p.positions.length && <p className="text-sm text-muted">{positionsText(p.positions)}</p>}
          {market[p.id] && (
            <p className="mt-1 flex items-center gap-1.5 text-sm"><StatusIcon status={market[p.id].status} size={20} /><span className="truncate">{market[p.id].status}</span></p>
          )}
        </div>
      </header>
      <MarketCard supabase={supabase} playerId={p.id} mv={market[p.id]} />
      {!!w && <StatsCard year={year} w={w} acts={acts} />}
      <PlayerFeedback data={fb as Feedback | null} self={p.id === me.id} name={p.display_name} />
    </>
  );
}
