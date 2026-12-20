// Firma corta y estable de la respuesta de match_live_results (mismo resultado en servidor y cliente).
function stable(v: unknown): string {
  if (Array.isArray(v)) return `[${v.map(stable).join(",")}]`;
  if (v && typeof v === "object") {
    const o = v as Record<string, unknown>;
    return `{${Object.keys(o).sort().map((k) => `${JSON.stringify(k)}:${stable(o[k])}`).join(",")}}`;
  }
  return JSON.stringify(v) ?? "null";
}

export function liveSignature(live: { state?: string; results?: unknown } | null | undefined): string {
  // El estado "waiting" del RPC antiguo equivale a "live" sin resultados.
  const state = live?.state === "waiting" ? "live" : live?.state ?? "none";
  const s = `${state}|${stable(live?.results ?? [])}`;
  let h = 5381;
  for (let i = 0; i < s.length; i++) h = ((h * 33) ^ s.charCodeAt(i)) >>> 0;
  return `${state}:${s.length}:${h.toString(36)}`;
}

// Firma de cualquier respuesta de RPC (misma en servidor y cliente).
// keys: solo esos campos del objeto (p. ej. para ignorar listas en orden aleatorio).
export const dataSignature = (data: unknown, keys?: string[]) => {
  const d = keys && data && typeof data === "object"
    ? Object.fromEntries(keys.map((k) => [k, (data as Record<string, unknown>)[k] ?? null]))
    : data;
  return liveSignature({ state: "live", results: d ?? null });
};
