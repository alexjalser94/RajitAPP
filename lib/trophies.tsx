// Trofeos con icono SVG propio en /public/trophies/<key>.svg; el resto usa su emoji.
export const TROPHY_SVG = new Set<string>([
  "bocas","constante","debutante","diana","el_elegido","fijo_10","fijo_20","fijo_5","goat","jirafa","juanma_miranda","la_12","metela_tu","mis_amigos","mvp_1","mvp_3","nirafa","notable","omnipresente","pablo_alfaro","pep_guardiola","pitichi","racha_7","rajado","rey_tangana","rompepiernas","saco_boxeo","tu_quien_eres","vaya_dia_1","vaya_dia_3",
  "torpe","metepatas","sergio_ramos","deja_intentarlo","triple_20","nueve_mm","pillo","salmonete","francotirador","juninho","puskas","rogerio_ceni","puchimbol","amigos_bronco","estatua","t_rex","el_pupas","sinverguenza","willy_fog",
  "mejor_amigo","hermanos_otra_madre","juan_palomo","impecable","chupapollas","caza_tesoros","cristobal_colon","francesco",
  "mala_epoca","queso_suizo","punteria_feria","sturridge","dali","terminator","oliver_y_benji","tieso","cerilla","flan",
]);

// Animación al pulsar el trofeo (keyframes en globals.css); por defecto "boing".
export const TROPHY_ANIM: Record<string, string> = {
  torpe: "fall",
  capucha_al_bus: "fly", pillo: "fall", metepatas: "shake", sergio_ramos: "fly", deja_intentarlo: "sad",
  nueve_mm: "kick", francotirador: "kick", triple_20: "zoom", salmonete: "wobble", juninho: "fly",
  puskas: "flip", rogerio_ceni: "kick", puchimbol: "punch", amigos_bronco: "boing", estatua: "freeze",
  t_rex: "boing", el_pupas: "wobble", sinverguenza: "fly", willy_fog: "fly",
  mvp_1: "spin", mvp_3: "spin", goat: "spin", el_elegido: "spin", pep_guardiola: "spin",
  rajado: "sad", saco_boxeo: "punch", juanma_miranda: "sad", bocas: "shake", rey_tangana: "shake",
  rompepiernas: "kick", pablo_alfaro: "kick", vaya_dia_1: "wobble", vaya_dia_3: "wobble",
  mejor_amigo: "boing", hermanos_otra_madre: "boing", juan_palomo: "kick", impecable: "zoom",
  chupapollas: "wobble", caza_tesoros: "spin", cristobal_colon: "spin", francesco: "shake",
};

export function TrophyIcon({ k, emoji, className }: { k: string; emoji: string; className?: string }) {
  // eslint-disable-next-line @next/next/no-img-element
  return TROPHY_SVG.has(k) ? <img src={`/trophies/${k}.svg`} alt="" className={className ?? "inline-block h-9 w-9"} /> : <span className={className}>{emoji}</span>;
}
