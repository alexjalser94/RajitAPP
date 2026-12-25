// Afinidades (0093, opción A): etiquetas, bandas y colores de lo que devuelven player_affinities/affinity_rankings.
// Solo datos públicos (asistencias, partidos juntos, DT, retos); nunca notas, chapas ni votos cruzados.
export type AffinityRelation = { key: string; player_id: string };
export type PlayerAffinities = { enough: boolean; relations: AffinityRelation[]; pairs: { player_id: string; index: number }[] };
export type AffinityPair = { a: string; b: string; index?: number };
export type AffinityRankings = {
  pairs: Required<AffinityPair>[];
  inseparables: AffinityPair[];
  oliver_benji: AffinityPair[];
  archienemigos: AffinityPair[];
  enchufados: { player_id: string; coach_id: string }[];
  mas_queridos: string[];
  menos_queridos: string[];
};

export const RELATIONS: readonly { key: string; label: string; emoji: string }[] = [
  { key: "hermano", label: "Hermano de otra madre", emoji: "🤝" },
  { key: "socio_favorito", label: "Socio favorito", emoji: "🅰️" },
  { key: "cliente_habitual", label: "Cliente habitual", emoji: "⚽" },
  { key: "oliver_benji", label: "Oliver y Benji", emoji: "👬" },
  { key: "desagradecido", label: "El desagradecido", emoji: "📦" },
  { key: "talisman", label: "Talismán", emoji: "🍀" },
  { key: "gafe", label: "Gafe", emoji: "🐈‍⬛" },
  { key: "padrino", label: "Padrino", emoji: "👔" },
  { key: "entrenador_favorito", label: "El fabricante de banquillos", emoji: "🪑" },
  { key: "bestia_negra", label: "Bestia negra", emoji: "👹" },
  { key: "victima_favorita", label: "Víctima favorita", emoji: "🎯" },
  { key: "archienemigo", label: "Archienemigo", emoji: "⚔️" },
  { key: "tu_ruina", label: "Tu ruina", emoji: "💸" },
  { key: "tu_cajero", label: "Tu cajero automático", emoji: "🏦" },
  { key: "enemigo_intimo", label: "Enemigo íntimo", emoji: "😒" },
];

// Bandas de la Química publicada (múltiplo de 5), spec §7.1. `to` = límite superior exclusivo (tramo del velocímetro).
export const BANDS = [
  { to: 10, label: "Enemigos irreconciliables", color: "#DC2626" },
  { to: 25, label: "Guerra abierta", color: "#F97316" },
  { to: 40, label: "Tensión en el vestuario", color: "#F59E0B" },
  { to: 60, label: "Compañeros de trabajo", color: "#9CA3AF" },
  { to: 75, label: "Buen rollito", color: "#84CC16" },
  { to: 90, label: "Hermanos de otra madre", color: "#22C55E" },
  { to: 100, label: "Matrimonio futbolístico", color: "#15803D" },
];

const band = (index: number) => BANDS.find((b) => index < b.to) ?? BANDS[BANDS.length - 1];

export const affinityLabel = (index: number | null | undefined): string | null => (index == null ? null : band(index).label);
export const affinityColor = (index: number) => band(index).color;
