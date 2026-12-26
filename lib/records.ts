// Récords históricos (A6): claves, nombres y secciones de lo que devuelve records_book (0092). Sin lógica de cálculo.
export type RecordSection = "partido" | "acumulado" | "racha" | "equipo" | "mercado" | "retos" | "forma" | "asistencia" | "portero" | "disciplina" | "dt"
  | "temporada" | "misiones" | "cartas" | "club" | "humometro" | "premios" | "chapas";

export type RecordHolder = { player_id: string | null; match_id?: string; jornada?: number | null; played_on?: string; provisional?: boolean };
export type RecordRow = {
  /** Récords por chapa (0143): vienen con su nombre porque el catálogo de chapas está en la BD. */
  minor?: boolean;
  label?: string;
  emoji?: string;
  key: string;
  dir: "max" | "min";
  value: number;
  times_broken: number | null;
  holders: RecordHolder[];
};

export const RECORDS: readonly { key: string; section: RecordSection; label: string; emoji: string; unit?: string }[] = [
  { key: "goles_partido", section: "partido", label: "Más goles en un partido", emoji: "⚽", unit: "goles" },
  { key: "asistencias_partido", section: "partido", label: "Más asistencias en un partido", emoji: "🅰️", unit: "asist." },
  { key: "ga_partido", section: "partido", label: "Más goles + asistencias en un partido", emoji: "🔥" },
  { key: "nota_max", section: "partido", label: "Mejor nota en un partido", emoji: "⭐" },
  { key: "nota_min", section: "partido", label: "Peor nota en un partido", emoji: "🗑️" },
  { key: "chapas_pos", section: "partido", label: "Más chapas positivas en un partido", emoji: "🏅" },
  { key: "chapas_neg", section: "partido", label: "Más chapas negativas en un partido", emoji: "💩" },
  { key: "goles_total", section: "acumulado", label: "Más goles históricos", emoji: "⚽" },
  { key: "asistencias_total", section: "acumulado", label: "Más asistencias históricas", emoji: "🅰️" },
  { key: "partidos_total", section: "acumulado", label: "Más partidos jugados", emoji: "👟" },
  { key: "mvp_total", section: "acumulado", label: "Más MVP", emoji: "👑" },
  { key: "dandy_total", section: "acumulado", label: "Más Dandy", emoji: "🎩" },
  { key: "nvp_total", section: "acumulado", label: "Más ÑVP", emoji: "🥴" },
  { key: "racha_goles", section: "racha", label: "Mayor racha marcando", emoji: "⚽" },
  { key: "racha_asistencias", section: "racha", label: "Mayor racha asistiendo", emoji: "🅰️" },
  { key: "racha_nota_alta", section: "racha", label: "Mayor racha con nota 8 o más", emoji: "⭐" },
  { key: "racha_nota_baja", section: "racha", label: "Mayor racha con nota menor de 5", emoji: "📉" },
  { key: "racha_mvp", section: "racha", label: "Mayor racha de MVP", emoji: "👑" },
  { key: "racha_nvp", section: "racha", label: "Mayor racha de ÑVP", emoji: "🥴" },
  { key: "racha_victorias", section: "racha", label: "Mayor racha de victorias jugando", emoji: "🍀" },
  { key: "victoria_max", section: "equipo", label: "Mayor victoria", emoji: "🚜" },
  { key: "derrota_max", section: "equipo", label: "Mayor derrota", emoji: "😵" },
  { key: "goles_favor", section: "equipo", label: "Más goles a favor", emoji: "🥅" },
  { key: "goles_contra", section: "equipo", label: "Más goles en contra", emoji: "🧱" },
  { key: "mercado_max", section: "mercado", label: "Valor máximo histórico", emoji: "📈", unit: "€" },
  { key: "mercado_min", section: "mercado", label: "Valor mínimo histórico", emoji: "📉", unit: "€" },
  { key: "mercado_subida", section: "mercado", label: "Mayor subida en una jornada", emoji: "🚀", unit: "€" },
  { key: "mercado_caida", section: "mercado", label: "Mayor caída en una jornada", emoji: "💥", unit: "€" },
  { key: "mercado_subida_sport", section: "mercado", label: "Mayor subida deportiva", emoji: "🚀", unit: "€" },
  { key: "mercado_caida_sport", section: "mercado", label: "Mayor caída deportiva", emoji: "💥", unit: "€" },
  { key: "retos_ganados", section: "retos", label: "Más retos ganados", emoji: "⚔️" },
  { key: "retos_balance", section: "retos", label: "Mayor beneficio neto en retos", emoji: "💰", unit: "€" },
  { key: "forma_max", section: "forma", label: "Mejor estado de forma", emoji: "🌡️" },
  { key: "ga_total", section: "acumulado", label: "Más goles + asistencias históricos", emoji: "🔥" },
  { key: "chapas_neg_total", section: "acumulado", label: "Más chapas negativas históricas", emoji: "💩" },
  { key: "propias_total", section: "acumulado", label: "Más goles en propia", emoji: "🙃" },
  { key: "penaltis_fallados_total", section: "acumulado", label: "Más penaltis fallados", emoji: "🕊️" },
  { key: "racha_dandy", section: "racha", label: "Mayor racha de Dandy", emoji: "🎩" },
  { key: "racha_derrotas", section: "racha", label: "Mayor racha de derrotas jugando", emoji: "🐈‍⬛" },
  { key: "racha_sin_gol", section: "racha", label: "Mayor racha sin marcar", emoji: "🏜️" },
  { key: "racha_sin_asistencia", section: "racha", label: "Mayor racha sin asistir", emoji: "🙅" },
  { key: "racha_con_negativa", section: "racha", label: "Mayor racha recibiendo chapas negativas", emoji: "💩" },
  { key: "racha_sin_positiva", section: "racha", label: "Mayor racha sin chapas positivas", emoji: "🫥" },
  { key: "racha_jugando", section: "asistencia", label: "Mayor racha de partidos jugados", emoji: "🔋", unit: "partidos" },
  { key: "racha_titular", section: "asistencia", label: "Mayor racha de titular", emoji: "🧢", unit: "partidos" },
  { key: "racha_suplente", section: "asistencia", label: "Mayor racha de suplente", emoji: "🪑", unit: "partidos" },
  { key: "racha_ausente", section: "asistencia", label: "Mayor racha sin jugar", emoji: "👻", unit: "partidos" },
  { key: "ausencias_temporada", section: "asistencia", label: "Más partidos sin jugar en una temporada", emoji: "📭", unit: "partidos" },
  { key: "regreso_ausencias", section: "asistencia", label: "Regreso tras más partidos sin jugar", emoji: "🔙", unit: "partidos" },
  { key: "espectador_total", section: "asistencia", label: "Más partidos como espectador", emoji: "📣", unit: "partidos" },
  { key: "porterias_cero_total", section: "portero", label: "Más porterías a cero", emoji: "🧤" },
  { key: "racha_porteria_cero", section: "portero", label: "Mayor racha de porterías a cero", emoji: "🧱", unit: "partidos" },
  { key: "encajados_partido", section: "portero", label: "Más goles encajados en un partido", emoji: "🥊", unit: "goles" },
  { key: "encajados_temporada", section: "portero", label: "Más goles encajados en una temporada", emoji: "🚪", unit: "goles" },
  { key: "penaltis_parados_total", section: "portero", label: "Más penaltis parados", emoji: "✋" },
  { key: "goles_portero_total", section: "portero", label: "Más goles como portero", emoji: "⚽", unit: "goles" },
  { key: "asistencias_portero_total", section: "portero", label: "Más asistencias como portero", emoji: "🅰️", unit: "asist." },
  { key: "amarillas_total", section: "disciplina", label: "Más tarjetas amarillas", emoji: "🟨" },
  { key: "rojas_total", section: "disciplina", label: "Más tarjetas rojas", emoji: "🟥" },
  { key: "rojas_hablar_total", section: "disciplina", label: "Más rojas por hablar", emoji: "🗣️" },
  { key: "rojas_patada_total", section: "disciplina", label: "Más rojas por patada", emoji: "🦵" },
  { key: "penaltis_cometidos_total", section: "disciplina", label: "Más penaltis cometidos", emoji: "🚨" },
  { key: "penaltis_provocados_total", section: "disciplina", label: "Más penaltis provocados", emoji: "🎯" },
  { key: "racha_sin_tarjeta", section: "disciplina", label: "Mayor racha sin tarjetas", emoji: "🕊️", unit: "partidos" },
  { key: "dt_victorias", section: "dt", label: "Más victorias como DT", emoji: "🏆" },
  { key: "dt_derrotas", section: "dt", label: "Más derrotas como DT", emoji: "📉" },
  { key: "dt_racha_victorias", section: "dt", label: "Mayor racha de victorias como DT", emoji: "🔥", unit: "partidos" },
  { key: "dt_racha_derrotas", section: "dt", label: "Mayor racha de derrotas como DT", emoji: "🧊", unit: "partidos" },
  { key: "dt_mejor_diferencia", section: "dt", label: "Mayor victoria como DT", emoji: "📐", unit: "goles de diferencia" },
  { key: "dt_peor_diferencia", section: "dt", label: "Mayor derrota como DT", emoji: "🕳️", unit: "goles de diferencia" },
  { key: "dt_pct_victorias", section: "dt", label: "Mejor % de victorias como DT (mín. 5)", emoji: "🧠", unit: "%" },
  { key: "dt_dif_favor_total", section: "dt", label: "Mejor diferencia de goles acumulada como DT", emoji: "➕", unit: "goles" },
  { key: "dt_dif_contra_total", section: "dt", label: "Peor diferencia de goles acumulada como DT", emoji: "➖", unit: "goles en contra" },
  { key: "dt_porterias_cero", section: "dt", label: "Más porterías a cero como DT", emoji: "🚌" },
  { key: "goles_total_partido", section: "equipo", label: "Partido con más goles", emoji: "🎾", unit: "goles" },
  { key: "equipo_racha_victorias", section: "equipo", label: "Mayor racha de victorias del equipo", emoji: "🌟", unit: "partidos" },
  { key: "equipo_racha_derrotas", section: "equipo", label: "Mayor racha de derrotas del equipo", emoji: "🚇", unit: "partidos" },
  { key: "equipo_racha_invicto", section: "equipo", label: "Mayor racha sin perder", emoji: "🛡️", unit: "partidos" },
  { key: "equipo_racha_sin_encajar", section: "equipo", label: "Mayor racha sin encajar", emoji: "🧱", unit: "partidos" },
  { key: "media_max", section: "equipo", label: "Mejor nota media del equipo", emoji: "✨" },
  { key: "media_min", section: "equipo", label: "Peor nota media del equipo", emoji: "🌧️" },
  { key: "chapas_pos_equipo", section: "equipo", label: "Más chapas positivas en un partido (equipo)", emoji: "🎉", unit: "chapas" },
  { key: "chapas_neg_equipo", section: "equipo", label: "Más chapas negativas en un partido (equipo)", emoji: "⛈️", unit: "chapas" },
  { key: "jugadores_max", section: "equipo", label: "Más jugadores en un partido", emoji: "🚌", unit: "jugadores" },
  { key: "jugadores_min", section: "equipo", label: "Menos jugadores en un partido", emoji: "🚑", unit: "jugadores" },
  { key: "goles_temporada", section: "temporada", label: "Más goles en una temporada", emoji: "⚽" },
  { key: "asistencias_temporada", section: "temporada", label: "Más asistencias en una temporada", emoji: "🅰️" },
  { key: "ga_temporada", section: "temporada", label: "Más goles + asistencias en una temporada", emoji: "🔥" },
  { key: "mvp_temporada", section: "temporada", label: "Más MVP en una temporada", emoji: "👑", unit: "MVP" },
  { key: "dandy_temporada", section: "temporada", label: "Más Dandy en una temporada", emoji: "🎩", unit: "Dandy" },
  { key: "nvp_temporada", section: "temporada", label: "Más ÑVP en una temporada", emoji: "🗑️", unit: "ÑVP" },
  { key: "chapas_pos_temporada", section: "temporada", label: "Más chapas positivas en una temporada", emoji: "🎖️", unit: "chapas" },
  { key: "chapas_neg_temporada", section: "temporada", label: "Más chapas negativas en una temporada", emoji: "💩", unit: "chapas" },
  { key: "nota_media_temporada_max", section: "temporada", label: "Mejor nota media de una temporada", emoji: "🏅" },
  { key: "nota_media_temporada_min", section: "temporada", label: "Peor nota media de una temporada", emoji: "🌧️" },
  { key: "nota_media_historica_max", section: "acumulado", label: "Mejor nota media histórica", emoji: "🌟" },
  { key: "nota_media_historica_min", section: "acumulado", label: "Peor nota media histórica", emoji: "🕳️" },
  { key: "mercado_inversor_sport", section: "mercado", label: "Mayor ganancia deportiva en una temporada", emoji: "📈", unit: "€" },
  { key: "mercado_inversor_total", section: "mercado", label: "Mayor ganancia total en una temporada", emoji: "🤑", unit: "€" },
  { key: "mercado_lehman_sport", section: "mercado", label: "Mayor pérdida deportiva en una temporada", emoji: "📉", unit: "€" },
  { key: "mercado_lehman_total", section: "mercado", label: "Mayor pérdida total en una temporada", emoji: "🏚️", unit: "€" },
  { key: "mercado_racha_subida", section: "mercado", label: "Mayor racha de subidas de valor", emoji: "🚀", unit: "partidos" },
  { key: "mercado_racha_bajada", section: "mercado", label: "Mayor racha de bajadas de valor", emoji: "🪂", unit: "partidos" },
  { key: "mercado_recuperacion", section: "mercado", label: "Mayor recuperación de valor", emoji: "🐣", unit: "€" },
  { key: "mercado_drawdown", section: "mercado", label: "Mayor caída desde un máximo", emoji: "🫧", unit: "€" },
  { key: "mercado_jornadas_top", section: "mercado", label: "Más jornadas siendo el más valioso", emoji: "💎", unit: "jornadas" },
  { key: "mercado_jornadas_bottom", section: "mercado", label: "Más jornadas siendo el menos valioso", emoji: "🏷️", unit: "jornadas" },
  { key: "retos_derrotas", section: "retos", label: "Más retos perdidos", emoji: "🥊" },
  { key: "retos_racha_victorias", section: "retos", label: "Mayor racha de retos ganados", emoji: "🔥", unit: "retos" },
  { key: "retos_racha_derrotas", section: "retos", label: "Mayor racha de retos perdidos", emoji: "🧊", unit: "retos" },
  { key: "retos_perdida", section: "retos", label: "Mayor pérdida neta en retos", emoji: "💸", unit: "€" },
  { key: "retos_pct_max", section: "retos", label: "Mejor % de retos ganados (mín. 5)", emoji: "🎯", unit: "%" },
  { key: "retos_pct_min", section: "retos", label: "Peor % de retos ganados (mín. 5)", emoji: "🙈", unit: "%" },
  { key: "misiones_total", section: "misiones", label: "Más misiones completadas", emoji: "🕵️" },
  { key: "misiones_legendarias", section: "misiones", label: "Más misiones legendarias", emoji: "🐉" },
  { key: "misiones_xp", section: "misiones", label: "Más XP en misiones", emoji: "✨", unit: "XP" },
  { key: "misiones_racha_exito", section: "misiones", label: "Mayor racha de misiones completadas", emoji: "🔥", unit: "misiones" },
  { key: "misiones_racha_fallos", section: "misiones", label: "Mayor racha de misiones falladas", emoji: "💥", unit: "misiones" },
  { key: "misiones_pct_max", section: "misiones", label: "Mejor % de misiones (mín. 10)", emoji: "🎯", unit: "%" },
  { key: "misiones_pct_min", section: "misiones", label: "Peor % de misiones (mín. 10)", emoji: "🙈", unit: "%" },
  { key: "carta_max", section: "cartas", label: "Carta base más alta", emoji: "🃏" },
  { key: "carta_min", section: "cartas", label: "Carta base más baja", emoji: "🥔" },
  { key: "cartas_tipos_total", section: "cartas", label: "Más cartas especiales distintas", emoji: "🗂️", unit: "tipos" },
  { key: "portadas_total", section: "club", label: "Más portadas en El Rajitas", emoji: "📰", unit: "portadas" },
  { key: "trofeos_total", section: "club", label: "Más trofeos desbloqueados", emoji: "🏆", unit: "trofeos" },
  { key: "forma_min", section: "forma", label: "Peor estado de forma", emoji: "🥶" },
  { key: "racha_forma_alta", section: "forma", label: "Mayor racha en forma (75 o más)", emoji: "🔥", unit: "partidos" },
  { key: "racha_forma_baja", section: "forma", label: "Mayor racha baja de forma (menos de 35)", emoji: "🧊", unit: "partidos" },
  { key: "humo_error_min", section: "humometro", label: "Pronóstico más afinado (error)", emoji: "🔮" },
  { key: "humo_error_max", section: "humometro", label: "Pronóstico más humeante (error)", emoji: "💨" },
  { key: "humo_mae_min", section: "humometro", label: "Menor error medio (mín. 5)", emoji: "🧠" },
  { key: "humo_mae_max", section: "humometro", label: "Mayor error medio (mín. 5)", emoji: "🌫️" },
  { key: "premios_mes_pos", section: "premios", label: "Más premios del mes positivos", emoji: "🏵️", unit: "premios" },
  { key: "premios_mes_neg", section: "premios", label: "Más premios del mes negativos", emoji: "🍋", unit: "premios" },
  { key: "premios_museo_pos", section: "premios", label: "Más premios del Museo positivos", emoji: "🏛️", unit: "premios" },
  { key: "premios_museo_neg", section: "premios", label: "Más premios del Museo negativos", emoji: "🪦", unit: "premios" },
  { key: "balones_oro", section: "premios", label: "Más Balones de Oro", emoji: "🥇" },
];

