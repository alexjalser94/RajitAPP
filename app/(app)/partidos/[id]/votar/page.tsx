import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { MATCH_COLS, votingMessage, votingStatus, type Match } from "@/lib/matches";
import { ClearVoteDraft, VoteFlow, type Target } from "./vote-flow";
import { RefreshAtOpening } from "../refresh-at-opening";

export default async function VotarPage({ params }: PageProps<"/partidos/[id]/votar">) {
  const { id } = await params;
  const { supabase, player } = await requireMember();
  const { data: m } = await supabase.from("matches").select(MATCH_COLS).eq("id", id).eq("published", true).maybeSingle<Match>();
  if (!m) notFound();

  const [{ data: att }, { data: ballot }, { data: badges }, { data: coachRow }, { data: spectator }] = await Promise.all([
    supabase.from("attendance").select("player_id,role,players(display_name,avatar_path,positions)").eq("match_id", id),
    supabase.from("ballots").select("match_id").eq("match_id", id).eq("voter_id", player.id).maybeSingle(),
    supabase.from("badges").select("key,label,emoji,kind").order("label"),
    m.coach_player_id
      ? supabase.from("players").select("id,display_name,avatar_path,positions").eq("id", m.coach_player_id).maybeSingle()
      : Promise.resolve({ data: null }),
    supabase.from("match_signups").select("status").eq("match_id", id).eq("player_id", player.id)
      .eq("signup_role", "spectator").in("status", ["pending", "approved", "attended"]).maybeSingle(),
  ]);
  type Att = { player_id: string; role: string; players: { display_name: string; avatar_path: string | null; positions: string[] } };
  const attendance = (att ?? []) as unknown as Att[];
  const mine = attendance.some((a) => a.player_id === player.id);

  const status = votingStatus(m);
  const block = ballot
    ? "Ya has votado este partido."
    : status !== "open"
      ? votingMessage(m, status)
      : !mine
        ? spectator ? "La inscripción como espectador no permite votar." : "Necesitas tener la asistencia confirmada para votar."
        : null;
  if (block)
    return (
      <>
        <section className="card text-center">
          <h1 className="text-lg">{status === "open" && !ballot && !mine ? "No puedes votar" : ballot ? "Votación completada" : "Votación no disponible"}</h1>
          <p className="mt-2 text-muted">{block}</p>
        </section>
        {status === "scheduled" && mine && !ballot && m.voting_opens_at && <RefreshAtOpening opensAt={m.voting_opens_at} />}
        {ballot && mine && <Link href={`/partidos/${id}#informe`} className="btn">Rellena tu informe para cerrar el partido</Link>}
        <Link href={`/partidos/${id}`} className="btn-ghost">Volver al partido</Link>
        {(ballot || status === "closed") && <ClearVoteDraft matchId={id} voterId={player.id} />}
      </>
    );

  const played = attendance.filter((a) => a.role === "played" && a.player_id !== player.id);
  const coach = coachRow && coachRow.id !== player.id ? coachRow : null;
  const urls = await signAvatars(supabase, [...played.map((a) => a.players.avatar_path), coach?.avatar_path]);
  const players: Target[] = played.map((a) => ({
    id: a.player_id,
    name: a.players.display_name,
    positions: a.players.positions,
    avatarUrl: urls[a.players.avatar_path ?? ""],
  }));

  return (
    <VoteFlow
      matchId={id}
      voterId={player.id}
      opponent={m.opponent}
      players={players}
      coach={coach && { id: coach.id, name: coach.display_name, positions: coach.positions, avatarUrl: urls[coach.avatar_path ?? ""] }}
      badges={badges ?? []}
      voterName={player.display_name}
    />
  );
}
