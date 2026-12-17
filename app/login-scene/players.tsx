import { BOOT, GREEN, GREEN_D, K, OUT, STRIPE, WHITE, YELLOW } from "./anim";

const SKIN = "#E9B98F"; // el 6
const HAIR6 = "#2A1B12";
const INK = "#2A1610";
const SHADOW = { fill: "#04140A", fillOpacity: 0.3 } as const;

// ── Jugadores: figura de 60 de alto con los pies en y=0 (cabeza ≈ 1/7); cada articulación gira sobre su origen ──
type LegProps = { x: number; th?: string; kn?: string; d1?: number; ks?: number; skin: string; shorts?: string; sock?: string; front?: boolean };
/** `ks` acorta la pantorrilla (de rodillas, vista desde atrás). */
function Leg({ x, th, kn, d1 = 0, ks, skin, shorts = WHITE, sock = "#EEF1F4", front }: LegProps) {
  return (
    <g transform={`translate(${x} -30.2) rotate(${d1})`}>
      <g className={th}>
        <path d="M-2.6,0L-2.1,14Q0,15.6 2.1,14L2.6,0Z" fill={skin} {...OUT} />
        <circle cy={14} r={2} fill={skin} />
        <g transform={`translate(0 14)${ks ? ` scale(1 ${ks})` : ""}`}>
          <g className={kn}>
            <path d="M-2.1,-1Q-3,4.5 -1.7,13.2H1.7Q2.7,4.5 2.1,-1Z" fill={skin} {...OUT} />
            <path d="M-2.35,6.2H2.3L1.8,13.6H-1.8Z" fill={sock} {...OUT} />
            {front ? <ellipse cx={0.3} cy={15} rx={2.9} ry={1.7} fill={BOOT} /> : <path d="M-2,12.8H1.9L5.6,14.5Q6.6,16.2 4.9,16.2H-2.1Q-2.8,14.4 -2,12.8Z" fill={BOOT} />}
          </g>
        </g>
        <path d="M-3.6,-3.2H3.6L3.9,7.2H-3.9Z" fill={shorts} {...OUT} />
      </g>
    </g>
  );
}

type ArmProps = { x: number; m?: 1 | -1; sh?: string; el?: string; d1?: number; d2?: number; skin: string; shirt?: string; glove?: boolean };
function Arm({ x, m = 1, sh, el, d1 = 0, d2 = 0, skin, shirt = GREEN, glove }: ArmProps) {
  return (
    <g transform={`translate(${x} -48) scale(${m} 1) rotate(${d1})`}>
      <g className={sh}>
        <rect x={-1.7} y={4} width={3.4} height={6.6} rx={1.7} fill={skin} {...OUT} />
        <g transform={`translate(0 9.5) rotate(${d2})`}>
          <g className={el}>
            <rect x={-1.5} y={-1.2} width={3} height={9.6} rx={1.5} fill={skin} {...OUT} />
            <circle cy={9} r={glove ? 2.3 : 1.75} fill={glove ? "#fff" : skin} {...OUT} />
          </g>
        </g>
        <path d="M-2.7,-1.4Q0,-3 2.7,-1.4L2.4,6.4H-2.4Z" fill={shirt} {...OUT} />
        {!glove && <path d="M-0.9,-2V6.1M0,-2.3V6.1M0.9,-2V6.1" fill="none" stroke={STRIPE} strokeWidth={0.5} />}
      </g>
    </g>
  );
}

const TORSO = "M-3,-50.4L-7.7,-48.7Q-8.3,-46.5 -7.4,-43.5L-6.5,-31.4H6.5L7.4,-43.5Q8.3,-46.5 7.7,-48.7L3,-50.4";
const PELVIS = "M-6.6,-33.6H6.6L7,-27H-7Z";

