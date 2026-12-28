// Sala de prensa «El Rajitas» (0096). Sin IA ni texto inventado: plantillas fijas con datos públicos;
// la variante sale de un hash estable del event_key (misma noticia = mismo titular en cada carga).
import type { Reactions } from "./reactions";
import { prestigeLabel, rankLabel } from "./xp.ts";

export type Award = "mvp" | "dandy" | "vaya_dia";
export type Interview = { player_id: string; name: string; question_key: Award; status: "pending" | "answered" | "declined" | "expired"; answer: string | null };
export type News = {
  id: string;
  event_key: string;
  kind: "portada" | "mercado" | "reto" | "mision" | "mensual" | "museo" | "objetivo" | "gala" | "contrato" | "record" | "forma" | "humo" | "adn" | "xp" | "trofeo" | "rajada";
  match_id: string | null;
  params: Record<string, unknown>;
  revision: number;
  status: string;
  played_on: string | null;
  jornada: number | null;
  players: Record<string, string>;
  reactions: Reactions;
  interviews: Interview[] | null;
  coach?: CoachQ[] | null;
  issue?: { id: string; serial: number | null; issue_type: "ordinaria" | "extra"; backfill: boolean } | null;
};
export type Tone = "win" | "draw" | "loss";
export type CoachQ = { slot: 1 | 2 | 3; tone: Tone; name: string; status: Interview["status"]; answer: string | null };
export type Preview = { match_id: string; opponent: string; played_on: string; kickoff: string | null; venue: string | null };
export type IssueHead = {
  id: string; issue_type: "ordinaria" | "extra"; serial: number | null; season_label: string | null;
  week_start: string | null; nominal_monday: string | null; published_at: string | null; partial: boolean; backfill: boolean;
};
export type Issue = IssueHead & { items: News[]; preview: Preview | null; pending: boolean };
export type IssueRow = IssueHead & { cover: News | null };
export type MyCoachQ = { id: string; match_id: string; opponent: string; played_on: string; slot: 1 | 2 | 3; tone: Tone; status: Interview["status"]; answer: string | null; deadline: string };
export type MyInterview = { id: string; match_id: string; opponent: string; played_on: string; question_key: Award; status: Interview["status"]; answer: string | null; deadline: string };

export const SECTION: Record<News["kind"], string> = {
  portada: "La autopsia", mercado: "Wallapop FC", reto: "El octógono", mision: "El oasis",
  mensual: "El oasis", museo: "El álbum del abuelo", objetivo: "La oficina deportiva", gala: "El álbum del abuelo",
  contrato: "La oficina deportiva", record: "El álbum del abuelo", forma: "Hospital de egos", humo: "El oasis",
  adn: "Hospital de egos", xp: "La oficina deportiva", trofeo: "El álbum del abuelo", rajada: "El VAR de la vergüenza",
};
/** Etiqueta de sección: el Humómetro de promesas incumplidas va a «El VAR de la vergüenza». */
export const sectionOf = (n: Pick<News, "kind" | "params">) =>
  n.kind === "humo" && n.params?.type === "promesas" ? "El VAR de la vergüenza" : SECTION[n.kind];

// Preguntas de la rueda de prensa del DT: de la redacción, sin atribuir hechos ni citas a nadie.
export const COACH_QUESTION: Record<Tone, readonly [string, string, string]> = {
  win: ["¿Qué ha funcionado hoy para llevarse los tres puntos?", "¿Qué mejoraría el equipo pese a ganar?", "¿Quién merece una mención especial tras esta victoria?"],
  draw: ["¿Es un punto ganado o dos perdidos?", "¿Qué faltó para llevarse el partido?", "¿Qué cambiaría de cara al próximo encuentro?"],
  loss: ["¿Qué ha fallado hoy para salir derrotados?", "¿Qué hay que corregir esta semana?", "¿Cómo se levanta el vestuario después de esto?"],
};

