import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { Stories, type Wrapped } from "./stories";
import { wrappedAvailable } from "@/lib/wrapped-availability";
import Link from "next/link";

export default async function WrappedPage({ params }: PageProps<"/wrapped/[year]">) {
  const { year } = await params;
  if (!/^\d{4}$/.test(year)) notFound();
  const { supabase } = await requireMember();
  if (!(await wrappedAvailable(supabase, Number(year)))) return <section className="card"><h1>Wrapped aún no disponible</h1><p className="mt-2 text-sm text-muted">Estará disponible cuando termine la temporada, se jueguen todos los partidos y cierren las votaciones.</p><Link className="btn-ghost mt-3 inline-block" href="/perfil">Ir al perfil</Link></section>;
  const { data, error } = await supabase.rpc("season_wrapped", { p_year: Number(year) });
  if (error) throw new Error(`season_wrapped: ${error.message}`);
  if (!data) notFound();
  return <Stories w={data as Wrapped} />;
}