/** Camiseta FF: tres rayas en los hombros, cuello de pico, nube «ff» y rótulo en el pecho; de espaldas, lisa para nombre y dorsal. */
function Torso({ back, skin, shirt = GREEN, kit = true }: { back?: boolean; skin: string; shirt?: string; kit?: boolean }) {
  return (
    <>
      <path d="M-3,-50.6L0,-46.2L3,-50.6L1.9,-53H-1.9Z" fill={skin} {...OUT} />
      <path d={`${TORSO}${back ? "Q0,-48.8 -3,-50.4" : "L0,-46.4"}Z`} fill={shirt} {...OUT} />
      <path d="M2.6,-50.2L7.7,-48.7Q8.3,-46.5 7.4,-43.5L6.5,-31.4H3.4Q4.8,-40 2.6,-50.2Z" fill="#000" fillOpacity={0.13} />
      <path d="M-6.5,-47.4Q-6.2,-42 -5.7,-36" fill="none" stroke="#fff" strokeOpacity={0.2} strokeWidth={1.1} strokeLinecap="round" />
      <path d={back ? "M-6.4,-36Q-5.4,-35.2 -4.6,-35.6M6.3,-38Q5.4,-37.2 4.6,-37.6" : "M-5.6,-35.4Q-2.6,-34 -0.6,-35.2M5.4,-37Q3.2,-35.8 1.6,-36.4M-6.5,-42.8Q-5,-41.8 -4,-42.4"} fill="none" stroke="#000" strokeOpacity={0.3} strokeWidth={0.45} strokeLinecap="round" />
      {kit && <path d="M-3.5,-50.1L-7.5,-48.6M-3.3,-49.2L-7.7,-47.6M-3.1,-48.3L-7.8,-46.6M3.5,-50.1L7.5,-48.6M3.3,-49.2L7.7,-47.6M3.1,-48.3L7.8,-46.6" fill="none" stroke={STRIPE} strokeWidth={0.5} />}
      {back ? (
        <>
          <text y={-44.5} textAnchor="middle" fontSize={3.5} letterSpacing={0.35} fill="#fff">
            LUIS
          </text>
          <text y={-33.5} textAnchor="middle" fontSize={10.5} fill="#fff" stroke={GREEN_D} strokeWidth={0.4} paintOrder="stroke">
            6
          </text>
        </>
      ) : (
        <>
          <path d="M-3,-50.4L0,-46.4L3,-50.4" fill="none" stroke="#fff" strokeWidth={0.7} strokeLinejoin="round" />
          <g transform="translate(3.3 -44.3)">
            <path d="M-1.9,1.1Q-2.9,1.1 -2.9,0.1Q-2.9,-0.8 -1.9,-0.9Q-1.6,-2.3 0,-2.3Q1.6,-2.3 1.9,-0.9Q2.9,-0.8 2.9,0.1Q2.9,1.1 1.9,1.1Z" fill="#fff" />
            <text y={0.7} textAnchor="middle" fontSize={2.5} fontStyle="italic" fill={shirt}>
              ff
            </text>
          </g>
          <text y={-39.4} textAnchor="middle" fontSize={1.75} fill="#fff" textLength={11.6} lengthAdjust="spacingAndGlyphs">
            FFVIDEOSISTEMAS
          </text>
        </>
      )}
    </>
  );
}

/** Cabeza sin rasgos (origen en la base del cráneo); de espaldas el pelo la cubre entera. */
function Head({ skin, hair }: { skin: string; hair: string }) {
  return (
    <>
      <circle cx={-3.9} cy={-3.7} r={1} fill={skin} {...OUT} />
      <circle cx={3.9} cy={-3.7} r={1} fill={skin} {...OUT} />
      <ellipse cy={-4.2} rx={3.9} ry={4.7} fill={skin} {...OUT} />
      <path d={hair} fill={hair === HAIR_BACK ? HAIR6 : undefined} {...OUT} />
    </>
  );
}
const HAIR_BACK = "M-4.1,-2.6Q-4.8,-9.7 0,-9.6Q4.8,-9.7 4.1,-2.6Q2.2,-0.9 0,-1Q-2.2,-0.9 -4.1,-2.6Z";
const HAIR = [
  "M-4.1,-4.6Q-4.7,-9.6 0,-9.5Q4.7,-9.6 4.1,-4.6Q2.8,-7 0,-6.8Q-2.8,-7 -4.1,-4.6Z",
  "M-4.4,-3.8Q-5.6,-10.5 0,-10.4Q5.6,-10.5 4.4,-3.8Q3.4,-6.6 0,-6.4Q-3.4,-6.6 -4.4,-3.8Z",
  "M-4.1,-4.8Q-4.4,-9.4 0,-9.4Q4.4,-9.4 4.1,-4.8Q3,-7.4 -1.5,-7.6Q-3.2,-6.6 -4.1,-4.8Z",
];