/** «Temp. 26/27 · N.º 008», «EX-001» o «Archivo» (histórico sin numerar). */
export function issueLabel(i: Pick<IssueHead, "issue_type" | "serial" | "season_label">) {
  if (i.serial == null) return "Archivo";
  const n = String(i.serial).padStart(3, "0");
  return i.issue_type === "extra" ? `EX-${n}` : `${i.season_label ? `Temp. ${i.season_label} · ` : ""}N.º ${n}`;
}
/** Fecha nominal de la edición: «Lunes 21 de diciembre». */
export function editionDate(i: Pick<IssueHead, "nominal_monday">) {
  if (!i.nominal_monday) return "";
  const t = new Date(`${i.nominal_monday}T12:00:00`).toLocaleDateString("es-ES", { weekday: "long", day: "numeric", month: "long" });
  return t.charAt(0).toUpperCase() + t.slice(1).replace(",", "");
}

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

// modalityLabel (lib/challenges.ts) y recordLabel (lib/records.ts) se inyectan; lo que se importe aquí lleva extensión .ts
// para que lo cargue node --test.
export function headline(n: News, modalityLabel: (k: string) => string = (k) => k,
  recordLabel: (k: string) => string = (k) => k.replaceAll("_", " "),
  humoLabel: (k: string) => string = (k) => k): { title: string; body: string[] } {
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
  if (n.kind === "mensual") {
    type H = { player_id: string; display_name: string };
    const aw = (p.awards ?? []) as { key: string; holders?: H[] }[];
    const names = (k: string) => (aw.find((a) => a.key === k)?.holders ?? []).map((h) => n.players[h.player_id] ?? h.display_name).join(" y ");
    const [y, m] = String(p.month ?? "").split("-");
    const mes = m ? new Date(Number(y), Number(m) - 1, 1).toLocaleString("es-ES", { month: "long" }) : "el mes";
    const best = names("mejor_puntuacion"), worst = names("paquete");
    const body = [`Cerrado ${mes}${y ? ` de ${y}` : ""}: ${aw.length} premios repartidos.`];
    if (best) body.push(`${best}, Jugador del Mes.`);
    if (worst) body.push(`${worst}, Paquete del Mes.`);
    return { title: pick(n.event_key, best ? [`${best}, el mejor de ${mes}`, `${mes}: manda ${best}`] : [`Premios de ${mes}`, `Así acabó ${mes}`]), body };
  }
  if (n.kind === "gala") {
    const aw = (p.awards ?? {}) as Record<string, string[]>;
    const names = (k: string) => (aw[k] ?? []).map((id) => who(id)).join(" y ");
    const oro = names("balon_oro"), plomo = names("balon_plomo");
    const body = [`Se celebró la gala de la temporada ${String(p.season ?? "")}.`];
    if (oro) body.push(`${oro} levanta el Balón de Oro.`);
    if (plomo) body.push(`${plomo} carga con el Balón de Plomo.`);
    return { title: pick(n.event_key, oro ? [`${oro}, Balón de Oro`, `Noche de gala: triunfa ${oro}`] : ["Telón para la gala", "Así fue la gala"]), body };
  }
  if (n.kind === "museo") {
    const id = Object.keys(n.players)[0];
    const legend = String(p.legend ?? "").replaceAll("_", " ");
    return p.shame
      ? { title: pick(n.event_key, [`${who(id)} entra en el museo... por la puerta de atrás`, "Una leyenda que nadie quería"]), body: [`${who(id)} desbloquea «${legend}» en la Galería de leyendas.`] }
      : { title: pick(n.event_key, [`${who(id)}, a la Galería de leyendas`, `Ya es historia del club: ${who(id)}`]), body: [`${who(id)} desbloquea «${legend}» en la Galería de leyendas.`] };
  }
  if (n.kind === "objetivo") {
    const id = Object.keys(n.players)[0];
    if (p.type === "resumen") {
      return {
        title: pick(n.event_key, ["Boletín de notas de la temporada", "Fin de curso en el vestuario"]),
        body: [`${String(p.players ?? 0)} jugadores con objetivos: ${String(p.completed ?? 0)} de ${String(p.valid ?? 0)} cumplidos y ${String(p.matriculas ?? 0)} matrículas de honor.`],
      };
    }
    if (p.type === "legendario") {
      return { title: pick(n.event_key, [`${who(id)} cumple un objetivo legendario`, "Objetivo legendario conseguido"]), body: [`${who(id)} cumple su objetivo legendario de la temporada.`] };
    }
    const res = p.result === "completed" ? " Y lo cumplió." : p.result === "failed" ? " No lo cumplió." : "";
    return { title: pick(n.event_key, [`${who(id)} firma su compromiso`, `Palabra de ${who(id)}`]), body: [`${who(id)} se compromete públicamente con un objetivo de temporada.${res}`] };
  }
  if (n.kind === "contrato") {
    const id = Object.keys(n.players)[0];
    const types = (Array.isArray(p.types) ? p.types : []).map(String);
    // Prioridad del titular: honoríficos > rehabilitado > transferible > revisión > mejora > rol/estado.
    const key = ["balon_oro", "balon_plomo", "vitalicio", "renovado_objetivos", "rehabilitado", "transferible", "revision", "mejora", "rol", "estado"].find((k) => types.includes(k)) ?? "estado";
    const t: Record<string, string[]> = {
      balon_oro: [`${who(id)} firma con el Balón de Oro bajo el brazo`, `Contrato de oro para ${who(id)}`],
      balon_plomo: [`${who(id)} recibe un contrato con lastre`, `Balón de Plomo en la oficina de ${who(id)}`],
      vitalicio: [`${who(id)} consigue un contrato vitalicio`, `${who(id)} ya no se va nunca`],
      renovado_objetivos: [`${who(id)} renueva por objetivos`, `Objetivos cumplidos, contrato renovado para ${who(id)}`],
      rehabilitado: [`${who(id)} se rehabilita ante la directiva`, `Segunda oportunidad para ${who(id)}`],
      transferible: [`${who(id)} entra en la lista de transferibles`, `La oficina deportiva abre el mercado a ${who(id)}`],
      revision: [`El contrato de ${who(id)}, en revisión`, `Reunión de despacho por ${who(id)}`],
      mejora: [`${who(id)} mejora contrato`, `Subida de ficha (ficticia) para ${who(id)}`],
      rol: [`${who(id)} cambia de rol en el club`, `Nuevo papel en el vestuario para ${who(id)}`],
      estado: [`Movimiento en el contrato de ${who(id)}`, `La oficina deportiva actualiza a ${who(id)}`],
    };
    const body = [`Cambio en el contrato ficticio de ${who(id)}${p.jornada ? ` tras la jornada ${String(p.jornada)}` : ""}.`, "Documento humorístico sin efectos reales."];
    return { title: pick(n.event_key, t[key]), body };
  }
  if (n.kind === "humo") {
    // Solo cifras y etiqueta del sistema: nunca citas ni comentarios del jugador.
    const id = Object.keys(n.players)[0];
    const t = { promesas: "El archivo se vuelve a presentar como prueba", humilde: "Ni él mismo confiaba en su talento", plan: "Todo salió según el plan" }[String(p.type)] ?? "Expectativas contra realidad";
    const d = Number(p.d);
    return {
      title: t,
      body: [`${who(id)} esperaba conseguir un ${num(p.exp)} y su nota fue ${num(p.real)} (diferencia ${d > 0 ? "+" : d < 0 ? "−" : ""}${num(Math.abs(d))}) · ${humoLabel(String(p.label))}.`, "Etiqueta humorística, sin valoración personal."],
    };
  }
  if (n.kind === "record") {
    const names = Object.values(n.players).join(" y ");
    const label = recordLabel(String(p.key ?? ""));
    const v = (x: unknown) => Number(x).toLocaleString("es-ES", { maximumFractionDigits: 2 });
    return {
      title: pick(n.event_key, names ? [`${names} reescribe la historia`, `Récord batido: ${label}`, `${names}, a los libros`] : [`Récord batido: ${label}`, "Nuevo récord del equipo"]),
      body: [`${label}: ${v(p.value)} (antes ${v(p.prev)}).`],
    };
  }
  if (n.kind === "forma") {
    const id = Object.keys(n.players)[0];
    return p.type === "on_fire"
      ? { title: pick(n.event_key, [`${who(id)}, en Modo Dios 🔥`, `${who(id)} está que se sale`, `Alerta de incendio: ${who(id)}`]), body: [`${who(id)} alcanza ${String(p.form)} de forma en el Termómetro Rajitas.`] }
      : { title: pick(n.event_key, [`${who(id)}, en caída libre`, `SOS por ${who(id)}`, `${who(id)} toca fondo`]), body: [`${who(id)} cae a ${String(p.form)} de forma en el Termómetro Rajitas.`] };
  }
  // 0166: solo lo que cualquier miembro ya ve. Sin causas, condiciones de trofeos ni texto de comentarios.
  if (n.kind === "adn") {
    const ch = (Array.isArray(p.changes) ? p.changes : []) as { id: string; from: string; to: string; emoji: string }[];
    return {
      title: ch.length === 1
        ? pick(n.event_key, [`La mutación de ${who(ch[0].id)} sorprende a la ciencia`, `${who(ch[0].id)} cambia de ADN`])
        : pick(n.event_key, ["Oleada de mutaciones en el vestuario", "El laboratorio no da abasto"]),
      body: ch.map((c) => `${who(c.id)}: de ${c.from} a ${c.emoji} ${c.to}.`),
    };
  }
  if (n.kind === "xp") {
    const x = who(Object.keys(n.players)[0]);
    const rank = rankLabel(Number(p.level)), prestige = prestigeLabel(Number(p.prestige));
    return p.up
      ? { title: pick(n.event_key, [`${x} alcanza el ${prestige}`, `Vuelta a empezar, con galones: ${x}`]), body: [`${x} ya es ${prestige}. Rango actual: ${rank}.`] }
      : { title: pick(n.event_key, [`${x} asciende a ${rank}`, `Nuevos galones para ${x}`]), body: [`${x} alcanza el rango ${rank}${prestige ? ` (${prestige})` : ""}.`] };
  }
  if (n.kind === "trofeo") {
    const x = who(Object.keys(n.players)[0]);
    return { title: pick(n.event_key, [`Trofeo de diamante para ${x}`, `${x} brilla en la vitrina`]), body: [`${x} lleva «${String(p.label ?? "")}» ${String(p.emoji ?? "")} al grado Diamante, el máximo.`] };
  }
  if (n.kind === "rajada") {
    const names = Object.values(n.players);
    return { title: pick(n.event_key, ["La rajada de la jornada", "Lo más comentado del vestuario"]), body: [`${names.join(" y ") || "Alguien"} ${names.length > 1 ? "protagonizan" : "protagoniza"} la rajada con más reacciones del partido: ${String(p.n ?? 0)}.`] };
  }
  const id = Object.keys(n.players)[0];
  return {
    title: pick(n.event_key, ["Ni Tom Cruise se habría atrevido", "Misión legendaria cumplida", "Expediente desclasificado"]),
    body: [`${who(id)} completa una misión legendaria: +${eur(p.reward)} y ${String(p.xp ?? 0)} XP.`],
  };
}

