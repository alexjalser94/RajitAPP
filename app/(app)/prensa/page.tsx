import Link from "next/link";
import { requireMember } from "@/lib/session";
import type { MyInterview, News } from "@/lib/press";
import { NewsCard } from "./news-card";
import { InterviewForm } from "./press-ui";

const PAGE = 20;

// El Rajitas (0096): noticias derivadas solo de resultados cerrados; textos de plantilla (lib/press.ts).
export default async function PrensaPage({ searchParams }: PageProps<"/prensa">) {
  const sp = await searchParams;
  const page = Math.max(0, Number(sp.p ?? 0) || 0);
  const { supabase } = await requireMember();
  const [{ data }, { data: ivs }] = await Promise.all([
    supabase.rpc("press_feed", { p_limit: PAGE, p_offset: page * PAGE }),
    supabase.rpc("my_press_interviews"),
  ]);
  const news = (data ?? []) as News[];
  const pending = ((ivs ?? []) as MyInterview[]).filter((i) => i.status === "pending");
  return (
    <>
      <h1 className="font-serif">El Rajitas</h1>
      <p className="-mt-2 text-sm text-muted">Mucho fútbol, poco talento.</p>
      {pending.map((iv) => <InterviewForm key={iv.id} iv={iv} />)}
      {!news.length && <p className="card text-muted" data-testid="prensa-vacia">Sin noticias: la redacción espera a que cierre la votación.</p>}
      {news.map((n) => <NewsCard key={n.id} n={n} />)}
      <div className="flex justify-between text-sm">
        {page > 0 ? <Link href={`/prensa?p=${page - 1}`}>← Más recientes</Link> : <span />}
        {news.length === PAGE && <Link href={`/prensa?p=${page + 1}`}>Anteriores →</Link>}
      </div>
    </>
  );
}
