// Contrato ficticio del jugador (0105). Sin efectos reales; sin imports para que lo cargue node --test.
export type Role = "patrimonio" | "franquicia" | "titular" | "pieza" | "rotacion" | "fondo" | "parche" | "transferible" | "cedido" | "revision" | "rescision";
export type Status = "observacion" | "vigente" | "intocable" | "vigilancia" | "revision" | "transferible" | "rehabilitado";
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
  patrimonio: "Patrimonio del club", franquicia: "Jugador franquicia", titular: "Titular indiscutible", pieza: "Pieza importante",
  rotacion: "Jugador de rotación", fondo: "Fondo de armario", parche: "Parche de emergencia", transferible: "Transferible",
  cedido: "Cedido a la grada", revision: "En revisión", rescision: "Rescisión simbólica",
};
export const STATUS: Record<Status, string> = {
  observacion: "En observación", vigente: "Contrato vigente", intocable: "Intocable", vigilancia: "En vigilancia",
  revision: "En revisión", transferible: "Transferible", rehabilitado: "Rehabilitado",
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
  intocable: ["Nota del club: ni con una oferta imposible."],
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
