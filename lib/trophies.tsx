// Trofeos con icono SVG propio en /public/trophies/<key>.svg; el resto usa su emoji.
export const TROPHY_SVG = new Set<string>([
  "bocas","constante","debutante","diana","el_elegido","fijo_10","fijo_20","fijo_5","goat","jirafa","juanma_miranda","la_12","metela_tu","mis_amigos","mvp_1","mvp_3","nirafa","notable","omnipresente","pablo_alfaro","pep_guardiola","pitichi","racha_7","rajado","rey_tangana","rompepiernas","saco_boxeo","tu_quien_eres","vaya_dia_1","vaya_dia_3",
]);

export function TrophyIcon({ k, emoji }: { k: string; emoji: string }) {
  // eslint-disable-next-line @next/next/no-img-element
  return TROPHY_SVG.has(k) ? <img src={`/trophies/${k}.svg`} alt="" className="inline-block h-9 w-9" /> : <>{emoji}</>;
}
