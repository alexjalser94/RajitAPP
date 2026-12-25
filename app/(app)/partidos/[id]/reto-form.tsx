"use client";

import { useRef, useState } from "react";
import { ActionForm, type ActionState } from "../../../ui";
import {
  FLOOR_TEXT, MIN_RATINGS_TEXT, MODALITIES, OPEN_MODALITIES, REPORT_MODALITIES, STAKES, compareEdge, compareLabel, countsBadges, modalityLabel,
  type ChallengeRival, type CompareRow, type Modality, type Rematch,
} from "@/lib/challenges";
import { fmtEur } from "@/lib/market";

// Formulario de reto con vista previa. La validación real (valor suficiente, elegibilidad) es de la RPC.
export function RetoForm({ action, compare, rivals, rematches }: {
  action: (s: ActionState, f: FormData) => Promise<ActionState>;
  compare: (rival: string) => Promise<CompareRow[] | null>;
  rivals: ChallengeRival[];
  rematches: Rematch[];
}) {
  const [receiver, setReceiver] = useState("");
  const [picked, setPicked] = useState<Modality>("paquetes");
  const [stake, setStake] = useState(1);
  const [parent, setParent] = useState("");
  const [rows, setRows] = useState<CompareRow[] | null | "loading">("loading");
  const wanted = useRef("");
  async function chooseRival(id: string) {
    setReceiver(id);
    setParent("");
    setRows("loading");
    wanted.current = id;
    const r = await compare(id).catch(() => null);
    // Si mientras tanto se eligió otro rival, esta respuesta ya no vale.
    if (wanted.current === id) setRows(r);
  }
  function rematch(r: Rematch) {
    void chooseRival(r.rival_id);
    setPicked(r.modality as Modality);
    setStake(r.stake);
    setParent(r.id);
  }
  // Con rival elegido, solo las modalidades posibles entre los dos.
  const rival = rivals.find((r) => r.id === receiver);
  const options = OPEN_MODALITIES.filter((k) => rival?.modalities?.includes(k) ?? true);
  const modality = options.includes(picked) ? picked : "paquetes";
  return (
    <ActionForm action={action} className="mt-3 space-y-3">
      {rematches.map((r) => {
        const loser = rivals.find((x) => x.id === r.rival_id);
        return loser && (
          <button key={r.id} type="button" aria-pressed={parent === r.id} onClick={() => rematch(r)} className="btn btn-ghost min-h-11 w-full" data-testid="revancha">
            Pedir la revancha a {loser.display_name}{r.jornada ? ` (J${r.jornada})` : ""} · {fmtEur(r.stake)}
          </button>
        );
      })}
      <input type="hidden" name="parent" value={parent} />
      {parent && <p className="text-xs text-muted">¿Quieres recuperar lo que has perdido o acabar de hundirte? Puedes cambiar la modalidad y el importe.</p>}
      <div>
        <label htmlFor="reto-receiver" className="label">Rival</label>
        <select id="reto-receiver" name="receiver" required value={receiver} onChange={(e) => void chooseRival(e.target.value)} className="input">
          <option value="" disabled>Elige rival…</option>
          {rivals.map((r) => <option key={r.id} value={r.id}>{r.display_name}</option>)}
        </select>
      </div>
      <div>
        <label htmlFor="reto-modality" className="label">Modalidad</label>
        <select id="reto-modality" name="modality" value={modality} onChange={(e) => setPicked(e.target.value as Modality)} className="input">
          {options.map((k) => <option key={k} value={k}>{modalityLabel(k)}</option>)}
        </select>
        <p className="mt-1 text-xs text-muted">{MODALITIES[modality].desc}{!rival && " Las de posición o histórico dependen del rival."}</p>
        {!REPORT_MODALITIES.includes(modality) && <p className="mt-1 text-xs text-muted">{MIN_RATINGS_TEXT}</p>}
      </div>
      {rival && <Comparison rows={rows} modality={modality} rival={rival.display_name} />}
      <div>
        <label htmlFor="reto-stake" className="label">Importe</label>
        <select id="reto-stake" name="stake" value={stake} onChange={(e) => setStake(Number(e.target.value))} className="input">
          {STAKES.map(([v, n]) => <option key={v} value={v}>{fmtEur(v)} · {n}</option>)}
        </select>
      </div>
      <p className="rounded-[var(--me-radius-sm)] bg-raised p-3 text-sm" data-testid="reto-preview">
        Si ganas, +{fmtEur(stake)}; si pierdes, −{fmtEur(stake)}; si empatáis, nada. {FLOOR_TEXT} Valor de mercado ficticio.
      </p>
      <button className="btn min-h-11 w-full">Enviar reto</button>
    </ActionForm>
  );
}

const num = (v: number) => Number(v).toLocaleString("es-ES", { maximumFractionDigits: 2 });
const TREND: Record<string, string> = { "1": "↗ subiendo", "0": "→ estable", "-1": "↘ bajando" };

// Medias recientes ya públicas. Orientativa: no es la fórmula del reto.
function Comparison({ rows, modality, rival }: { rows: CompareRow[] | null | "loading"; modality: Modality; rival: string }) {
  const box = "rounded-[var(--me-radius-sm)] border border-line p-3 text-sm";
  if (rows === "loading") return <p className={`${box} text-muted`} role="status">Cargando comparativa…</p>;
  if (!rows) return <p className={`${box} text-muted`} role="status">No se pudo cargar la comparativa. Puedes retar igualmente.</p>;
  const me = rows.find((r) => r.modality === modality && r.mine);
  const other = rows.find((r) => r.modality === modality && !r.mine);
  const edge = me && other && compareEdge(me, other);
  const line = (name: string, r?: CompareRow) => (
    <p>{name}: {r ? <><strong>{num(r.media)}</strong> <span className="text-xs text-muted">{TREND[r.trend]} · {r.n} partidos</span></> : <span className="text-muted">Sin histórico suficiente</span>}</p>
  );
  return (
    <div className={box} data-testid="reto-comparativa">
      <p className="text-xs text-muted">{compareLabel(modality)} · últimos 5 partidos de la temporada</p>
      {line("Tú", me)}
      {line(rival, other)}
      {edge && <p className="mt-1">{edge === "me" ? "Partes con ventaja." : `⚠ ${rival} parte con ventaja.`}</p>}
      <p className="mt-1 text-xs text-muted">Orientativo: no decide el reto.{countsBadges(modality) && " Las chapas dependen de cuánta gente vota en cada partido."}</p>
    </div>
  );
}
