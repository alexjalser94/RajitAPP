import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { normalizePositions } from "@/lib/positions";
import { ATTR_LABELS, EDITIONS, RARITIES, SOON_EDITIONS, compareCards, editionBackground, editionFamily, editionInfo, type CardAlbum, type PlayerCard } from "@/lib/cards";
import { PlayerCardView } from "@/lib/player-card";
import { ActionForm } from "../../../ui";
import { setCardDisplay } from "./actions";

const UUID = /^[0-9a-f-]{36}$/i;
const fmtDate = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString("es-ES", { day: "numeric", month: "short", year: "numeric" });

// Álbum de cartas (0094): ediciones desbloqueadas, siluetas pendientes, filtro por rareza y comparador (?vs=).
// Con ?de= es la colección de otro jugador, en solo lectura.
export default async function CartasPage({ searchParams }: PageProps<"/perfil/cartas">) {
  const sp = await searchParams;
  const rar = typeof sp.r === "string" && RARITIES.some((r) => r.key === sp.r) ? sp.r : null;
  let vs = typeof sp.vs === "string" && UUID.test(sp.vs) ? sp.vs : null;
  const fam = sp.f === "fifa" || sp.f === "originals" ? sp.f : null;
  const season = typeof sp.t === "string" ? sp.t : null;
  const { supabase, player: me_ } = await requireMember();
  const de = typeof sp.de === "string" && UUID.test(sp.de) && sp.de !== me_.id ? sp.de : null;
  let player: Pick<typeof me_, "id" | "display_name" | "positions" | "avatar_path"> = me_;
  if (de) {
    vs = null;
    const { data, error } = await supabase.from("players").select("id,display_name,positions,avatar_path").eq("id", de).maybeSingle<typeof player>();
    if (error) throw new Error(`players: ${error.message}`);
    if (!data) notFound();
    player = data;
  }
  const [{ data: mine }, { data: album }, other, { data: camp }] = await Promise.all([
    supabase.rpc("player_card", { p_player: player.id }),
    supabase.rpc("card_album", { p_player: player.id }),
    vs ? Promise.all([
      supabase.rpc("player_card", { p_player: vs }),
      supabase.from("players").select("display_name,positions,avatar_path").eq("id", vs).maybeSingle<{ display_name: string; positions: string[] | null; avatar_path: string | null }>(),
    ]) : null,
    de ? { data: null } : supabase.rpc("my_card_campaign"),
  ]);
  const pendingVotes = ((camp as { targets: { done: boolean }[] } | null)?.targets ?? []).some((t) => !t.done);
  const me = mine as PlayerCard | null;
  const a = (album as CardAlbum | null) ?? { editions: [], pending: [] };
  const seasons = [...new Set(a.editions.map((e) => e.season))];
  const eds = a.editions.filter((e) => (!rar || e.rarity === rar) && (!fam || (e.family ?? editionFamily(e.edition)) === fam) && (!season || e.season === season));
  const href = (o: { r?: string | null; f?: string | null; t?: string | null }) => {
    const q = new URLSearchParams();
    for (const [k, v] of Object.entries({ de, r: rar, f: fam, t: season, ...o })) if (v) q.set(k, v);
    return `/perfil/cartas${q.size ? `?${q}` : ""}`;
  };
  const shown = a.editions.some((e) => e.visible);
  const myPos = normalizePositions(player.positions)[0] ?? null;
  const oc = other?.[0].data as PlayerCard | null | undefined;
  const op = other?.[1].data;
  const urls = await signAvatars(supabase, [player.avatar_path, op?.avatar_path]);
  const myPhoto = urls[player.avatar_path ?? ""];
  const cmp = me && oc ? compareCards(me, oc) : null;
  return (
    <>
      <header>
        <h1>{de ? `Cartas de ${player.display_name}` : "Mis cartas"}</h1>
        <p className="text-sm text-muted">Media y atributos salen de {de ? "sus" : "tus"} notas, chapas, premios y forma (solo votaciones cerradas).</p>
        {pendingVotes && <Link href="/cartas/valorar" className="btn inline-flex min-h-11 items-center">Valorar a tus compañeros</Link>}
        {de && <Link href={`/jugadores/${de}`} className="inline-flex min-h-11 items-center text-sm text-accent underline">Volver a su ficha</Link>}
      </header>
      {me?.display_invalid && <p role="status" className="card border-brand text-sm">Tu carta visible ya no está en tu colección: se muestra la carta base.</p>}
      {me && <PlayerCardView name={player.display_name} position={myPos} card={me} photo={myPhoto} />}

      {vs && (
        <section className="card space-y-2" data-testid="comparador">
          <h2 className="font-semibold">Comparador</h2>
          {!me || !oc || !op ? <p className="text-sm text-muted">Ese jugador no tiene carta.</p> : (
            <>
              <div className="flex justify-center gap-2">
                <PlayerCardView small name={player.display_name} position={myPos} card={me} photo={myPhoto} />
                <PlayerCardView small name={op.display_name} position={normalizePositions(op.positions)[0] ?? null} card={oc} photo={urls[op.avatar_path ?? ""]} />
              </div>
              {!cmp ? <p className="text-sm text-muted">Una carta es de portero y la otra de campo: sus atributos no se comparan.</p> : (
                <ul className="space-y-1 text-sm">
                  {cmp.map((x) => (
                    <li key={x.key} className="grid grid-cols-[3rem_1fr_2rem_1fr] items-center gap-1" data-testid="comparador-fila">
                      <span title={ATTR_LABELS[x.key]} className="font-semibold">{x.key}</span>
                      <span className="flex justify-end"><span className="h-2 rounded bg-brand" style={{ width: `${x.a}%` }} /></span>
                      <span className="text-center font-mono text-xs">{x.a}·{x.b}</span>
                      <span><span className="block h-2 rounded bg-line-strong" style={{ width: `${x.b}%` }} /></span>
                    </li>
                  ))}
                </ul>
              )}
            </>
          )}
        </section>
      )}

      <section className="card space-y-3" data-testid="album">
        <h2 className="font-semibold">Álbum · {new Set(a.editions.map((e) => e.edition)).size} de {EDITIONS.filter((e) => !e.soon).length} tipos</h2>
        <nav className="flex flex-wrap gap-1 text-xs" aria-label="Filtrar por familia">
          <Link href={href({ f: null })} className={`chip ${!fam ? "font-bold" : ""}`}>Todas</Link>
          <Link href={href({ f: "fifa" })} className={`chip ${fam === "fifa" ? "font-bold" : ""}`}>Especiales</Link>
          <Link href={href({ f: "originals" })} className={`chip ${fam === "originals" ? "font-bold" : ""}`}>RajitAPP Originals</Link>
        </nav>
        {seasons.length > 1 && (
          <nav className="flex flex-wrap gap-1 text-xs" aria-label="Filtrar por temporada">
            <Link href={href({ t: null })} className={`chip ${!season ? "font-bold" : ""}`}>Todas las temporadas</Link>
            {seasons.map((t) => <Link key={t} href={href({ t })} className={`chip ${season === t ? "font-bold" : ""}`}>{t}</Link>)}
          </nav>
        )}
        <nav className="flex flex-wrap gap-1 text-xs" aria-label="Filtrar por rareza">
          <Link href={href({ r: null })} className={`chip ${!rar ? "font-bold" : ""}`}>Cualquier rareza</Link>
          {RARITIES.map((r) => <Link key={r.key} href={href({ r: r.key })} className={`chip ${rar === r.key ? "font-bold" : ""}`}>{r.label}</Link>)}
        </nav>
        {!de && shown && (
          <ActionForm action={setCardDisplay.bind(null, null, null)}>
            <button className="btn-ghost min-h-11">Mostrar carta base</button>
          </ActionForm>
        )}
        {eds.length === 0 ? <p className="text-sm text-muted">Aún no hay cartas especiales{rar ? " de esa rareza" : ""}.</p> : (
          <ul className="grid grid-cols-2 justify-items-center gap-3">
            {eds.map((e) => (
              <li key={`${e.edition}-${e.match_id}`} className="space-y-1 text-center" data-testid="edicion">
                <PlayerCardView small name={player.display_name} position={myPos} card={{ ...e, version: me?.version }} edition={e.edition} photo={myPhoto} />
                <p className="text-[11px] text-muted">{e.visible && <strong>★ Visible · </strong>}{e.jornada ? `J${e.jornada} · ` : ""}{fmtDate(e.played_on)} · {e.season}{e.legacy && " · Carta anterior a v2"}</p>
                {!de && !e.visible && (
                  <ActionForm action={setCardDisplay.bind(null, e.edition, e.match_id)}>
                    <button className="btn-ghost min-h-11 text-xs">Mostrar en mi perfil</button>
                  </ActionForm>
                )}
              </li>
            ))}
          </ul>
        )}
        <h3 className="text-sm font-semibold">Por desbloquear</h3>
        <ul className="grid grid-cols-2 gap-2 text-xs">
          {[...a.pending.map((k) => editionInfo(k)).filter((e) => !!e), ...EDITIONS.filter((e) => e.soon)].filter((e) => !fam || editionFamily(e.key) === fam).map((e) => (
            <li key={e.key} className="relative overflow-hidden rounded-xl border border-dashed border-line p-2 text-center text-muted" data-testid="silueta">
              {/* eslint-disable-next-line @next/next/no-img-element -- fondo estático atenuado */}
              <img src={editionBackground(e.key)} alt={`Fondo de la edición ${e.label}`} width={512} height={768} loading="lazy" decoding="async"
                className={`mx-auto aspect-[2/3] w-24 object-contain ${e.soon ? "opacity-50" : "opacity-30 grayscale"}`} />
              <span aria-hidden className="absolute inset-x-0 top-[22%] text-2xl">🔒</span>
              <strong>{e.emoji} {e.label}</strong>
              <br />{e.how}{e.soon && " · próximamente"}
            </li>
          ))}
        </ul>
        <p className="text-xs text-muted">Próximamente: {SOON_EDITIONS.join(", ")}.</p>
      </section>
    </>
  );
}
