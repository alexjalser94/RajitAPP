import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { MATCH_COLS, ResultsList, Score, fmtDate, isOpen, type Match, type Result } from "@/lib/matches";
import { positionsText } from "@/lib/positions";
import { Avatar } from "../../../ui";


export default async function PartidoPage({ params }: PageProps<"/partidos/[id]">) {
  const { id } = await params;
  const { supabase, player } = await requireMember();
  const { data: m } = await supabase.from("matches").select(MATCH_COLS).eq("id", id).maybeSingle<Match>();
  if (!m || (!m.published && !player.is_admin)) notFound();

  const [{ data: att }, { data: ballot }, { data: results }, { data: comments }, { data: badges }] = await Promise.all([
    supabase.from("attendance").select("player_id,role,players(display_name,avatar_path,positions)").eq("match_id", id),
    supabase.from("ballots").select("match_id").eq("match_id", id).eq("voter_id", player.id).maybeSingle(),
    supabase.rpc("match_results", { p_match: id }),
    supabase.rpc("match_comments", { p_match: id }),
    supabase.from("badges").select("key,emoji,label"),
  ]);
  type Att = { player_id: string; role: string; players: { display_name: string; avatar_path: string | null; positions: string[] } | null };
  const attendance = (att ?? []) as unknown as Att[];
  const urls = await signAvatars(supabase, attendance.map((a) => a.players?.avatar_path));
  const mine = attendance.some((a) => a.player_id === player.id);
  const open = m.published && isOpen(m);
  const res = (results ?? []) as Result[];
  const coach = attendance.find((a) => a.player_id === m.coach_player_id);

  return (
    <>
      <Link href="/partidos" className="text-sm text-muted">← Partidos</Link>
      <section className="card text-center">
        <p className="text-sm text-muted">{fmtDate(m.played_on)}</p>
        <p className="my-1 text-lg font-semibold">vs {m.opponent}</p>
        <Score m={m} />
        <p className="mt-2 text-sm text-muted">
          {!m.published ? "Borrador" : open ? `Votación abierta hasta ${new Date(m.voting_closes_at).toLocaleString("es-ES", { timeZone: "Europe/Madrid" })}` : "Votación cerrada"}
        </p>
        {open && mine && !ballot && (
          <Link href={`/partidos/${id}/votar`} className="btn mt-3 w-full">Votar</Link>
        )}
        {ballot && <p className="mt-2 text-sm text-accent">Ya has votado ✓</p>}
      </section>

      <section className="card">
        <h2 className="mb-2 font-semibold">Convocatoria</h2>
        {m.coach_player_id && <p className="mb-2 text-sm text-muted">DT: {coach?.players?.display_name ?? "—"}</p>}
        <ul className="flex flex-col gap-2">
          {attendance.map((a) => (
            <li key={a.player_id} className="flex items-center gap-3">
              <Avatar url={urls[a.players?.avatar_path ?? ""]} name={a.players?.display_name ?? "?"} size={36} />
              <span className="flex-1">{a.players?.display_name}</span>
              <span className="text-xs text-muted">{a.role === "played" ? a.players && positionsText(a.players.positions) : "Lesionado o banquillo"}</span>
            </li>
          ))}
        </ul>
      </section>

      <section className="card">
        <h2 className="mb-2 font-semibold">Resultados</h2>
        <ResultsList res={res} badgeEmoji={Object.fromEntries((badges ?? []).map((b) => [b.key, b.emoji]))} />
        {!!res.length && (
          <Link href={`/partidos/${id}/resumen`} className="btn-ghost mt-3 w-full">Resumen para compartir</Link>
        )}
      </section>

      {!!comments?.length && (
        <section className="card">
          <h2 className="mb-2 font-semibold">Comentarios</h2>
          <ul className="flex flex-col gap-2 text-sm">
            {(comments as { target: string; comment: string }[]).map((c, i) => (
              <li key={i}>
                <span className="text-muted">{c.target}:</span> {c.comment}
              </li>
            ))}
          </ul>
        </section>
      )}
    </>
  );
}
