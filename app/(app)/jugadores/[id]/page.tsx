import { notFound } from "next/navigation";
import { requireMember, signAvatars, type Player } from "@/lib/session";
import { positionsText } from "@/lib/positions";
import { Avatar } from "../../../ui";
import { PlayerFeedback, type Feedback } from "./feedback";
import { FormArrow, MarketCard, marketValues } from "@/lib/market";

// Perfil público dentro del equipo (cualquier miembro ve a cualquier jugador). Trofeos: solo los propios (RLS).
export default async function JugadorPage({ params }: PageProps<"/jugadores/[id]">) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const { supabase, player: me } = await requireMember();
  const [{ data: p }, { data: fb }, market] = await Promise.all([
    supabase.from("players").select("id,display_name,positions,avatar_path").eq("id", id).maybeSingle<Pick<Player, "id" | "display_name" | "positions" | "avatar_path">>(),
    supabase.rpc("player_feedback", { p_player: id }),
    marketValues(supabase),
  ]);
  if (!p) notFound();
  const urls = await signAvatars(supabase, [p.avatar_path]);
  return (
    <>
      <header className="flex items-center gap-3">
        <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={64} />
        <div className="min-w-0">
          <h1 className="flex items-center"><span className="truncate">{p.display_name}</span><FormArrow avg={market[p.id]?.form_avg} /></h1>
          {!!p.positions.length && <p className="text-sm text-muted">{positionsText(p.positions)}</p>}
        </div>
      </header>
      <MarketCard supabase={supabase} playerId={p.id} mv={market[p.id]} />
      <PlayerFeedback data={fb as Feedback | null} self={p.id === me.id} name={p.display_name} />
    </>
  );
}
