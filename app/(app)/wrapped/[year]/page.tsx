import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { Stories, type Wrapped } from "./stories";

export default async function WrappedPage({ params }: PageProps<"/wrapped/[year]">) {
  const { year } = await params;
  if (!/^\d{4}$/.test(year)) notFound();
  const { supabase } = await requireMember();
  const { data } = await supabase.rpc("season_wrapped", { p_year: Number(year) });
  if (!data) notFound();
  return <Stories w={data as Wrapped} />;
}
