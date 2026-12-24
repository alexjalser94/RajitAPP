"use client";

import { useState } from "react";
import { DIFFICULTY, RIVAL_LABEL, rewardText, type Mission } from "@/lib/missions";

// Sobre de la misión secreta (0095): solo llega la propia; se abre a demanda para no enseñarla por encima del hombro.
export function MissionEnvelope({ mission }: { mission: Mission }) {
  const [open, setOpen] = useState(false);
  const d = DIFFICULTY[mission.difficulty];
  return (
    <section className="card space-y-2 text-center" data-testid="mision-sobre">
      <p className="text-xs font-semibold tracking-widest text-muted">OPERACIÓN RAJITAPP</p>
      <p className="font-semibold">🕵️ Expediente confidencial</p>
      {open ? (
        <div className="space-y-1" data-testid="mision-abierta">
          <p className="text-lg font-extrabold">{mission.name}</p>
          <p>{mission.goal}</p>
          <p className="text-sm text-muted">Dificultad: {d.emoji} {d.label} · Recompensa: {rewardText(mission.reward, mission.xp)}</p>
          {mission.rival !== undefined && (
            <p className="text-sm text-muted" data-testid="mision-rival">
              {mission.rival?.reliable && mission.rival.pos ? `Rival: ${mission.rival.pos}.º clasificado${mission.rival.level ? ` · ${RIVAL_LABEL[mission.rival.level]}` : ""}` : "Clasificación no disponible"}
            </p>
          )}
          {mission.habitual != null && <p className="text-sm text-muted">Tu frecuencia habitual: {mission.habitual} %</p>}
          {mission.rival !== undefined && <p className="text-xs text-muted">La exigencia se adapta a tu historial.</p>}
          <p className="text-xs text-muted">No reveles tu objetivo. Se desclasifica al cerrar la votación.</p>
          <button type="button" className="btn-ghost min-h-11 w-full" onClick={() => setOpen(false)}>Cerrar el sobre</button>
        </div>
      ) : (
        <button type="button" className="btn min-h-11 w-full" onClick={() => setOpen(true)}>✉️ Abrir mi misión</button>
      )}
    </section>
  );
}
