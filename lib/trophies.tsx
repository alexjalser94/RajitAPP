// Trofeos con icono 3D en /public/trophies/<key>.webp (tienen prioridad sobre el SVG).
export const TROPHY_WEBP = new Set<string>(["amigos_bronco","chupapollas","constante","debutante","diana","el_pupas","fijo_10","fijo_20","fijo_5","impecable","mala_epoca","notable","puchimbol","racha_7","rajado","saco_boxeo","sinverguenza","willy_fog"]);

// Trofeos con icono SVG propio en /public/trophies/<key>.svg; el resto usa su emoji.
export const TROPHY_SVG = new Set<string>([
  "bocas","el_elegido","goat","jirafa","juanma_miranda","la_12","metela_tu","mis_amigos","mvp_1","mvp_3","nirafa","omnipresente","pablo_alfaro","pep_guardiola","pitichi","rey_tangana","rompepiernas","tu_quien_eres","vaya_dia_1","vaya_dia_3",
  "torpe","metepatas","sergio_ramos","deja_intentarlo","triple_20","nueve_mm","pillo","salmonete","francotirador","juninho","puskas","rogerio_ceni","estatua","t_rex",
  "mejor_amigo","hermanos_otra_madre","juan_palomo","caza_tesoros","cristobal_colon","francesco",
  "queso_suizo","punteria_feria","sturridge","dali","terminator","oliver_y_benji","tieso","cerilla","flan",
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
  const ext = TROPHY_WEBP.has(k) ? "webp" : TROPHY_SVG.has(k) ? "svg" : null;
  // eslint-disable-next-line @next/next/no-img-element
  return ext ? <img src={`/trophies/${k}.${ext}`} alt="" className={className ?? "inline-block h-9 w-9"} /> : <span className={className}>{emoji}</span>;
}
