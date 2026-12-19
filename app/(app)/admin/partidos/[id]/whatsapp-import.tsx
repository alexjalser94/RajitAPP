"use client";

import { useMemo, useState } from "react";
import { cleanMote, normalizeName, parseWhatsapp, resolve, type AliasRef, type PlayerRef, type Reason, type Resolved } from "@/lib/whatsapp";
import { ActionForm, type ActionState } from "../../../../ui";

const REASONS: Record<Reason, string> = { viaje: "✈️ Viaje", lesion: "🤕 Lesión", familia: "🍼 Familia", trabajo: "💼 Trabajo", otro: "Otro" };
const IGNORE = "ignore";
const CREATE = "create"; // perfil pendiente con el mote del WhatsApp (0060)

export function WhatsappImport({ action, players, aliases, playedOn, opponent, locked }: {
  action: (s: ActionState, f: FormData) => Promise<ActionState>;
  players: PlayerRef[];
  aliases: AliasRef[];
  playedOn: string; // YYYY-MM-DD
  opponent: string;
  locked: string[]; // en la alineación, asistió o DT: su ausencia se omite
}) {
  const [text, setText] = useState("");
  // Por nombre normalizado: jugador elegido (o IGNORE), alias (se recuerda salvo que se desmarque) y motivo editado.
  const [pick, setPick] = useState<Record<string, string>>({});
  const [remember, setRemember] = useState<Record<string, boolean>>({});
  const [reason, setReason] = useState<Record<string, Reason | "">>({});

  const parsed = useMemo(() => parseWhatsapp(text), [text]);
  const { entries, warnings: resWarnings } = useMemo(() => resolve(parsed.lines, players, aliases), [parsed, players, aliases]);
  const names = useMemo(() => Object.fromEntries(players.map((p) => [p.id, p.display_name])), [players]);
  const lockedSet = useMemo(() => new Set(locked), [locked]);

  const warnings = [...parsed.warnings, ...resWarnings];
  const h = parsed.header;
  const [, mm, dd] = playedOn.split("-").map(Number);
  if (h.day && h.month && (h.day !== dd || h.month !== mm)) warnings.push(`La fecha del mensaje (${h.day}/${h.month}) no coincide con el partido (${dd}/${mm}).`);
  if (h.opponent && !normalizeName(opponent).includes(normalizeName(h.opponent)) && !normalizeName(h.opponent).includes(normalizeName(opponent))) {
    warnings.push(`El rival del mensaje (${h.opponent}) no coincide con el partido (${opponent}).`);
  }

  // 🤷 cuenta como falta sin motivo salvo que el admin lo desmarque.
  const [skip, setSkip] = useState<Record<string, boolean>>({});
  const saved = entries.filter((e) => e.section !== "noreply" || !skip[e.norm]);
  // Sin perfil reconocido: por defecto se crea un perfil pendiente con el mote.
  const target = (e: Resolved) => (e.status === "ok" ? e.playerId : pick[e.norm] ?? (e.status === "unknown" && cleanMote(e.name) ? CREATE : null));
  const isPlayer = (id: string | null): id is string => !!id && id !== IGNORE && id !== CREATE;
  const pending = saved.filter((e) => !target(e)).length;

  const { json: payload, creating } = (() => {
    const seen = new Set<string>();
    const out: { player_id?: string; create_name?: string; status: "approved" | "absent" | "noreply"; reason: Reason | null }[] = [];
    // ✅, luego ❌, luego 🤷: si un jugador sale dos veces, gana la respuesta explícita.
    const rank = { in: 0, out: 1, noreply: 2 };
    for (const e of [...saved].sort((a, b) => rank[a.section] - rank[b.section])) {
      const id = target(e);
      const mote = id === CREATE ? cleanMote(e.name) : null;
      const key = mote ? `new:${mote.toLowerCase()}` : id;
      if (!key || id === IGNORE || seen.has(key)) continue;
      seen.add(key);
      out.push({ ...(mote ? { create_name: mote } : { player_id: id! }), status: e.section === "in" ? "approved" : e.section === "out" ? "absent" : "noreply", reason: e.section === "out" ? (reason[e.norm] ?? e.reason) || null : null });
    }
    const al = saved
      .filter((e) => e.status !== "ok" && remember[e.norm] !== false && isPlayer(pick[e.norm] ?? null) && e.norm.length <= 40)
      .map((e) => ({ alias: e.norm, player: pick[e.norm] }));
    return { json: JSON.stringify({ entries: out, aliases: al }), creating: out.filter((x) => x.create_name).length };
  })();

  const row = (e: Resolved, i: number) => {
    const id = target(e);
    const skipped = e.section !== "in" && isPlayer(id) && lockedSet.has(id);
    return (
      <li key={`${e.section}-${i}`} className="flex flex-wrap items-center gap-2 rounded-xl border border-line bg-sunken p-3 text-sm">
        <span className="min-w-0 flex-1">
          {e.name}
          {e.note && <span className="ml-1 text-xs text-muted">({e.note})</span>}
          {e.status === "ok" && e.playerId && names[e.playerId] !== e.name && <span className="ml-1 text-xs text-muted">→ {names[e.playerId]}</span>}
          {skipped && <span className="ml-1 text-xs text-danger">se omitirá (ya consta en la alineación)</span>}
        </span>
        {e.status !== "ok" && (
          <>
            <select aria-label={`Jugador para ${e.name}`} required value={id ?? ""} className="input w-auto min-w-0 max-w-full"
              onChange={(ev) => setPick({ ...pick, [e.norm]: ev.target.value })}>
              <option value="" disabled>{e.status === "ambiguous" ? "¿Cuál?" : "No reconocido"}</option>
              {cleanMote(e.name) && <option value={CREATE}>➕ Crear perfil pendiente con este mote</option>}
              <option value={IGNORE}>Descartar</option>
              {[...e.candidates.map((c) => players.find((p) => p.id === c)!), ...players.filter((p) => !e.candidates.includes(p.id))].map((p) => (
                <option key={p.id} value={p.id}>{p.display_name}</option>
              ))}
            </select>
            {isPlayer(id) && <label className="flex min-h-11 items-center gap-1 text-xs">
              <input type="checkbox" checked={remember[e.norm] !== false} onChange={(ev) => setRemember({ ...remember, [e.norm]: ev.target.checked })} />
              Ligar este mote al jugador
            </label>}
          </>
        )}
        {e.section === "noreply" && (
          <label className="flex items-center gap-1 text-xs">
            <input type="checkbox" checked={!!skip[e.norm]} onChange={(ev) => setSkip({ ...skip, [e.norm]: ev.target.checked })} />
            No marcar
          </label>
        )}
        {e.section === "out" && (
          <select aria-label={`Motivo de ${e.name}`} value={reason[e.norm] ?? e.reason ?? ""} className="input w-auto"
            onChange={(ev) => setReason({ ...reason, [e.norm]: ev.target.value as Reason | "" })}>
            <option value="">Sin motivo</option>
            {Object.entries(REASONS).map(([k, l]) => <option key={k} value={k}>{l}</option>)}
          </select>
        )}
      </li>
    );
  };

  const list = (s: Resolved["section"], title: string) => {
    const xs = entries.filter((e) => e.section === s);
    return !!xs.length && (
      <>
        <h3 className="font-heading mt-2 text-sm font-semibold">{title} ({xs.length})</h3>
        <ul className="flex flex-col gap-2">{xs.map(row)}</ul>
      </>
    );
  };

  return (
    <ActionForm action={action} className="flex flex-col gap-3">
      <label className="label !mb-0" htmlFor="wa-text">Pega aquí el mensaje de WhatsApp</label>
      <textarea id="wa-text" value={text} onChange={(e) => setText(e.target.value)} rows={6} maxLength={5000} className="input" />
      {(h.day || h.time || h.opponent || h.venue) && (
        <p className="text-xs text-muted">
          {h.day && h.month && `📅 ${h.day}/${h.month} `}{h.time && `⏰ ${h.time} `}{h.callTime && `(convocatoria ${h.callTime}) `}
          {h.opponent && `⚽ ${h.opponent} `}{h.venue && `📍 ${h.venue}`}
        </p>
      )}
      {!!warnings.length && (
        <ul className="flex flex-col gap-1 rounded-xl bg-danger-bg p-3 text-xs text-danger">{warnings.map((w, i) => <li key={i}>⚠️ {w}</li>)}</ul>
      )}
      {list("in", "✅ Apuntados")}
      {list("out", "❌ No pueden")}
      {list("noreply", "🤷 Sin respuesta (se marcarán como falta sin motivo)")}
      {entries.some((e) => e.section === "noreply") && <p className="text-xs text-muted">Quien luego juegue se corrige confirmando su asistencia.</p>}
      {creating > 0 && (
        <p role="status" className="rounded-xl border border-line bg-sunken p-3 text-sm">
          ➕ Se crearán {creating} perfil{creating > 1 ? "es" : ""} pendiente{creating > 1 ? "s" : ""}: aparecerán en la app con su mote y cada uno podrá reclamarlo al darse de alta.
        </p>
      )}
      <input type="hidden" name="payload" value={payload} />
      {!!text.trim() && (
        <button className="btn w-full" disabled={!saved.length || pending > 0}>
          {pending > 0 ? `Resuelve ${pending} nombre${pending > 1 ? "s" : ""}` : "Aplicar convocatoria"}
        </button>
      )}
    </ActionForm>
  );
}
