/**
 * Escena decorativa del login (Server Component, SVG + CSS, sin JS en cliente).
 * El 6 de FF Videosistemas cruza el campo rajando de sus propios compañeros (bocadillos de cómic),
 * llega al área, tira... y la manda a las nubes. Bucle de 9 s; todo cuelga del mismo reloj.
 * Sin animación (prefers-reduced-motion) queda el fotograma base: el 6 con el balón soltándole una pulla al 3.
 */

const LOOP = 9; // s
const RUN = 58; // % en que llega a la zona de tiro
const KICK = 62; // % del golpeo
const MISS = 65.5; // % en que el equipo ve que se va fuera
const RESET = 95; // % en que todo se recompone
const HG = 180; // suelo del protagonista
const X0 = -26; // x de salida (fuera de plano)
const XK = 280; // x donde arma el tiro
const V = (XK - X0) / RUN; // px por % de bucle
const STILL_X = 112; // x del 6 en el fotograma fijo

const K = "#0B0B0B";
const YELLOW = "#FFD700";
const GREEN = "#1FA04A";
const GREEN_D = "#127536";
const WHITE = "#F6F8FA";
const STRIPE = "#E6F3FF";
const BOOT = "#17181C";
const G1 = "#3F7F3A";
const G2 = "#498B41";
const OUT = { stroke: "#0D2616", strokeWidth: 0.6, strokeLinejoin: "round" } as const;

const MATES = [
  { x: 72, y: 153, num: 3, skin: "#F0C7A0", hair: "#3A2414", hs: 0 },
  { x: 150, y: 157, num: 9, skin: "#C98F62", hair: "#17120F", hs: 1 },
  { x: 226, y: 153, num: 11, skin: "#8A5A3C", hair: "#0F0D0C", hs: 2 },
];
const SAY = [["¡Pásala, hombre!"], ["Menudo control…"], ["¡Corre, que", "no es tarde!"], ["¡Me ha", "botado mal!"]];
/** % en que suelta cada pulla: justo al rebasar al compañero. */
const HIT = MATES.map((m) => (m.x + 10 - X0) / V);

// ── CSS generado: fotograma fijo (base) + animaciones, todas sobre el mismo reloj ──
type Stop = [number, string];
const r2 = (n: number) => Math.round(n * 100) / 100;
/** Siempre la misma lista de funciones para que el navegador interpole sin saltos. */
const tf = (x = 0, y = 0, deg = 0, sx = 1, sy = sx) => `transform:translate(${x}px,${y}px) rotate(${deg}deg) scale(${sx},${sy})`;
const rot = (d: number) => `transform:rotate(${d}deg)`;
const tx = (x: number) => `transform:translateX(${r2(x)}px)`;

const base: string[] = [];
const keys: string[] = [];
/** Registra una clase: `still` es su estado sin animación; `stops`, su recorrido en el bucle. */
const A = (name: string, still: string, stops: Stop[], timing = "linear") => {
  base.push(`.ls-${name}{${still}}`);
  keys.push(`@keyframes ls-${name}{${stops.map(([p, c]) => `${r2(p)}%{${c}}`).join("")}}.ls-${name}{animation:ls-${name} ${LOOP}s ${timing} infinite}`);
};
const vis = (a: number, b: number): Stop[] => [[0, "opacity:0"], [a - 0.01, "opacity:0"], [a, "opacity:1"], [b - 0.01, "opacity:1"], [b, "opacity:0"], [100, "opacity:0"]];
/** Aparece con rebote en `a` y se desvanece en `b`. */
const pop = (a: number, b: number): Stop[] => {
  const off = `opacity:0;${tf(0, 0, 0, 0.5)}`;
  return [[0, off], [a - 0.01, off], [a, `opacity:1;${tf(0, 0, 0, 0.5)}`], [a + 1.5, `opacity:1;${tf(0, 0, 0, 1.06)}`], [a + 2.5, `opacity:1;${tf()}`], [b, `opacity:1;${tf()}`], [b + 1.5, `opacity:0;${tf(0, -3)}`], [100, `opacity:0;${tf(0, -3)}`]];
};

// Carrera: 4 fases por zancada (apoyo delante, bajo el cuerpo, impulso atrás, recogida), una cada 2 %.
const TH = [-38, -5, 26, -12]; // muslo
const KN = [8, 18, 50, 100]; // rodilla
const SH = [30, 0, -35, 0]; // hombro (contrario a la pierna de su lado)
const EL = [-70, -80, -95, -80]; // codo
const cyc = (f: (k: number) => string): Stop[] => Array.from({ length: RUN / 2 + 1 }, (_, k): Stop => [k * 2, f(k)]);
const after = (...s: [number, number][]): Stop[] => s.map(([p, d]): Stop => [p, rot(d)]);
const pa = (k: number) => (k + 3) % 4; // pierna de apoyo: llega al tiro plantada delante
const pb = (k: number) => (k + 1) % 4; // pierna de golpeo: llega atrás, lista para armar