const EYES = (
  <>
    <circle cx={-1.5} cy={-4.1} r={0.6} fill={INK} stroke="none" />
    <circle cx={1.5} cy={-4.1} r={0.6} fill={INK} stroke="none" />
  </>
);
/** Gestos: neutro, aburrido (portero), aturdido (ojos en espiral), risa y burla. */
const FACES = {
  neutral: (
    <>
      {EYES}
      <path d="M-1.2,-1.9Q0,-1.1 1.2,-1.9" />
    </>
  ),
  bored: <path d="M-2.3,-4.3H-0.8M0.8,-4.3H2.3M-1.1,-1.6H1.1" />,
  dizzy: <path d="M-1.9,-4.2a.3,.3 0 0 1 .6,0a.6,.6 0 0 1 -1.2,0a.9,.9 0 0 1 1.8,0M1.3,-4.2a.3,.3 0 0 1 .6,0a.6,.6 0 0 1 -1.2,0a.9,.9 0 0 1 1.8,0M-1.6,-1.5q.4,-.7 .8,0t.8,0t.8,0t.8,0" strokeWidth={0.42} />,
  laugh: (
    <>
      <path d="M-2.3,-3.8L-1.5,-4.7L-0.7,-3.8M0.7,-3.8L1.5,-4.7L2.3,-3.8" />
      <path d="M-1.6,-2.4H1.6Q1.3,-0.2 0,-0.2Q-1.3,-0.2 -1.6,-2.4Z" fill={INK} strokeWidth={0.3} />
    </>
  ),
  tongue: (
    <>
      {EYES}
      <path d="M-1.4,-2.1H1.4" />
      <path d="M-1.1,-2.1V-0.1Q0,1.3 1.1,-0.1V-2.1Z" fill="#EC5C86" strokeWidth={0.35} />
    </>
  ),
};

type MateProps = {
  num: number;
  skin: string;
  hair: string;
  hs: number;
  gk?: boolean;
  /** [hombro, codo] del brazo izquierdo; el derecho es su espejo salvo `armR`. */
  arms?: [number, number];
  armR?: [number, number];
  /** Gestos apilados; con clase, se muestran por turnos. */
  faces?: [keyof typeof FACES, string?][];
  body?: string;
  shadow?: boolean;
};
/** Jugador de frente con los pies en el origen. El portero posa en jarras. */
export function Mate({ num, skin, hair, hs, gk, arms = gk ? [40, -92] : [7, -8], armR = arms, faces = [["neutral"]], body, shadow = true }: MateProps) {
  const shirt = gk ? "#F29B1D" : GREEN, shorts = gk ? "#1F232B" : WHITE;
  const arm = { skin, shirt, glove: gk };
  const leg = { skin, shorts, sock: gk ? shirt : undefined, front: true };
  return (
    <>
      {shadow && <ellipse cx={5} cy={0.8} rx={13} ry={3.1} {...SHADOW} />}
      <Leg x={-3.2} d1={3} {...leg} />
      <Leg x={3.2} d1={-3} {...leg} />
      <path d={PELVIS} fill={shorts} {...OUT} />
      <text x={-3.4} y={-24.4} textAnchor="middle" fontSize={4.6} fill={gk ? "#fff" : GREEN_D}>
        {num}
      </text>
      <g className={body}>
        <Torso skin={skin} shirt={shirt} kit={!gk} />
        <g transform="translate(0 -51)">
          <g fill={hair}>
            <Head skin={skin} hair={HAIR[hs]} />
          </g>
          {faces.map(([f, c]) => (
            <g key={f} className={c} fill="none" stroke={INK} strokeWidth={0.55} strokeLinecap="round">
              {FACES[f]}
            </g>
          ))}
        </g>
        <Arm x={-7.6} d1={arms[0]} d2={arms[1]} {...arm} />
        <Arm x={7.6} m={-1} d1={armR[0]} d2={armR[1]} {...arm} />
      </g>
    </>
  );
}

/**
 * El 6 visto desde atrás, con «LUIS» y el dorsal a la vista.
 * `run`: carrera hacia el fondo · `charge`: plantado cargando la técnica · `knees`: de rodillas con las manos a la cabeza.
 */
