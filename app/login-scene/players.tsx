import { BOOT, HG, GREEN, GREEN_D, OUT, SAY, STRIPE, WHITE, K, r2 } from "./anim";

// ── Jugadores: figura de 60 de alto con los pies en y=0 (cabeza ≈ 1/7); cada articulación gira sobre su origen ──
type LegProps = { x: number; th?: string; kn?: string; d1?: number; skin: string; shorts?: string; sock?: string; front?: boolean };
function Leg({ x, th, kn, d1 = 0, skin, shorts = WHITE, sock = "#EEF1F4", front }: LegProps) {
  return (
    <g transform={`translate(${x} -30.2) rotate(${d1})`}>
      <g className={th}>
        <path d="M-2.6,0L-2.1,14Q0,15.6 2.1,14L2.6,0Z" fill={skin} {...OUT} />
        <circle cy={14} r={2} fill={skin} />
        <g transform="translate(0 14)">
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

/** Camiseta FF: tres rayas en los hombros, cuello de pico, nube «ff» y rótulo en el pecho; de espaldas, lisa para el dorsal. */
function Torso({ back, skin, shirt = GREEN, kit = true }: { back?: boolean; skin: string; shirt?: string; kit?: boolean }) {
  return (
    <>
      <path d="M-3,-50.6L0,-46.2L3,-50.6L1.9,-53H-1.9Z" fill={skin} {...OUT} />
      <path d={`${TORSO}${back ? "Q0,-48.8 -3,-50.4" : "L0,-46.4"}Z`} fill={shirt} {...OUT} />
      <path d="M2.6,-50.2L7.7,-48.7Q8.3,-46.5 7.4,-43.5L6.5,-31.4H3.4Q4.8,-40 2.6,-50.2Z" fill="#000" fillOpacity={0.13} />
      <path d="M-6.5,-47.4Q-6.2,-42 -5.7,-36" fill="none" stroke="#fff" strokeOpacity={0.2} strokeWidth={1.1} strokeLinecap="round" />
      <path d={back ? "M-6.4,-36Q-5.4,-35.2 -4.6,-35.6M6.3,-38Q5.4,-37.2 4.6,-37.6M-6.6,-42.8Q-5.6,-42 -4.8,-42.4" : "M-5.6,-35.4Q-2.6,-34 -0.6,-35.2M5.4,-37Q3.2,-35.8 1.6,-36.4M-6.5,-42.8Q-5,-41.8 -4,-42.4"} fill="none" stroke="#000" strokeOpacity={0.3} strokeWidth={0.45} strokeLinecap="round" />
      {kit && <path d="M-3.5,-50.1L-7.5,-48.6M-3.3,-49.2L-7.7,-47.6M-3.1,-48.3L-7.8,-46.6M3.5,-50.1L7.5,-48.6M3.3,-49.2L7.7,-47.6M3.1,-48.3L7.8,-46.6" fill="none" stroke={STRIPE} strokeWidth={0.5} />}
      {!back && (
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

const HAIR = [
  "M-4.1,-4.6Q-4.7,-9.6 0,-9.5Q4.7,-9.6 4.1,-4.6Q2.8,-7 0,-6.8Q-2.8,-7 -4.1,-4.6Z",
  "M-4.4,-3.8Q-5.6,-10.5 0,-10.4Q5.6,-10.5 4.4,-3.8Q3.4,-6.6 0,-6.4Q-3.4,-6.6 -4.4,-3.8Z",
  "M-4.1,-4.8Q-4.4,-9.4 0,-9.4Q4.4,-9.4 4.1,-4.8Q3,-7.4 -1.5,-7.6Q-3.2,-6.6 -4.1,-4.8Z",
];
/** Gesto de reacción de cada compañero (encima de la boca neutra, tapada con un parche de piel). */
const GESTURE = [
  <path key="g" d="M-1.3,-1.7H1.3M-2.3,-5.7L-0.9,-6.1M2.3,-5.7L0.9,-6.1" />,
  <path key="g" d="M-1.2,-1.2Q0,-2.3 1.2,-1.2M-2.2,-5.9L-0.9,-5.5M2.2,-5.9L0.9,-5.5" />,
  <g key="g">
    <path d="M-1.4,-2.1H1.4" />
    <path d="M-1.1,-2.1V-0.1Q0,1.3 1.1,-0.1V-2.1Z" fill="#EC5C86" strokeWidth={0.35} />
  </g>,
];

type MateProps = { x: number; y: number; s?: number; i?: number; num: number; skin: string; hair: string; hs: number; gk?: boolean };
/** Jugador de frente. Los compañeros animan brazos/cabeza/gesto con las clases de su índice; el portero posa en jarras y ni se inmuta. */
export function Mate({ x, y, s = 0.92, i, num, skin, hair, hs, gk }: MateProps) {
  const shirt = gk ? "#F29B1D" : GREEN, shorts = gk ? "#1F232B" : WHITE;
  const cls = (n: string) => (i === undefined ? undefined : `ls-${n}${i}`);
  const arm = { sh: cls("a"), el: cls("e"), skin, shirt, glove: gk, ...(gk ? { d1: 40, d2: -92 } : {}) };
  const face = { fill: "none", stroke: "#2A1610", strokeWidth: 0.55, strokeLinecap: "round" } as const;
  return (
    <g transform={`translate(${x} ${y}) scale(${s})`}>
      <ellipse cx={5} cy={0.8} rx={13} ry={3.1} fill="#04140A" fillOpacity={0.3} />
      <Leg x={-3.2} d1={3} skin={skin} shorts={shorts} sock={gk ? shirt : undefined} front />
      <Leg x={3.2} d1={-3} skin={skin} shorts={shorts} sock={gk ? shirt : undefined} front />
      <path d={PELVIS} fill={shorts} {...OUT} />
      <text x={-3.4} y={-24.4} textAnchor="middle" fontSize={4.6} fill={gk ? "#fff" : GREEN_D}>
        {num}
      </text>
      <g className="ls-bob" style={{ animationDelay: `${-0.4 * (i ?? 3)}s` }}>
        <Torso skin={skin} shirt={shirt} kit={!gk} />
        <g transform="translate(0 -51)">
          <g className={cls("h")}>
            <circle cx={-3.9} cy={-3.7} r={1} fill={skin} {...OUT} />
            <circle cx={3.9} cy={-3.7} r={1} fill={skin} {...OUT} />
            <ellipse cy={-4.2} rx={3.9} ry={4.7} fill={skin} {...OUT} />
            <path d={HAIR[hs]} fill={hair} {...OUT} />
            <circle cx={-1.5} cy={-4.1} r={0.6} fill="#2A1610" />
            <circle cx={1.5} cy={-4.1} r={0.6} fill="#2A1610" />
            <path d="M-1.2,-1.9Q0,-1.1 1.2,-1.9" {...face} />
            {i !== undefined && (
              <>
                <g className={`ls-on${i}`} {...face}>
                  <ellipse cy={-1.7} rx={1.9} ry={1.1} fill={skin} stroke="none" />
                  {GESTURE[i]}
                </g>
                <g className="ls-miss">
                  <ellipse cy={-1.7} rx={1.9} ry={1.1} fill={skin} />
                  <ellipse cy={-1.5} rx={0.95} ry={1.25} fill="#2A1610" />
                </g>
              </>
            )}
          </g>
        </g>
        <Arm x={-7.6} {...arm} />
        <Arm x={7.6} m={-1} {...arm} />
      </g>
    </g>
  );
}

/** Bocadillo que viaja con el 6: el origen del rebote es la punta del rabito, sobre su cabeza. */
function Bubble({ i }: { i: number }) {
  const lines = SAY[i];
  const w = Math.max(...lines.map((t) => t.length)) * 6.6 + 16, h = lines.length * 13.5 + 8;
  const bot = -88, top = bot - h, l = r2(-10 - w / 2), R = r2(-10 + w / 2), r = 7;
  return (
    <g transform="translate(3 -71)">
      <g className={`ls-b${i}`}>
        <g transform="translate(-3 71)" data-say={i}>
          <path d={`M${l + r},${top}H${R - r}Q${R},${top} ${R},${top + r}V${bot - r}Q${R},${bot} ${R - r},${bot}H9L3,${bot + 17}L1,${bot}H${l + r}Q${l},${bot} ${l},${bot - r}V${top + r}Q${l},${top} ${l + r},${top}Z`} fill="#fff" stroke={K} strokeWidth={1.1} strokeLinejoin="round" />
          {lines.map((t, j) => (
            <text key={t} x={-10} y={top + 15 + j * 13.5} textAnchor="middle" fontSize={11.5} fill="#111">
              {t}
            </text>
          ))}
        </g>
      </g>
    </g>
  );
}

/** El 6, visto de espaldas en tres cuartos: dorsal a la vista mientras corre hacia la portería derecha. */
export function Hero() {
  const skin = "#E9B98F", hair = "#2A1B12";
  return (
    <g className="ls-mv">
      <g transform={`translate(0 ${HG})`}>
        <g className="ls-fd">
          <ellipse cx={6} cy={1} rx={15} ry={3.5} fill="#04140A" fillOpacity={0.32} />
          <g transform="scale(1.1)">
            <g className="ls-hop">
              <Leg x={-2.2} th="ls-ta" kn="ls-ka" skin={skin} />
              <Leg x={2.2} th="ls-tb" kn="ls-kb" skin={skin} />
              <path d={PELVIS} fill={WHITE} {...OUT} />
              <g transform="translate(0 -30.2)">
                <g className="ls-up">
                  <g transform="translate(0 30.2)">
                    {/* brazos por detrás del torso: de espaldas, el que va adelante queda tapado */}
                    <Arm x={-8.2} sh="ls-sl" el="ls-el" skin={skin} />
                    <Arm x={8.2} sh="ls-sr" el="ls-er" skin={skin} />
                    <Torso back skin={skin} />
                    <text y={-35.3} textAnchor="middle" fontSize={12.5} fill="#fff" stroke={GREEN_D} strokeWidth={0.5} paintOrder="stroke">
                      6
                    </text>
                    <g transform="translate(0 -51)">
                      <g className="ls-hd">
                        <circle cx={-3.9} cy={-3.7} r={1} fill={skin} {...OUT} />
                        <circle cx={3.9} cy={-3.7} r={1} fill={skin} {...OUT} />
                        <ellipse cy={-4.2} rx={3.9} ry={4.7} fill={skin} {...OUT} />
                        <path d="M-4.1,-2.6Q-4.8,-9.7 0,-9.6Q4.8,-9.7 4.1,-2.6Q2.2,-0.9 0,-1Q-2.2,-0.9 -4.1,-2.6Z" fill={hair} {...OUT} />
                      </g>
                    </g>
                  </g>
                </g>
              </g>
            </g>
          </g>
        </g>
        {SAY.map((_, i) => (
          <Bubble key={i} i={i} />
        ))}
      </g>
    </g>
  );
}
