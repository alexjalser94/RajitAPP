// Borradores de la votación de cartas en localStorage. La clave incluye al jugador para que otra
// cuenta del mismo navegador no vea ni envíe borradores ajenos.
export const DRAFT_PREFIX = "rajit-cards-draft:";
const OWNED = `${DRAFT_PREFIX}u:`;

export const draftKey = (player: string, campaign: string, target: string) => `${OWNED}${player}:${campaign}:${target}`;

type Store = Pick<Storage, "length" | "key" | "removeItem">;

function removeWhere(s: Store, pred: (k: string) => boolean) {
  const keys: string[] = [];
  for (let i = 0; i < s.length; i++) {
    const k = s.key(i);
    if (k && k.startsWith(DRAFT_PREFIX) && pred(k)) keys.push(k);
  }
  keys.forEach((k) => s.removeItem(k));
}

// Cierre de sesión: fuera todos los borradores del dispositivo.
export const clearAllDrafts = (s: Store) => removeWhere(s, () => true);
// Al cargar: descarta el formato anterior (sin propietario).
export const clearLegacyDrafts = (s: Store) => removeWhere(s, (k) => !k.startsWith(OWNED));
