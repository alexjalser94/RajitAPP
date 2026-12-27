// Catalogo y plantillas de notificaciones. Puro (sin DOM ni Supabase) para poder probarlo con node --test.
// El catalogo vive TAMBIEN en SQL (notif_params, 0166): lo vigilan lib/notifications.test.mjs y notificaciones_push_test.sql.
// Privacidad: el texto de PUSH (pantalla bloqueada) es generico: nunca notas, marcador, ganador de reto,
// contenido de mision, votos ni resultados. Los params solo se usan para rival, titulo y cuerpo de comunicados.

import { recordLabel } from "./records.ts";
import { GRADES } from "./trophy-grades.ts";
import { prestigeLabel, rankLabel } from "./xp.ts";

export type NotifCategory = "partidos" | "votaciones" | "retos" | "misiones" | "humometro" | "prensa" | "logros" | "comunicados";

export const CATEGORIES: readonly { key: NotifCategory; label: string; short: string }[] = [
  { key: "partidos", label: "Partidos y convocatorias", short: "partidos" },
  { key: "votaciones", label: "Votaciones y resultados", short: "votaciones" },
  { key: "retos", label: "Retos", short: "retos" },
  { key: "misiones", label: "Misiones secretas", short: "misiones" },
  { key: "humometro", label: "Humómetro", short: "humómetro" },
  { key: "prensa", label: "El Rajitas", short: "prensa" },
  { key: "logros", label: "Trofeos y logros", short: "logros" },
  { key: "comunicados", label: "Comunicados del administrador", short: "comunicados" },
];

export const KINDS: Record<string, { cat: NotifCategory; push: boolean; urgent?: boolean; icon: string }> = {
  partido_nuevo: { cat: "partidos", push: true, icon: "⚽" },
  partido_cambio: { cat: "partidos", push: true, urgent: true, icon: "📅" },
  partido_cancelado: { cat: "partidos", push: true, urgent: true, icon: "❌" },
  alineacion: { cat: "partidos", push: true, icon: "📋" },
  asistencia_pendiente: { cat: "partidos", push: true, icon: "🙋" },
  votacion_abierta: { cat: "votaciones", push: true, icon: "🗳️" },
  resultados: { cat: "votaciones", push: true, icon: "📊" },
  reto_recibido: { cat: "retos", push: true, icon: "⚔️" },
  reto_respondido: { cat: "retos", push: true, icon: "⚔️" },
  reto_cancelado: { cat: "retos", push: true, icon: "⚔️" },
  reto_resultado: { cat: "retos", push: true, icon: "⚔️" },
  mision_asignada: { cat: "misiones", push: true, icon: "🎯" },
  mision_resultado: { cat: "misiones", push: true, icon: "🎯" },
  humometro: { cat: "humometro", push: true, icon: "🔥" },
  humometro_pendiente: { cat: "humometro", push: true, icon: "🔥" },
  cartas_campana: { cat: "votaciones", push: true, icon: "🃏" },
  prensa_edicion: { cat: "prensa", push: true, icon: "📰" },
  mes_cerrado: { cat: "prensa", push: true, icon: "🏅" },
  prensa_entrevista: { cat: "prensa", push: true, icon: "🎙️" },
  comunicado: { cat: "comunicados", push: true, icon: "📣" },
  record_batido: { cat: "logros", push: true, icon: "🏆" },
  record_perdido: { cat: "logros", push: true, icon: "🏆" },
  xp_rango: { cat: "logros", push: true, icon: "🎖️" },
  trofeo_grado: { cat: "logros", push: true, icon: "🏆" },
  adn_cambio: { cat: "logros", push: true, icon: "🧬" },
  rajada: { cat: "logros", push: false, icon: "🗣️" },
};

export type NotifRow = {
  kind: string;
  match_id: string | null;
  ref_id: string | null;
  params: Record<string, unknown>;
  opponent: string | null;
  jornada: number | null;
};

// Misma regla que public/sw.js (el test comprueba que el regex es identico): solo rutas internas simples.
const SAFE_PATH = /^\/[A-Za-z0-9/_?=&-]*$/;
export function safePath(p: unknown): string {
  return typeof p === "string" && p.length <= 200 && SAFE_PATH.test(p) && !p.includes("//") ? p : "/notificaciones";
}

