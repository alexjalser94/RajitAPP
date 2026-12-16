import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { MATCH_COLS, isOpen, type Match } from "@/lib/matches";
import { VoteFlow, type Target } from "./vote-flow";

export default async function VotarPage({ params }: PageProps<"/partidos/[id]/votar">) {
  const { id } = await params;
  const { supabase, player } = await requireMember();
  const { data: m } = await supabase.from("matches").select(MATCH_COLS).eq("id", id).eq("published", true).maybeSingle<Match>();
  if (!m) notFound();

  const [{ data: att }, { data: ballot }, { data: badges }, { data: coachRow }] = await Promise.all([
    supabase.from("attendance").select("player_id,role,players(display_name,avatar_path,positions)").eq("match_id", id),
    supabase.from("ballots").select("match_id").eq("match_id", id).eq("voter_id", player.id).maybeSingle(),
    supabase.from("badges").select("key,label,emoji,kind").order("label"),
    m.coach_player_id
      ? supabase.from("players").select("id,display_name,avatar_path,positions").eq("id", m.coach_player_id).maybeSingle()
      : Promise.resolve({ data: null }),
  ]);
  type Att = { player_id: string; role: string; players: { display_name: string; avatar_path: string | null; positions: string[] } };
  const attendance = (att ?? []) as unknown as Att[];

  const block = !isOpen(m)
    ? "La votación está cerrada."
    : ballot
      ? "Ya has votado este partido."
      : !attendance.some((a) => a.player_id === player.id)
        ? "No estás convocado en este partido."
        : null;
  if (block)
    return (
      <>
        <p className="card">{block}</p>
        <Link href={`/partidos/${id}`} className="btn-ghost">Volver al partido</Link>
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
      opponent={m.opponent}
      players={players}
      coach={coach && { id: coach.id, name: coach.display_name, positions: coach.positions, avatarUrl: urls[coach.avatar_path ?? ""] }}
      badges={badges ?? []}
      voterName={player.display_name}
    />
  );
}
