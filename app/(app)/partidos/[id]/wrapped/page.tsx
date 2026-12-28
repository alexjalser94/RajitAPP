import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { MatchStories, type MatchWrapped } from "./stories";
import { getRajada } from "../rajada";

export default async function MatchWrappedPage({ params }: PageProps<"/partidos/[id]/wrapped">) {
  const { id } = await params;
  const { supabase } = await requireMember();
  const { data, error } = await supabase.rpc("match_wrapped", { p_match: id });
  // 22P02: el id de la URL no es un uuid; sigue siendo "no encontrado".
  if (error && error.code !== "22P02") throw new Error(`match_wrapped: ${error.message}`);
  const w = data as MatchWrapped | null;
  if (!w) notFound();
  const urls = await signAvatars(supabase, w.players.map((p) => p.avatar_path));
  const avatars = Object.fromEntries(w.players.map((p) => [p.player_id, urls[p.avatar_path ?? ""]]));
  return <MatchStories id={id} w={w} avatars={avatars} rajada={await getRajada(supabase, id)} />;
}