const str = (v: unknown, max: number) => (typeof v === "string" ? v.slice(0, max) : "");

function texts(n: NotifRow, forPush: boolean): { title: string; body: string; path: string } {
  const J = n.jornada ? `la jornada ${n.jornada}` : n.opponent ? `el partido contra ${n.opponent}` : "el partido";
  const X = n.opponent ?? "el rival";
  const rival = str(n.params?.rival, 40) || "un compañero";
  const m = n.match_id ? `/partidos/${n.match_id}` : "/notificaciones";
  const cap = J.charAt(0).toUpperCase() + J.slice(1);
  const vs = n.jornada ? `${cap} contra ${X}` : cap; // sin jornada, J ya nombra al rival
  switch (n.kind) {
    case "partido_nuevo": return { title: "⚽ Nuevo partido", body: `${vs}: confirma si vienes o nos abandonas.`, path: m };
    case "partido_cambio": return { title: "📅 Cambio en el partido", body: `${cap}: revisa fecha, hora y campo.`, path: m };
    case "partido_cancelado": return { title: "❌ Partido cancelado", body: `${vs} se ha cancelado.`, path: m };
    case "alineacion": return { title: "📋 Alineación publicada", body: `Ya está la alineación de ${J}.`, path: m };
    case "asistencia_pendiente": return { title: "🙋 ¿Vienes o no?", body: `Aún no has respondido para ${J}.`, path: m };
    case "votacion_abierta": return { title: "🗳️ ¡Ya puedes rajar!", body: `Las votaciones de ${J} están abiertas.`, path: `${m}/votar` };
    case "resultados": return { title: "📊 Resultados disponibles", body: `Ya están los resultados y el Wrapped de ${J}.`, path: `${m}/wrapped` };
    case "reto_recibido": return { title: "⚔️ Tienes un nuevo reto", body: `@${rival} te ha retado para ${J}.`, path: "/retos" };
    case "reto_respondido": return { title: "⚔️ Respuesta a tu reto", body: `@${rival} ha respondido a tu reto.`, path: "/retos" };
    case "reto_cancelado": return { title: "⚔️ Solicitud de reto cancelada", body: `@${rival} ya tiene otro reto confirmado para ${J}.`, path: m };
    // Sin rival ni ganador: en pantalla bloqueada no se adelanta nada del resultado.
    case "reto_resultado": return { title: "⚔️ Reto resuelto", body: "Tu reto ya tiene resultado.", path: "/retos" };
    case "mision_asignada":
    case "mision_resultado": return { title: "🎯 Tienes novedades en tus misiones", body: "Entra en RajitAPP para consultarlas.", path: m };
    case "humometro": return { title: `🔥 Tu Humómetro de ${J}`, body: "Ya puedes ver si ibas sobrado o te quedaste corto.", path: m };
    case "humometro_pendiente": return { title: "🔥 ¿Cuánto humo vendes?", body: `Aún no has hecho tu pronóstico para ${J}.`, path: m };
    case "cartas_campana": return { title: "🃏 Valora a tus compañeros", body: n.params?.fase === "ultimas" ? "Última llamada: la campaña de cartas se cierra pronto. Si te falta alguien, es ahora." : "Hay una campaña de cartas abierta.", path: "/cartas/valorar" };
    case "prensa_edicion": return { title: "📰 El Rajitas ya está en los quioscos", body: "Descubre a quién le ha tocado salir en portada.", path: n.ref_id ? `/prensa?n=${n.ref_id}` : "/prensa" };
    case "mes_cerrado": return { title: "🏅 Premios del mes", body: "El mes ya tiene héroes y damnificados.", path: typeof n.params?.month === "string" ? `/mes/${n.params.month}` : "/mes" };
    case "prensa_entrevista": return { title: "🎙️ La prensa te reclama", body: n.params?.dt === true ? "El banquillo tiene cita con la prensa." : "Tienes preguntas pendientes.", path: "/prensa" };
    // Ni la marca ni el récord en la pantalla bloqueada: solo en la bandeja.
    case "record_batido":
    case "record_perdido": {
      const keys = Array.isArray(n.params?.keys) ? n.params.keys.filter((k): k is string => typeof k === "string") : [];
      const won = n.kind === "record_batido";
      return {
        title: "🏆 Libro de Récords",
        body: forPush || !keys.length ? "Hay novedades con tus récords." : `${won ? "Ahora son tuyos" : "Te han quitado"}: ${keys.map(recordLabel).join(", ")}.`,
        path: keys.length === 1 ? `/records/${keys[0]}` : "/records",
      };
    }
    // Ni rango, trofeo ni ADN en la pantalla bloqueada: solo en la bandeja.
    case "xp_rango":
    case "trofeo_grado":
    case "adn_cambio": {
      if (forPush) return { title: "✨ Novedades en tu perfil", body: "Entra en RajitAPP para verlas.", path: "/perfil" };
      if (n.kind === "xp_rango") {
        const prestige = prestigeLabel(Number(n.params?.prestige));
        return { title: "🎖️ Has ascendido", body: `Ahora eres ${rankLabel(Number(n.params?.level))}${prestige ? ` · ${prestige}` : ""}.`, path: "/trayectoria" };
      }
      if (n.kind === "trofeo_grado") {
        const items = (Array.isArray(n.params?.items) ? n.params.items : []) as { label: string; grade: number }[];
        return { title: "🏆 Tus trofeos evolucionan", body: items.length ? `${items.map((i) => `${i.label}: ${GRADES[i.grade]?.label ?? ""}`).join(", ")}.` : "Tienes trofeos con grado nuevo.", path: "/perfil" };
      }
      const adn = `${str(n.params?.emoji, 8)} ${str(n.params?.name, 60)}`.trim() || "por descubrir";
      return { title: "🧬 Tu ADN futbolístico", body: n.params?.first === true ? `Ya tienes ADN: ${adn}.` : `Has mutado. Tu nuevo ADN: ${adn}.`, path: "/vestuario/adn" };
    }
    case "comunicado": {
      const t = str(n.params?.title, 60) || "Comunicado";
      return { title: `📣 ${t}`, body: str(n.params?.body, forPush ? 120 : 200), path: n.ref_id ? `/notificaciones?id=${n.ref_id}` : "/notificaciones" };
    }
    default: return { title: "🔔 Novedad", body: "Tienes una novedad en RajitAPP.", path: "/notificaciones" };
  }
}