export type FrontPage = { id: string; kicker: string; banner: string; emoji: string };
const SECTION_EMOJI: Record<News["kind"], string> = {
  portada: "📰", mercado: "💰", reto: "🥊", mision: "🕵️", mensual: "📅", museo: "🏛️", objetivo: "🎯", gala: "🎩",
  contrato: "✍️", record: "📈", forma: "🌡️", humo: "💨", adn: "🧬", xp: "🎖️", trofeo: "💎", rajada: "🗣️",
};
/** Plantilla de portada según lo más destacado del marcador; el orden de las condiciones es la precedencia. */
export function frontPage(n: Pick<News, "kind" | "params">): FrontPage {
  const t = (id: string, kicker: string, banner: string, emoji: string) => ({ id, kicker, banner, emoji });
  const { gf, ga } = n.params;
  // Sin marcador no hay crónica que inventar: plantilla de sección.
  if (n.kind !== "portada" || gf == null || ga == null) return t("seccion", "Última hora", sectionOf(n), SECTION_EMOJI[n.kind]);
  const f = Number(gf), a = Number(ga), d = f - a;
  if (d >= 4) return t("goleada-favor", "¡Extra! ¡Extra!", "¡Goleada!", "⚽");
  if (d <= -4) return t("goleada-contra", "¡Extra! ¡Extra!", "¡Descalabro!", "🌧️");
  if (d > 0 && a === 0) return t("porteria-cero", "¡Extra!", "¡Cerrojazo!", "🧤");
  if (f + a >= 10) return t("festival", "¡Extra!", "¡Festival de goles!", "🎆");
  if (d === 1) return t("minima-victoria", "Final de infarto", "¡Por la mínima!", "😅");
  if (d === -1) return t("minima-derrota", "Crónica negra", "Por un solo gol", "💔");
  if (d > 0) return t("victoria", "Deportes", "¡Victoria!", "🏆");
  if (d < 0) return t("derrota", "Deportes", "Derrota", "🥀");
  return t("empate", "Deportes", "Tablas", "🤝");
}
