// Las RPC de resumen/wrapped devuelven las chapas sin `kind`; claves negativas del catálogo `badges`
// (0001, 0015, 0019, 0047, 0067). Hardcodeado para no migrar; añadir aquí las chapas negativas nuevas.
const NEGATIVE = new Set([
  "escopeta", "coladero", "desaparecido", "fundido", "mantequilla",
  "inofensivo", "dos_zurdos", "turra", "mecha_corta", "vaya_dia_chapa", "fuego_amigo", "tortuga",
]);

export const badgeTone = (key: string) => (NEGATIVE.has(key) ? "text-danger" : "text-success");