A("mv", tx(STILL_X), [[0, tx(X0)], [RUN, tx(XK)], [61, tx(XK + 7)], [100, tx(XK + 7)]]);
A("fd", "opacity:1", [[0, "opacity:1"], [RESET, "opacity:1"], [98, "opacity:0"], [100, "opacity:0"]]);
A("hop", tf(0, -1), [...cyc((k) => tf(0, k % 2 ? 0.5 : -1.5)), [60.5, tf(0, 0.6)], [63.5, tf(0, -2)], [66, tf()], [100, tf()]]);
A("up", rot(8), [...cyc((k) => rot(k % 2 ? 9 : 6)), ...after([60.5, -4], [KICK, 2], [63.5, -10], [68, -3], [72, 0], [76, 3], [100, 3])]);
A("ta", rot(TH[0]), [...cyc((k) => rot(TH[pa(k)])), ...after([60.5, -10], [KICK, -2], [63.5, 6], [68, 5], [100, 5])]);
A("ka", rot(KN[0]), [...cyc((k) => rot(KN[pa(k)])), ...after([60.5, 12], [KICK, 6], [63.5, 2], [68, 0], [100, 0])]);
A("tb", rot(TH[2]), [...cyc((k) => rot(TH[pb(k)])), ...after([60.5, 44], [KICK, -25], [63.5, -70], [65.5, -35], [68, -5], [100, -5])]);
A("kb", rot(KN[2]), [...cyc((k) => rot(KN[pb(k)])), ...after([60.5, 90], [KICK, 30], [63.5, 6], [65.5, 18], [68, 0], [100, 0])]);
// brazos: tras el fallo, en jarras
A("sl", rot(SH[0]), [...cyc((k) => rot(SH[pa(k)])), ...after([60.5, -50], [63.5, 40], [68, 10], [72, 10], [76, 42], [100, 42])]);
A("el", rot(EL[0]), [...cyc((k) => rot(EL[pa(k)])), ...after([60.5, -30], [63.5, -30], [68, -6], [72, -6], [76, -95], [100, -95])]);
A("sr", rot(SH[2]), [...cyc((k) => rot(SH[pb(k)])), ...after([60.5, 50], [63.5, -60], [68, -10], [72, -10], [76, -42], [100, -42])]);
A("er", rot(EL[2]), [...cyc((k) => rot(EL[pb(k)])), ...after([60.5, -40], [63.5, -40], [68, 6], [72, 6], [76, 95], [100, 95])]);
// cabeza: sigue el balón, la agacha y niega
A("hd", tf(), [[0, tf()], [KICK, tf()], [66, tf(0, -0.8)], [72, tf(0, -0.8)], [76, tf(0, 1.6)], [80, tf(-0.9, 1.6)], [84, tf(0.9, 1.6)], [88, tf(-0.9, 1.6)], [92, tf(0, 1.6)], [100, tf(0, 1.6)]], "ease-in-out");

// Balón: conducido (lo toca la pierna de golpeo cada zancada) y luego a las nubes.
const OFF = [22, 23, 21, 19];
const ballX = (k: number) => X0 + V * 2 * k + OFF[k % 4];
const XB = XK + OFF[1];
A("bx", tx(STILL_X + 21), [...cyc((k) => tx(ballX(k))), [KICK, tx(XB)], [70, tx(XB + 80)], [72, tx(XB + 100)], [100, tx(XB + 100)]]);
A("roll", rot(0), [...cyc((k) => rot(Math.round(ballX(k) * 16))), ...after([KICK, XB * 16], [72, XB * 16 + 1400], [100, XB * 16 + 1400])]);
A("by", `opacity:1;${tf()}`, [[0, `opacity:1;${tf()}`], [KICK, `opacity:1;${tf()}`], [66, `opacity:1;${tf(0, -105, 0, 0.82)}`], [70, `opacity:1;${tf(0, -190, 0, 0.65)}`], [70.5, `opacity:0;${tf(0, -195, 0, 0.65)}`], [100, `opacity:0;${tf(0, -195, 0, 0.65)}`]]);
A("bs", "opacity:1", [[0, "opacity:1"], [KICK, "opacity:1"], [64, "opacity:0"], [100, "opacity:0"]]);

