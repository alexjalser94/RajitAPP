// Los 70 trofeos tienen icono 3D en /public/trophies/<key>.webp.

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

export function TrophyIcon({ k, className }: { k: string; emoji?: string; className?: string }) {
  // eslint-disable-next-line @next/next/no-img-element
  return <img src={`/trophies/${k}.webp`} alt="" className={className ?? "inline-block h-9 w-9"} />;
}
