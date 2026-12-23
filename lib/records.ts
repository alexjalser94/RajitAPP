// Récords históricos (A6): claves, nombres y secciones de lo que devuelve records_book (0092). Sin lógica de cálculo.
export type RecordSection = "partido" | "acumulado" | "racha" | "equipo" | "mercado" | "retos" | "forma";

export type RecordHolder = { player_id: string | null; match_id?: string; jornada?: number | null; played_on?: string };
export type RecordRow = {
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
];