// Compañeros: [hombro, codo] del brazo izquierdo; el derecho es su espejo.
const IDLE = [7, -8];
const HEAD = [142, 115]; // manos a la cabeza
const POSE = [[16, 108], [2, 0], [40, -92]]; // se encoge de hombros · cabizbajo · en jarras sacando la lengua
const REACT = [
  [tf(0, -0.6, 9), tf(0, -0.6, 9)],
  [tf(0, 2.3, 0, 1, 0.93), tf(0, 2.3, 0, 1, 0.93)],
  [tf(0, 0, -9), tf(0, 0, 9), tf(0, 0, -9), tf(0, 0, 9), tf(0, 0, -9)],
];
HIT.forEach((h, i) => {
  const e = Math.min(h + 13, 61);
  ([0, 1] as const).forEach((j) =>
    A(`${j ? "e" : "a"}${i}`, rot((i ? IDLE : POSE[0])[j]), [[0, rot(IDLE[j])], [h, rot(IDLE[j])], [h + 2, rot(POSE[i][j])], [e, rot(POSE[i][j])], [e + 2.5, rot(IDLE[j])], [MISS, rot(IDLE[j])], [MISS + 3, rot(HEAD[j])], [92, rot(HEAD[j])], [97, rot(IDLE[j])], [100, rot(IDLE[j])]], "ease-in-out"),
  );
  const re = REACT[i];
  A(`h${i}`, i ? tf() : re[0], [[0, tf()], [h, tf()], ...re.map((c, n): Stop => [h + 2 + ((e - h - 2) * n) / (re.length - 1), c]), [e + 2.5, tf()], [MISS, tf()], [MISS + 3, tf(0, -0.7)], [92, tf(0, -0.7)], [97, tf()], [100, tf()]], "ease-in-out");
  A(`on${i}`, `opacity:${i ? 0 : 1}`, vis(h + 1, e + 1));
  A(`b${i}`, `opacity:${i ? 0 : 1}`, pop(h, h + 12), "ease-out");
});
A("miss", "opacity:0", vis(MISS + 2, 94));
A("b3", "opacity:0", pop(76, 91), "ease-out");
A("uy", "opacity:0", pop(MISS + 1.5, 84), "ease-out");
A("kk", "opacity:0", pop(KICK, KICK + 3), "ease-out");

const css = `
.ls{display:block;width:100%;height:auto}
.ls text{font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;font-weight:700}
${base.join("")}
@media (prefers-reduced-motion:no-preference){
${keys.join("\n")}
@keyframes ls-bob{to{transform:translateY(.7px)}}
.ls-bob{animation:ls-bob 1.7s ease-in-out infinite alternate}
}`;

// ── Campo en semiperspectiva: c = desplazamiento desde el centro medido en la banda cercana ──
const FAR = 50;
const NEAR = 186;
const px = (c: number, y: number) => r2(195 + c * (0.72 + (0.28 * (y - FAR)) / (NEAR - FAR)));
const pt = (c: number, y: number) => `${px(c, y)},${y}`;
const GOAL = -186; // línea de fondo izquierda

