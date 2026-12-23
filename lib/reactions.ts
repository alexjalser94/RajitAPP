// Reacciones con emoji a los comentarios anónimos (migración 0083).
// OJO: esta lista vive en CINCO sitios que deben cambiar a la vez: aquí, el CHECK de comment_reactions.emoji (0083),
// el CHECK de news_reactions.emoji (0096), set_comment_reaction (0083) y set_news_reaction (0096).
// Añadir o renombrar un emoji = migración nueva + este fichero.
export const REACTIONS = [
  { key: "like", emoji: "👍", label: "Me gusta" },
  { key: "haha", emoji: "😂", label: "Me parto" },
  { key: "fire", emoji: "🔥", label: "Fuego" },
  { key: "wow", emoji: "😮", label: "Sorpresa" },
  { key: "clap", emoji: "👏", label: "Aplausos" },
  { key: "skull", emoji: "💀", label: "Muerto" },
] as const;

export type ReactionKey = (typeof REACTIONS)[number]["key"];

// counts es null con la votación abierta (en vivo): solo se ve la reacción propia, sin recuentos.
export type Reactions = { counts: Partial<Record<ReactionKey, number>> | null; mine: ReactionKey | null };

// key/reactions pueden faltar si la BD aún no tiene 0083: entonces el comentario no es reaccionable.
export type CommentItem = { key?: string; text: string; reactions?: Reactions };