/** Nombre del récord (noticias de prensa 'record'); clave desconocida = la clave legible. */
export const recordLabel = (k: string) => RECORDS.find((r) => r.key === k)?.label ?? k.replaceAll("_", " ");

export const SECTIONS: readonly { key: RecordSection; label: string }[] = [
  { key: "partido", label: "Un partido" },
  { key: "acumulado", label: "Históricos" },
  { key: "racha", label: "Rachas" },
  { key: "equipo", label: "Equipo" },
  { key: "mercado", label: "Mercado" },
  { key: "retos", label: "Retos" },
  { key: "forma", label: "Forma" },
  { key: "asistencia", label: "Asistencia" },
  { key: "portero", label: "Portería" },
  { key: "disciplina", label: "Disciplina" },
  { key: "dt", label: "DT" },
  { key: "temporada", label: "Temporada" },
  { key: "misiones", label: "Misiones" },
  { key: "cartas", label: "Cartas" },
  { key: "club", label: "Club" },
  { key: "humometro", label: "Humómetro" },
  { key: "premios", label: "Premios" },
  { key: "chapas", label: "Chapas" },
];

/** Claves negativas = record_defs().neg (las chapas la toman de badges.kind). lib/records.test.mjs lo comprueba. */
export const NEG_RECORDS: ReadonlySet<string> = new Set([
  "nota_min", "chapas_neg", "nvp_total", "racha_nota_baja", "racha_nvp", "derrota_max", "goles_contra", "mercado_min",
  "mercado_caida", "mercado_caida_sport", "chapas_neg_total", "propias_total", "penaltis_fallados_total", "racha_derrotas",
  "racha_sin_gol", "racha_sin_asistencia", "racha_con_negativa", "racha_sin_positiva", "racha_suplente", "racha_ausente",
  "ausencias_temporada", "encajados_partido", "encajados_temporada", "amarillas_total", "rojas_total", "rojas_hablar_total",
  "rojas_patada_total", "penaltis_cometidos_total", "dt_derrotas", "dt_racha_derrotas", "dt_peor_diferencia",
  "dt_dif_contra_total", "equipo_racha_derrotas", "media_min", "chapas_neg_equipo", "jugadores_min", "nvp_temporada",
  "chapas_neg_temporada", "nota_media_temporada_min", "nota_media_historica_min", "mercado_lehman_sport",
  "mercado_lehman_total", "mercado_racha_bajada", "mercado_drawdown", "mercado_jornadas_bottom", "retos_derrotas",
  "retos_racha_derrotas", "retos_perdida", "retos_pct_min", "misiones_racha_fallos", "misiones_pct_min", "carta_min",
  "forma_min", "racha_forma_baja", "humo_error_max", "humo_mae_max", "premios_mes_neg", "premios_museo_neg",
]);