/** Media cancha izquierda; la derecha es su espejo. */
function HalfPitch() {
  const fx = px(GOAL, 102), nx = px(GOAL, 136); // palo lejano y cercano
  return (
    <g fill="none" stroke="#fff" strokeOpacity={0.85} strokeWidth={1.5} strokeLinejoin="round" strokeLinecap="round">
      <polyline points={`195,${FAR} ${pt(GOAL, FAR)} ${pt(GOAL, NEAR)} 195,${NEAR}`} />
      <polyline points={`${pt(GOAL, 72)} ${pt(-138, 72)} ${pt(-138, 166)} ${pt(GOAL, 166)}`} />
      <polyline points={`${pt(GOAL, 98)} ${pt(-168, 98)} ${pt(-168, 140)} ${pt(GOAL, 140)}`} />
      {/* portería: red translúcida (fondo, techo y lateral cercano) y marco */}
      {[`${fx - 14},102 ${fx - 9},61 ${nx - 10},88 ${nx - 16},136`, `${fx},57 ${nx},84 ${nx - 10},88 ${fx - 9},61`, `${nx},136 ${nx},84 ${nx - 10},88 ${nx - 16},136`].map((p) => (
        <g key={p} strokeWidth={0.7}>
          <polygon points={p} fill="#fff" fillOpacity={0.12} />
          <polygon points={p} fill="url(#ls-net)" stroke="none" />
        </g>
      ))}
      <polyline points={`${fx},102 ${fx},57 ${nx},84 ${nx},136`} strokeOpacity={1} strokeWidth={2.4} />
      {/* banderín de córner */}
      <path d={`M${pt(GOAL, NEAR)}v-13`} strokeOpacity={1} strokeWidth={1.2} />
      <path d={`M${px(GOAL, NEAR)},${NEAR - 13}l7,2.5l-7,2.5z`} fill={YELLOW} stroke="none" />
    </g>
  );
}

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
const SPARK = "M0,-5Q1,-1 5,0Q1,1 0,5Q-1,1 -5,0Q-1,-1 0,-5Z";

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
function Mate({ x, y, s = 0.92, i, num, skin, hair, hs, gk }: MateProps) {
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
function Hero() {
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

export function LoginScene() {
  return (
    <svg className="ls" viewBox="0 0 390 190" aria-hidden="true" focusable="false">
      <style>{css}</style>
      <defs>
        <pattern id="ls-crowd" width={12} height={10} patternUnits="userSpaceOnUse">
          <circle cx={3} cy={3} r={2.3} fill="var(--me-text-muted)" opacity={0.55} />
          <circle cx={9} cy={8} r={2.3} fill="var(--me-text-secondary)" opacity={0.35} />
        </pattern>
        <pattern id="ls-net" width={3} height={3} patternUnits="userSpaceOnUse">
          <path d="M0,0H3M0,0V3" stroke="#fff" strokeOpacity={0.55} strokeWidth={0.5} />
        </pattern>
        <linearGradient id="ls-depth" x1={0} y1={0} x2={0} y2={1}>
          <stop offset={0} stopColor="#06210F" stopOpacity={0.34} />
          <stop offset={1} stopColor="#06210F" stopOpacity={0} />
        </linearGradient>
        <g id="ls-half">
          <HalfPitch />
        </g>
      </defs>
      {/* grada y vallas publicitarias */}
      <rect width={390} height={32} fill="var(--me-surface-elevated)" />
      <rect width={390} height={32} fill="url(#ls-crowd)" />
      <rect y={30} width={390} height={14} fill={K} />
      <path d="M0,30.5H390M130,30V44M260,30V44" stroke="#fff" strokeOpacity={0.18} />
      {[65, 195, 325].map((x) => (
        <text key={x} x={x} y={40.4} textAnchor="middle" fontSize={8.5} letterSpacing={1.2} fill={YELLOW}>
          RAJITAPP
        </text>
      ))}
      {/* césped segado a franjas, más oscuro al fondo */}
      <rect y={44} width={390} height={146} fill={G1} />
      {[-7, -5, -3, -1, 1, 3, 5].map((i) => (
        <polygon key={i} points={`${pt(i * 48, 44)} ${pt((i + 1) * 48, 44)} ${pt((i + 1) * 48, 190)} ${pt(i * 48, 190)}`} fill={G2} />
      ))}
      <rect y={44} width={390} height={146} fill="url(#ls-depth)" />
      <use href="#ls-half" />
      <use href="#ls-half" transform="translate(390 0) scale(-1 1)" />
      <ellipse cx={195} cy={118} rx={36} ry={17} fill="none" stroke="#fff" strokeOpacity={0.85} strokeWidth={1.5} />
      <circle cx={195} cy={118} r={1.8} fill="#fff" fillOpacity={0.85} />

      <Mate x={347} y={126} s={0.84} num={1} skin="#E3B088" hair="#6B4A2A" hs={0} gk />
      {MATES.map((m, i) => (
        <Mate key={m.num} i={i} {...m} />
      ))}
      <g transform={`translate(${XB - 3} ${HG - 5})`}>
        <path className="ls-kk" d={SPARK} fill={YELLOW} stroke={K} strokeWidth={0.8} />
      </g>
      <Hero />
      {/* balón: el del logo, en pequeño */}
      <g className="ls-bx">
        <g transform={`translate(0 ${HG - 3.6})`}>
          <ellipse className="ls-bs" cx={2} cy={3.8} rx={4.6} ry={1.4} fill="#04140A" fillOpacity={0.3} />
          <g className="ls-by">
            <g className="ls-roll">
              <circle r={3.6} fill={YELLOW} stroke={K} strokeWidth={0.8} />
              <path d="M0,-1.4L1.4,-0.4L0.9,1.2H-0.9L-1.4,-0.4ZM0,-1.4V-3.6M1.4,-0.4L3.4,-1.1M0.9,1.2L2.1,2.9M-0.9,1.2L-2.1,2.9M-1.4,-0.4L-3.4,-1.1" fill={K} stroke={K} strokeWidth={0.6} strokeLinejoin="round" />
            </g>
          </g>
        </g>
      </g>
      <g transform="translate(318 24)">
        <text className="ls-uy" textAnchor="middle" fontSize={13} fill={YELLOW} stroke={K} strokeWidth={3} strokeLinejoin="round" paintOrder="stroke">
          ¡UYYY!
        </text>
      </g>
    </svg>
  );
}
