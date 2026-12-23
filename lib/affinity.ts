// Afinidades (0093, opción A): etiquetas, bandas y colores de lo que devuelven player_affinities/affinity_rankings.
// Solo datos públicos (asistencias, partidos juntos, DT, retos); nunca notas, chapas ni votos cruzados.
export type AffinityRelation = { key: string; player_id: string };
export type PlayerAffinities = { enough: boolean; relations: AffinityRelation[]; pairs: { player_id: string; index: number }[] };
export type AffinityPair = { a: string; b: string; index?: number };
export type AffinityRankings = {
  pairs: Required<AffinityPair>[];
  inseparables: AffinityPair[];
  oliver_benji: AffinityPair[];
  mas_queridos: string[];
  menos_queridos: string[];
};

export const RELATIONS: readonly { key: string; label: string; emoji: string }[] = [
  { key: "hermano", label: "Hermano de otra madre", emoji: "🤝" },
  { key: "socio_favorito", label: "Socio favorito", emoji: "🅰️" },
  { key: "cliente_habitual", label: "Cliente habitual", emoji: "🎁" },
  { key: "desagradecido", label: "El desagradecido", emoji: "🙄" },
  { key: "talisman", label: "Talismán", emoji: "🍀" },
  { key: "gafe", label: "Gafe", emoji: "🐈‍⬛" },
  { key: "padrino", label: "Padrino", emoji: "🎩" },
  { key: "entrenador_favorito", label: "Entrenador favorito (es broma)", emoji: "🪑" },
  { key: "victima_favorita", label: "Víctima favorita", emoji: "🎯" },
  { key: "bestia_negra", label: "Bestia negra", emoji: "😈" },
  { key: "enemigo_intimo", label: "Enemigo íntimo", emoji: "⚔️" },
];

// Bandas del índice publicado (múltiplo de 5), spec §3.
const BANDS: readonly [number, string][] = [
  [10, "Enemigos irreconciliables"],
  [25, "Guerra abierta"],
  [40, "No se pueden ni ver"],
  [49, "Tensión en el vestuario"],
  [50, "Relación neutral"],
  [60, "Compañeros de trabajo"],
  [75, "Buen rollito"],
  [90, "Hermanos de otra madre"],
  [99, "Pareja de hecho"],
  [100, "Matrimonio futbolístico"],
];

export function affinityLabel(index: number | null | undefined): string | null {
  if (index == null) return null;
  return BANDS.find(([max]) => index <= max)?.[1] ?? BANDS[BANDS.length - 1][1];
}

// Verde > 60, rojo < 40, gris neutro.
export const affinityColor = (index: number) => (index > 60 ? "#22c55e" : index < 40 ? "#ef4444" : "#888888");
