// Contrato ficticio del jugador (0105, v2 en 0127). Sin efectos reales; sin imports para que lo cargue node --test.
export type Role = "patrimonio" | "franquicia" | "titular" | "pieza" | "rotacion" | "fondo" | "parche" | "transferible" | "cedido" | "revision" | "rescision";
export type Status = "observacion" | "vigente" | "intocable" | "vigilancia" | "revision" | "transferible" | "rehabilitado" | "intransferible" | "plena_confianza" | "ultima_oportunidad" | "rescision_recomendada";
export type EventType = "emitido" | "rol" | "estado" | "rehabilitado" | "mejora" | "renovado_objetivos" | "balon_oro" | "balon_plomo" | "vitalicio" | "archivado";
export type ContractEvent = { type: EventType; jornada: number | null; played_on: string | null; old_role: Role | null; new_role: Role | null; old_status: Status | null; new_status: Status | null; ref: string | null };
export type Contract = {
  season: { id: number; label: string } | null; // null sin temporada actual
  issued: { jornada: number | null; played_on: string | null } | null; // null en observación (sin evento 'emitido')
  updated: { jornada: number | null; played_on: string | null } | null; // null sin partidos válidos
  clause_multiplier: number; value_at_update: number | null; confidence: number | null; trend: number | null;
  role: Role | null; status: Status | null; lifetime: boolean;
  goals: { completed: number; valid: number } | null;
  components?: null | { n: number | null; f: number | null; m: number | null; a: number | null };
  history: ContractEvent[];
  archive: { season: number; label: string | null; role: Role | null; status: Status | null; confidence: number | null; value: number | null; clause: number | null }[];
};

export const ROLE: Record<Role, string> = {
  patrimonio: "Patrimonio de la humanidad", franquicia: "Jugador franquicia", titular: "Titular indiscutible", pieza: "Pieza importante",
  rotacion: "Jugador de rotación", fondo: "Fondo de armario", parche: "Parche de emergencia", transferible: "Proyecto en revisión",
  cedido: "Cedido al municipal", revision: "Expediente deportivo crítico", rescision: "Milagro pendiente",
};
export const STATUS: Record<Status, string> = {
  observacion: "En evaluación inicial", vigente: "Contrato vigente", intransferible: "Intransferible", intocable: "Intocable",
  plena_confianza: "Plena confianza", vigilancia: "En observación", revision: "Expediente abierto", ultima_oportunidad: "Última oportunidad",
  transferible: "Transferible", rescision_recomendada: "Rescisión recomendada", rehabilitado: "Rehabilitado",
};
export const EVENT: Record<EventType, string> = {
  emitido: "Contrato emitido", rol: "Cambio de rol", estado: "Cambio de estado", rehabilitado: "Rehabilitación", mejora: "Mejora de contrato",
  renovado_objetivos: "Renovado por objetivos", balon_oro: "Balón de Oro", balon_plomo: "Balón de Plomo", vitalicio: "Contrato vitalicio", archivado: "Contrato archivado",
};

/** "J12" / "MM-DD" de un hito del contrato; `vacío` si no existe o no trae fecha. */
export const jornadaLabel = (x: { jornada: number | null; played_on: string | null } | null, vacío: string) =>
  !x ? vacío : x.jornada ? `J${x.jornada}` : x.played_on ? x.played_on.slice(5) : vacío;

/** Cláusula ficticia: valor × multiplicador, nunca negativa, 2 decimales. */
export const clause = (value: number, mult: number) => Math.round(Math.max(0, Number(value)) * Number(mult) * 100) / 100;

const REPORT: Partial<Record<Status, string[]>> & { _role: Partial<Record<Role, string>> } = {
  _role: {
    patrimonio: "El club estudia levantarle una estatua en el vestuario.",
    franquicia: "La directiva ya habla de él como cara visible del proyecto.",
    transferible: "El club escucha ofertas, aunque nadie ha llamado.",
    cedido: "La grada lo acoge con los brazos abiertos.",
    rescision: "La oficina deportiva redacta el finiquito con pulso firme.",
  },
  intransferible: ["Nota del club: ni se escuchan ofertas ni se coge el teléfono."],
  intocable: ["Nota del club: ni con una oferta imposible."],
  plena_confianza: ["Nota del club: la directiva duerme tranquila."],
  ultima_oportunidad: ["Nota del club: queda una bala en la recámara."],
  rescision_recomendada: ["Nota del club: el informe recomienda rescindir, en broma y sin efectos."],
  vigilancia: ["Nota del club: la directiva sigue sus pasos con atención."],
  revision: ["Nota del club: el contrato pasa por la mesa de la oficina deportiva."],
  transferible: ["Nota del club: el despacho abre la puerta, por si acaso."],
  rehabilitado: ["Nota del club: vuelve a ganarse la confianza de la directiva."],
  observacion: ["Nota del club: todavía hay pocos partidos para valorar."],
  vigente: ["Nota del club: todo en orden en la oficina deportiva."],
};
/** Nota humorística del club; solo del estado y el rol, sin referencias a salud ni a personas. */
export function report(status: Status, role: Role | null): string {
  return (role && REPORT._role[role]) || REPORT[status]?.[0] || "";
}

// Renovación anual ficticia (0129). El catálogo de tipos se repite en el CHECK de contract_offers.
export const OFFER = {
  blindado: "Contrato blindado", estrella: "Contrato de estrella", confianza: "Contrato de confianza", estandar: "Contrato estándar",
  observacion: "Contrato en observación", prueba: "Contrato de prueba", ultima_oportunidad: "Contrato de última oportunidad",
  supervivencia: "Contrato de supervivencia", practicas: "Contrato en prácticas",
} as const;
export type OfferType = keyof typeof OFFER;
export type ContractOffer = { season: string; next: string | null; signed: OfferType | null; active: boolean } & (
  | { own: false }
  | {
      own: true; id: string; type: OfferType; r: number | null; status: "pending" | "accepted" | "rejected" | "expired"; expires_at: string;
      components: { s: number | null; o: number | null; f: number | null; a: number | null; o_done: number | null; o_valid: number | null; reduced: boolean; awards: string[] };
    }
);
const AWARD: Record<string, string> = { balon_oro: "Balón de Oro", balon_plata: "Balón de Plata", balon_bronce: "Balón de Bronce", revelacion: "Futbolista Revelación", balon_plomo: "Balón de Plomo" };

/** Líneas del informe privado: indica también lo no evaluable. */
export function offerReasons(o: Extract<ContractOffer, { own: true }>): string[] {
  const c = o.components;
  const n = (v: number | null) => (v == null ? "no evaluable" : String(Math.round(Number(v))));
  return [
    `Puntuación anual R: ${n(o.r)}`,
    `Rendimiento: ${n(c.s)} · Forma: ${n(c.f)} · Asistencia: ${n(c.a)}`,
    `Objetivos: ${c.o_valid ? `${c.o_done} de ${c.o_valid} cumplidos` : "no evaluables"}`,
    ...(c.reduced ? ["Muestra reducida: sin partidos suficientes para un tipo extremo."] : []),
    ...(c.awards.length ? [`Premios: ${c.awards.map((k) => AWARD[k] ?? k).join(", ")}`] : []),
  ];
}