export function renderInbox(n: NotifRow): { icon: string; title: string; body: string; path: string } {
  const t = texts(n, false);
  // El emoji inicial del título es para el push; en la bandeja ya está el icono.
  return { icon: KINDS[n.kind]?.icon ?? "🔔", ...t, title: t.title.replace(/^\p{Extended_Pictographic}\uFE0F?\s*/u, ""), path: safePath(t.path) };
}

export function renderPush(items: NotifRow[]): { title: string; body: string; path: string; tag: string } {
  if (items.length === 1) {
    const [n] = items;
    const t = texts(n, true);
    return { ...t, path: safePath(t.path), tag: `${n.kind}:${n.match_id ?? n.ref_id ?? ""}` };
  }
  const count = new Map<string, number>();
  for (const n of items) {
    const s = CATEGORIES.find((c) => c.key === KINDS[n.kind]?.cat)?.short ?? "otras";
    count.set(s, (count.get(s) ?? 0) + 1);
  }
  const parts = [...count].map(([s, k]) => `${k} de ${s}`);
  const body = parts.length > 1 ? `${parts.slice(0, -1).join(", ")} y ${parts[parts.length - 1]}` : (parts[0] ?? "");
  return { title: `🔔 Tienes ${items.length} novedades`, body, path: "/notificaciones", tag: "grupo" };
}

// Respuesta del servicio push -> accion para push_report (3.6). status 0 = fallo de red sin respuesta.
export function classifyPush(status: number, netCode?: string): "ok" | "gone" | "retry" | "fail" {
  if (status >= 200 && status < 300) return "ok";
  if (status === 404 || status === 410) return "gone";
  if (status === 429 || status >= 500) return "retry";
  if (!status && ["ETIMEDOUT", "ECONNRESET", "EAI_AGAIN", "ECONNREFUSED", "ENOTFOUND", "UND_ERR_CONNECT_TIMEOUT"].includes(netCode ?? "")) return "retry";
  return "fail";
}
