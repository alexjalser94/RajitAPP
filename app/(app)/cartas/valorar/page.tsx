import Link from "next/link";
import { requireMember } from "@/lib/session";
import { VoteForm, type VoteTarget } from "./vote-form";

type Campaign = { campaign_id: string; closes_at: string; complementary: boolean; targets: (VoteTarget & { done: boolean })[] };

// Valoración inicial de cartas (0112): una pantalla por compañero. Nunca se muestra cuántos han votado.
export default async function ValorarPage() {
  const { supabase, player } = await requireMember();
  const { data, error } = await supabase.rpc("my_card_campaign");
  if (error) console.error("my_card_campaign:", error.message);
  const c = data as Campaign | null;
  return (
    <>
      <header>
        <h1>Valorar cartas</h1>
        <p className="text-sm text-muted">Tus puntuaciones individuales son privadas: nadie sabe quién puso qué.</p>
      </header>
      {!c ? (
        <section className="card space-y-2">
          <p className="text-sm text-muted">Ahora mismo no hay ninguna valoración de cartas abierta para ti.</p>
          <Link href="/perfil/cartas" className="inline-flex min-h-11 items-center text-sm text-accent underline">Volver a mis cartas</Link>
        </section>
      ) : (
        <VoteForm player={player.id} campaign={c.campaign_id} closesAt={c.closes_at} complementary={c.complementary} targets={c.targets} />
      )}
    </>
  );
}
