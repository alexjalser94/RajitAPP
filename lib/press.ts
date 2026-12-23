// Sala de prensa «El Rajitas» (0096). Sin IA ni texto inventado: plantillas fijas con datos públicos;
// la variante sale de un hash estable del event_key (misma noticia = mismo titular en cada carga).
import type { Reactions } from "./reactions";

export type Award = "mvp" | "dandy" | "vaya_dia";
export type Interview = { player_id: string; name: string; question_key: Award; status: "pending" | "answered" | "declined" | "expired"; answer: string | null };
export type News = {
  id: string;
  event_key: string;
  kind: "portada" | "mercado" | "reto" | "mision";
  match_id: string | null;
  params: Record<string, unknown>;
  revision: number;
  status: string;
  played_on: string | null;
  jornada: number | null;
  players: Record<string, string>;
  reactions: Reactions;
  interviews: Interview[] | null;
};
export type MyInterview = { id: string; match_id: string; opponent: string; played_on: string; question_key: Award; status: Interview["status"]; answer: string | null; deadline: string };

export const SECTION: Record<News["kind"], string> = { portada: "Portada", mercado: "Mercado", reto: "Cara a cara", mision: "Misiones" };

export const QUESTION: Record<Award, string> = {
  mvp: "¿Qué se siente al ser el MVP de la jornada?",
  dandy: "Dandy del partido: ¿qué rescatarías de la actuación colectiva?",
  vaya_dia: "Te llevas el ¡Vaya día!: ¿qué explicación tienes para esta jornada?",
};
export const NO_COMMENT = "El jugador ha decidido no atender a los medios de comunicación.";

// FNV-1a de 32 bits: estable entre servidor, cliente y despliegues.
export function stableHash(s: string) {
  let h = 0x811c9dc5;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h;
}
export const pick = <T,>(key: string, list: readonly T[]) => list[stableHash(key) % list.length];

const num = (v: unknown, d = 2) => Number(v).toLocaleString("es-ES", { minimumFractionDigits: d, maximumFractionDigits: d });
const eur = (v: unknown) => `${Number(v).toLocaleString("es-ES", { maximumFractionDigits: 2 })} €`;
type P = { id: string; avg?: number | null; delta?: number };

// modalityLabel (lib/challenges.ts) se inyecta para que este módulo no tenga imports y lo cargue node --test.
export function headline(n: News, modalityLabel: (k: string) => string = (k) => k): { title: string; body: string[] } {
  const p = n.params;
  const who = (id: unknown) => n.players[String(id)] ?? "Alguien";
  if (n.kind === "portada") {
    const gf = Number(p.gf ?? 0), ga = Number(p.ga ?? 0);
    const tone = gf > ga ? (gf - ga >= 3 ? "paliza" : "win") : gf < ga ? (ga - gf >= 5 ? "desastre" : "loss") : "draw";
    const titles = {
      paliza: ["¡Exhibición! Esto no se veía ni en la tele", "Rodillo rajita", "Fiesta en el vestuario"],
      win: ["Victoria con sufrimiento incluido", "Tres puntos y a casa", "Ganar feo también cuenta"],
      draw: ["Ni fu ni fa", "Empate y abrazos tibios", "Reparto de puntos y de culpas"],
      loss: ["Derrota y a otra cosa", "Hoy no era el día", "El fútbol es así (de cruel)"],
      desastre: ["¡Que pare esto, que me bajo!", "Tarde de capucha y al bus", "Noche negra en el vestuario"],
    }[tone];
    const aw = (p.awards ?? {}) as Partial<Record<Award, P>>;
    const body = [`RajitAPP ${gf}–${ga} ${String(p.opponent ?? "")}${p.jornada ? ` · Jornada ${p.jornada}` : ""}.`];
    if (aw.mvp) body.push(`${who(aw.mvp.id)}, MVP${aw.mvp.avg != null ? ` (${num(aw.mvp.avg)})` : ""}.`);
    if (aw.dandy) body.push(`${who(aw.dandy.id)}, Dandy${aw.dandy.avg != null ? ` (${num(aw.dandy.avg)})` : ""}.`);
    if (aw.vaya_dia) body.push(`${who(aw.vaya_dia.id)} se lleva el ¡Vaya día!${aw.vaya_dia.avg != null ? ` (${num(aw.vaya_dia.avg)})` : ""}.`);
    return { title: pick(n.event_key, titles), body };
  }
  if (n.kind === "mercado") {
    const up = p.up as P | null, down = p.down as P | null;
    const body: string[] = [];
    if (up) body.push(`${who(up.id)} se revaloriza ${eur(up.delta)}.`);
    if (down) body.push(`${who(down.id)} cae ${eur(Math.abs(Number(down.delta)))}.`);
    const title = down && !up
      ? pick(n.event_key, [`${who(down.id)}, en números rojos`, `De producto premium a liquidación`, `Desplome en el parqué de ${who(down.id)}`])
      : pick(n.event_key, [`${who(up!.id)} cotiza al alza`, `Lluvia de euros para ${who(up!.id)}`, `El mercado se rinde a ${who(up!.id)}`]);
    return { title, body };
  }
  if (n.kind === "reto") {
    const label = modalityLabel(String(p.modality ?? ""));
    if (p.state === "draw") {
      return { title: pick(n.event_key, ["Tablas en el cara a cara", "Nadie cede en el duelo"]), body: [`${who(p.a)} y ${who(p.b)} empatan su reto (${label}, ${eur(p.stake)}).`] };
    }
    const loser = String(p.winner) === String(p.a) ? p.b : p.a;
    return {
      title: pick(n.event_key, [`${who(p.winner)} gana el cara a cara`, `${who(p.winner)} cobra la apuesta`, `Duelo resuelto: manda ${who(p.winner)}`]),
      body: [`${who(p.winner)} se impone a ${who(loser)} (${label}) y se embolsa ${eur(p.stake)}.`],
    };
  }
  const id = Object.keys(n.players)[0];
  return {
    title: pick(n.event_key, ["Ni Tom Cruise se habría atrevido", "Misión legendaria cumplida", "Expediente desclasificado"]),
    body: [`${who(id)} completa una misión legendaria: +${eur(p.reward)} y ${String(p.xp ?? 0)} XP.`],
  };
}