export type RecordFilter = { ambito?: string; pol?: string; sec?: string };
/** Filtros del Libro: ámbito (individual | equipo), polaridad (pos | neg) y sección. Sin valor = todo. */
export const matchesFilter = (f: RecordFilter, section: RecordSection, neg: boolean) =>
  (!f.ambito || (f.ambito === "equipo") === (section === "equipo")) && (!f.pol || (f.pol === "neg") === neg) && (!f.sec || f.sec === section);

/** Muestra mínima y criterio (records_params); null = basta con un partido terminado. */
export function recordRule(key: string): string | null {
  if (key === "nota_max" || key === "nota_min") return "Solo cuentan las notas con 5 o más valoraciones.";
  if (key.startsWith("nota_media_")) return "Exige al menos 10 partidos con nota visible.";
  if (key.startsWith("media_")) return "Exige 5 notas visibles en el partido.";
  if (key.startsWith("retos_pct") || key === "dt_pct_victorias" || key.startsWith("humo_mae")) return "Exige al menos 5 partidos o retos resueltos.";
  if (key.startsWith("misiones_pct")) return "Exige al menos 10 misiones resueltas.";
  return null;
}

export type RecordMark = { player_id: string | null; value: number; rank?: number; match_id?: string; jornada?: number | null; played_on?: string; provisional?: boolean };
/** record_detail (0144). */
export type RecordDetail = {
  key: string; dir: "max" | "min"; neg: boolean; section: RecordSection; grain: "P" | "R" | "H" | "T" | "A"; minor: boolean;
  label?: string; emoji?: string;
  value: number | null;
  holders: RecordMark[];
  top: RecordMark[];
  previous: { value: number; owners: string[] } | null;
  broken: number;
  self_improved: number;
  held: { player_id: string; jornadas: number }[];
  history: { type: "ESTABLISHED" | "TIED" | "BROKEN" | "SELF_IMPROVED" | "RECAPTURED"; value: number; owners: string[]; match_id: string; jornada: number | null; played_on: string }[];
};
/** player_records (0144). */
export type PersonalRecord = {
  key: string; dir: "max" | "min"; neg: boolean; section: RecordSection; minor: boolean; label?: string; emoji?: string;
  value: number; absolute: number; distance: number; holds: boolean; shared: boolean; provisional: boolean;
  improved: number; improved_season: boolean; match_id?: string; jornada?: number | null; played_on?: string;
};

/** records_danger (0145). */
export type DangerRecord = { key: string; player_id: string | null; value: number; record: number; distance: number; paused: boolean };

/** Qué hace falta, sin predecir nada. distance 0 = ya iguala una marca compartida o de otro. */
export function dangerText(d: Pick<DangerRecord, "distance" | "paused">): string {
  const need = d.distance === 0 ? "Ya iguala el récord: con una más lo supera."
    : d.distance === 1 ? "Con una más iguala el récord." : `Le faltan ${d.distance} para igualar y ${d.distance + 1} para superarlo.`;
  return d.paused ? `${need} Lleva una jornada sin jugar: si falta otra vez, puede perder la racha.` : need;
}

/** Nombre, emoji y unidad de una clave; las chapas traen nombre y emoji de la BD. */
export function recordDef(r: { key: string; label?: string; emoji?: string }) {
  const d = RECORDS.find((x) => x.key === r.key);
  if (d) return d;
  return {
    key: r.key, section: "chapas" as const, emoji: r.emoji ?? "🎖️", unit: "veces",
    label: r.label ? `${r.label} ${r.key.endsWith(":partido") ? "en un partido" : "en total"}` : recordLabel(r.key),
  };
}