export function HeroBack({ pose }: { pose: "run" | "charge" | "knees" }) {
  const run = pose === "run", charge = pose === "charge", knees = pose === "knees";
  const c = (n: string) => (run ? `ls-${n}` : undefined);
  const arm = (i: 0 | 1) => (
    <Arm x={i ? 8.2 : -8.2} m={i ? -1 : 1} sh={run ? `ls-rs${i}` : knees ? "ls-ha" : undefined} el={run ? `ls-re${i}` : knees ? "ls-he" : undefined} d1={charge ? 34 : 0} d2={charge ? -24 : 0} skin={SKIN} />
  );
  const leg = { skin: SKIN, front: true, ks: knees ? 0.3 : undefined };
  return (
    <g transform={knees ? "translate(0 11.3)" : undefined}>
      <g className={c("rb")}>
        <Leg x={-3.2} d1={charge ? 11 : 0} th={c("rl0")} kn={c("rk0")} {...leg} />
        <Leg x={3.2} d1={charge ? -11 : 0} th={c("rl1")} kn={c("rk1")} {...leg} />
        <path d={PELVIS} fill={WHITE} {...OUT} />
        <g transform="translate(0 -30.2)">
          <g className={c("rt")}>
            <g transform="translate(0 30.2)">
              {/* corriendo, los brazos van por detrás del torso; de rodillas, las manos quedan sobre la nuca */}
              {!knees && arm(0)}
              {!knees && arm(1)}
              <Torso back skin={SKIN} />
              <g transform="translate(0 -51)">
                <g className={knees ? "ls-hh" : undefined}>
                  <Head skin={SKIN} hair={HAIR_BACK} />
                </g>
              </g>
              {knees && arm(0)}
              {knees && arm(1)}
            </g>
          </g>
        </g>
      </g>
    </g>
  );
}

/** El 6 de espaldas en tres cuartos, corriendo hacia la derecha (plano lateral de seguimiento). */
export function HeroSide() {
  return (
    <g className="ls-hop">
      <Leg x={-2.2} th="ls-ta" kn="ls-ka" skin={SKIN} />
      <Leg x={2.2} th="ls-tb" kn="ls-kb" skin={SKIN} />
      <path d={PELVIS} fill={WHITE} {...OUT} />
      <g transform="translate(0 -30.2)">
        <g className="ls-up">
          <g transform="translate(0 30.2)">
            <Arm x={-8.2} sh="ls-sl" el="ls-el" skin={SKIN} />
            <Arm x={8.2} sh="ls-sr" el="ls-er" skin={SKIN} />
            <Torso back skin={SKIN} />
            <g transform="translate(0 -51)">
              <Head skin={SKIN} hair={HAIR_BACK} />
            </g>
          </g>
        </g>
      </g>
    </g>
  );
}

/** Balón: el del logo, radio 3,6 centrado en el origen. */
export function Ball() {
  return (
    <>
      <circle r={3.6} fill={YELLOW} stroke={K} strokeWidth={0.8} />
      <path d="M0,-1.4L1.4,-0.4L0.9,1.2H-0.9L-1.4,-0.4ZM0,-1.4V-3.6M1.4,-0.4L3.4,-1.1M0.9,1.2L2.1,2.9M-0.9,1.2L-2.1,2.9M-1.4,-0.4L-3.4,-1.1" fill={K} stroke={K} strokeWidth={0.6} strokeLinejoin="round" />
    </>
  );
}

/** Pie del 6 visto desde sus propios ojos: bota con la puntera hacia el fondo y media blanca. */
export function PovFoot() {
  return (
    <>
      <path d="M-7,11L-8,46H8L7,11Z" fill={WHITE} {...OUT} />
      <path d="M-7.6,13Q-9,-6 0,-13Q9,-6 7.6,13Q0,16 -7.6,13Z" fill={BOOT} />
      <path d="M-3,-4H3M-3.4,0H3.4M-3.4,4H3.4" fill="none" stroke="#fff" strokeOpacity={0.6} strokeWidth={0.9} strokeLinecap="round" />
    </>
  );
}

const BOLTS = ["M-24,-50L-18,-44L-22,-38L-14,-30", "M22,-62L17,-54L23,-48L16,-40", "M-20,-12L-14,-19L-19,-25", "M18,-16L24,-25L19,-30L25,-38", "M-7,-79L-2,-71L-8,-65", "M11,-82L6,-75L12,-70"];
/** Aura de técnica especial alrededor de una figura (pies en el origen), con rayos opcionales. */
export function Aura({ bolts = true }: { bolts?: boolean }) {
  return (
    <>
      <g className="ls-au">
        <path d="M-19,0Q-27,-22 -17,-42Q-22,-58 -9,-69Q-9,-82 -2,-76Q2,-92 8,-72Q21,-64 16,-44Q27,-24 19,0Z" fill={YELLOW} fillOpacity={0.3} />
        <path d="M-13,0Q-19,-22 -12,-40Q-15,-56 -6,-65Q-3,-74 1,-69Q6,-76 8,-62Q15,-54 12,-40Q19,-22 13,0Z" fill="#FFF6B0" fillOpacity={0.32} />
      </g>
      {bolts && BOLTS.map((d, i) => <path key={d} className={`ls-bz${i % 2}`} d={d} fill="none" stroke="#FFFBD0" strokeWidth={0.8} strokeLinejoin="round" strokeLinecap="round" />)}
    </>
  );
}
