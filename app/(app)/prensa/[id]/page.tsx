import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { issueLabel, type News } from "@/lib/press";
import { NewsCard } from "../news-card";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function NoticiaPage({ params }: PageProps<"/prensa/[id]">) {
  const { id } = await params;
  if (!UUID.test(id)) notFound();
  const { supabase } = await requireMember();
  const { data, error } = await supabase.rpc("press_news", { p_id: id });
  if (error) throw new Error(`press_news: ${error.message}`);
  if (!data) notFound();
  return (
    <>
      <Link href="/prensa" className="inline-flex min-h-11 items-center text-sm text-muted">← El Rajitas</Link>
      <NewsCard n={data as News} full />
      {(data as News).issue && <Link href={`/prensa?n=${(data as News).issue!.id}`} className="inline-flex min-h-11 items-center text-sm text-accent">Ver el ejemplar · {issueLabel({ ...(data as News).issue!, season_label: null })}</Link>}
    </>
  );
}
