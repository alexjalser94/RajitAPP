/**
 * Escena decorativa del login (Server Component, SVG + CSS, sin JS en cliente).
 * El 6 verdiblanco cruza el campo "pinchando" rivales con un puñal de cómic: se desinflan
 * como globos, él silba con cara de inocente y vuelta a empezar (bucle de 6 s).
 * Sin animación (prefers-reduced-motion) queda el fotograma base: el 6 con el balón.
 */

const LOOP = 6; // s
const HIT = [18, 30, 42, 54]; // % del bucle en que pincha a cada rival
const RX = [108, 172, 236, 300]; // x de cada rival
const GY = 150; // suelo de los jugadores
const REACH = 46; // distancia protagonista → rival al pinchar
const STOP = 70; // % en que frena y se gira
const LEAVE = 86; // % en que se escabulle
const RESET = 94; // % en que los rivales se recomponen

const K = "#0B0B0B";
const YELLOW = "#FFD700";
const GREEN = "#12A35A";
const RED = "#C24A43";
const NAVY = "#26365A";
const INK = { stroke: K, strokeWidth: 1.2 } as const;

// ── CSS generado: todo cuelga del mismo reloj de 6 s, así los golpes coinciden con la carrera ──
type Stop = [number, string];
const r2 = (n: number) => Math.round(n * 100) / 100;
/** Siempre la misma lista de funciones para que el navegador interpole giros de varias vueltas. */
const tf = (x = 0, y = 0, rot = 0, sx = 1, sy = sx) => `transform:translate(${x}px,${y}px) rotate(${rot}deg) scale(${sx},${sy})`;
const anim = (name: string, stops: Stop[], timing = "ease-in-out") =>
  `@keyframes ls-${name}{${stops.map(([p, c]) => `${r2(p)}%{${c}}`).join("")}}.ls-${name}{animation:ls-${name} ${LOOP}s ${timing} infinite}`;
/** Opacidad `inside` entre a y b (cambio seco), la contraria fuera. */
const vis = (name: string, a: number, b: number, inside: 0 | 1) => {
  const i = `opacity:${inside}`, o = `opacity:${1 - inside}`;
  return anim(name, [[0, o], [a - 0.01, o], [a, i], [b - 0.01, i], [b, o], [100, o]]);
};
const rot = (d: number): string => `transform:rotate(${d}deg)`;
/** x del protagonista: velocidad constante que clava cada golpe en su HIT. */
const heroX = (p: number) => r2(RX[0] - REACH + ((p - HIT[0]) * (RX[1] - RX[0])) / (HIT[1] - HIT[0]));

const swing = (name: string, s: 1 | -1) => {
  const st: Stop[] = [];
  for (let p = 0, k = 0; p < STOP; p += 3, k++) st.push([p, rot((k % 2 ? -34 : 34) * s)]);
  st.push([STOP, rot(0)], [LEAVE, rot(0)]);
  for (let p = LEAVE + 2, k = 0; p <= 100; p += 2, k++) st.push([p, rot((k % 2 ? -16 : 16) * s)]);
  return anim(name, st);
};

const REACTION: ((h: number) => Stop[])[] = [
  // 0 · cae redondo
  (h) => [[0, tf()], [h, tf()], [h + 3.5, tf(0, 0, 100)], [h + 5, tf(0, 0, 82)], [h + 6.5, tf(0, 0, 90)], [RESET, tf(0, 0, 90)], [98, tf(0, 0, -8)], [100, tf()]],
  // 1 · sale volando dando vueltas y vuelve a caer en su sitio
  (h) => [[0, tf()], [h, tf()], [h + 1.5, tf(4, -6, -20, 1.15, 0.9)], [h + 13, tf(110, -200, 900, 0.5)], [RESET - 0.1, tf(110, -200, 900, 0.5)], [RESET, tf(0, -200)], [98, tf(0, 0, 0, 1.12, 0.86)], [100, tf()]],
  // 2 · globo pinchado: se hincha y se escapa en zigzag encogiendo
  (h) => [[0, tf()], [h, tf()], [h + 1.5, tf(0, 0, 0, 1.22)], [h + 4, tf(-14, -30, -50, 0.8)], [h + 6.5, tf(18, -54, 40, 0.6)], [h + 9, tf(-12, -82, -60, 0.42)], [h + 11.5, tf(20, -104, 70, 0.25)], [h + 14, tf(-4, -130, -30, 0)], [RESET - 0.1, tf(-4, -130, -30, 0)], [RESET, tf(0, 0, 0, 0)], [98, tf(0, 0, 0, 1.15)], [100, tf()]],
  // 3 · pffft: se desinfla hasta quedar plano
  (h) => [[0, tf()], [h, tf()], [h + 1.5, tf(0, 0, 0, 1.2, 0.85)], [h + 3, tf(0, 0, 0, 0.9, 1.08)], [h + 5, tf(0, 0, 0, 1.15, 0.6)], [h + 7, tf(0, 0, 0, 1, 0.45)], [h + 10, tf(0, 0, 0, 1.35, 0.1)], [RESET, tf(0, 0, 0, 1.35, 0.1)], [97.5, tf(0, 0, 0, 0.9, 1.15)], [100, tf()]],
];

const css = `
.ls{display:block;width:100%;height:auto}
.ls text{font-family:var(--me-font-ui);font-weight:700}
.ls-fx,.ls-fr,.ls-ko,.ls-halo,.ls-note,.ls-dag{opacity:0}
.ls-mv{transform:translateX(52px)}
.ls-jab{transform:rotate(-18deg)}
.ls-r1,.ls-r2{transform-origin:0 -30px}
@media (prefers-reduced-motion:no-preference){
${anim("mv", [[0, `transform:translateX(${heroX(0)}px)`], [STOP, `transform:translateX(${heroX(STOP)}px)`], [LEAVE, `transform:translateX(${heroX(STOP)}px)`], [100, "transform:translateX(432px)"]], "linear")}
${swing("sa", 1)}
${swing("sb", -1)}
${anim("jab", [[0, rot(-140)], ...HIT.flatMap((h): Stop[] => [[h - 5, rot(-140)], [h - 2.5, rot(-165)], [h, rot(-84)], [h + 2, rot(-84)], [h + 5, rot(-140)]]), [STOP, rot(-140)], [STOP + 2, rot(20)], [100, rot(20)]])}
${anim("turn", [[0, "transform:scaleX(1)"], [STOP, "transform:scaleX(1)"], [STOP + 1, "transform:scaleX(.04)"], [STOP + 2, "transform:scaleX(1)"], [100, "transform:scaleX(1)"]])}
${vis("bk", 0, STOP + 1, 1)}
${vis("fr", STOP + 1, 100, 1)}
${anim("rock", [[0, rot(0)], [STOP + 2, rot(0)], [75, rot(-8)], [79, rot(8)], [83, rot(-8)], [LEAVE, rot(0)], [100, rot(0)]])}
${anim("halo", [[0, "opacity:0;transform:translateY(5px)"], [STOP + 2, "opacity:0;transform:translateY(5px)"], [STOP + 5, "opacity:1;transform:translateY(0)"], [100, "opacity:1;transform:translateY(0)"]])}
${[73, 80, 87].map((a, i) => anim(`n${i}`, [[0, `opacity:0;${tf(0, 0, 0, 0.5)}`], [a - 0.01, `opacity:0;${tf(0, 0, 0, 0.5)}`], [a, `opacity:1;${tf(0, 0, 0, 0.5)}`], [a + 6, `opacity:1;${tf(8, -13, 12, 1)}`], [a + 9, `opacity:0;${tf(11, -19, 18, 1)}`], [100, `opacity:0;${tf(11, -19, 18, 1)}`]], "ease-out")).join("")}
${anim("roll", [[0, rot(0)], [STOP, rot(2520)], [LEAVE, rot(2520)], [100, rot(3060)]], "linear")}
${HIT.map((h, i) =>
  [
    anim(`r${i}`, REACTION[i](h)),
    vis(`off${i}`, h, RESET, 0),
    vis(`on${i}`, h, RESET, 1),
    anim(`pop${i}`, [[0, `opacity:0;${tf(0, 0, 0, 0.2)}`], [h - 0.01, `opacity:0;${tf(0, 0, 0, 0.2)}`], [h, `opacity:1;${tf(0, 0, 0, 0.3)}`], [h + 5, `opacity:1;${tf(0, 0, 40, 1.3)}`], [h + 8, `opacity:0;${tf(0, 0, 60, 1.6)}`], [100, `opacity:0;${tf(0, 0, 60, 1.6)}`]], "ease-out"),
    anim(`lb${i}`, [[0, `opacity:0;${tf(0, 6, 0, 0.4)}`], [h - 0.01, `opacity:0;${tf(0, 6, 0, 0.4)}`], [h, `opacity:1;${tf(0, 6, 0, 0.4)}`], [h + 2, `opacity:1;${tf(0, 0, 0, 1.15)}`], [h + 9, `opacity:1;${tf(0, -6)}`], [h + 13, `opacity:0;${tf(0, -12)}`], [100, `opacity:0;${tf(0, -12)}`]], "ease-out"),
  ].join(""),
).join("\n")}
@keyframes ls-hop{to{transform:translateY(-2px)}}
.ls-hop{animation:ls-hop .18s ease-in-out infinite alternate}
.ls-bob{animation:ls-hop .5s ease-in-out infinite alternate}
.ls-dag{opacity:1}
}`;

// ── Campo en semiperspectiva: c = desplazamiento desde el centro medido en la banda cercana ──
const px = (c: number, y: number) => r2(195 + c * (0.74 + (0.26 * (y - 60)) / 116));
const pt = (c: number, y: number) => `${px(c, y)},${y}`;
const GOAL = -186; // línea de fondo izquierda

/** Media cancha izquierda; la derecha es su espejo. */
function HalfPitch() {
  const fx = px(GOAL, 102), nx = px(GOAL, 132); // palo lejano y cercano
  return (
    <g fill="none" stroke="#fff" strokeOpacity={0.85} strokeWidth={1.5} strokeLinejoin="round" strokeLinecap="round">
      <polyline points={`195,66 ${pt(GOAL, 66)} ${pt(GOAL, 170)} 195,170`} />
      <polyline points={`${pt(GOAL, 86)} ${pt(-138, 86)} ${pt(-138, 150)} ${pt(GOAL, 150)}`} />
      <polyline points={`${pt(GOAL, 104)} ${pt(-168, 104)} ${pt(-168, 132)} ${pt(GOAL, 132)}`} />
      {/* portería: red (fondo, techo y lateral cercano) y marco */}
      <g fill="#fff" fillOpacity={0.16} strokeWidth={0.7}>
        <polygon points={`${fx - 14},102 ${fx - 9},70 ${nx - 10},90 ${nx - 16},132`} />
        <polygon points={`${fx},68 ${nx},88 ${nx - 10},90 ${fx - 9},70`} />
        <polygon points={`${nx},132 ${nx},88 ${nx - 10},90 ${nx - 16},132`} />
      </g>
      <polyline points={`${fx},102 ${fx},68 ${nx},88 ${nx},132`} strokeOpacity={1} strokeWidth={2.4} />
      {/* banderín de córner */}
      <path d={`M${pt(GOAL, 170)}v-13`} strokeOpacity={1} strokeWidth={1.2} />
      <path d={`M${px(GOAL, 170)},157l7,2.5l-7,2.5z`} fill={YELLOW} stroke="none" />
    </g>
  );
}

function Limb({ x, y, len, deg = 0, cls, top, low, boot, children }: { x: number; y: number; len: number; deg?: number; cls?: string; top: string; low: string; boot?: boolean; children?: React.ReactNode }) {
  return (
    <g transform={`translate(${x} ${y}) rotate(${deg})`}>
      <g className={cls}>
        <rect x={-2.6} y={-2} width={5.2} height={len + 2} rx={2.6} fill={low} {...INK} />
        <rect x={-2.6} y={-2} width={5.2} height={len * 0.45 + 2} rx={2.6} fill={top} {...INK} />
        {boot && <ellipse cx={1.6} cy={len} rx={4.4} ry={2.7} fill={K} />}
        {children}
      </g>
    </g>
  );
}

const Shadow = ({ cls }: { cls?: string }) => <ellipse className={cls} cy={1} rx={13} ry={3.2} fill="#000" fillOpacity={0.22} />;
const HAIR_FRONT = "M-9.5,-1.5A9.5,9.5 0 0 1 9.5,-1.5Q5,-6.5 0,-4.8Q-5,-6.5 -9.5,-1.5Z";
const SPARK = "M0,-5Q1,-1 5,0Q1,1 0,5Q-1,1 -5,0Q-1,-1 0,-5Z";

const RIVALS = [
  { skin: "#E8B48C", hair: "#1B1B1B" },
  { skin: "#8D5A3B", hair: "#1B1B1B" },
  { skin: "#F3CBA5", hair: "#B98A1E" },
  { skin: "#C68E62", hair: "#5A3319" },
];
const LABELS = [
  { t: "¡ay!", x: 34, y: -30 },
  { t: "¡ouch!", x: -2, y: -70 },
  { t: "pfiuuu", x: 2, y: -70 },
  { t: "pffft", x: 4, y: -50 },
];

function Rival({ i }: { i: number }) {
  const { skin, hair } = RIVALS[i];
  const leaves = i === 1 || i === 2; // los que salen volando no dejan sombra
  return (
    <g transform={`translate(${RX[i]} ${GY})`}>
      <Shadow cls={leaves ? `ls-off${i}` : undefined} />
      <g className={`ls-r${i}`}>
        <Limb x={-4} y={-15} len={13} top={skin} low={RED} boot />
        <Limb x={4} y={-15} len={13} top={skin} low={RED} boot />
        <rect x={-9} y={-22} width={18} height={9} rx={3} fill={NAVY} {...INK} />
        <g className="ls-bob" style={{ animationDelay: `${-0.17 * i}s` }}>
          <Limb x={-10} y={-38} len={14} deg={16} top={RED} low={skin} />
          <Limb x={10} y={-38} len={14} deg={-16} top={RED} low={skin} />
          <rect x={-10} y={-42} width={20} height={22} rx={6} fill={RED} {...INK} />
          <g transform="translate(0 -52)">
            <circle r={9.5} fill={skin} {...INK} />
            <path d={HAIR_FRONT} fill={hair} {...INK} />
            <g className={`ls-off${i}`} fill={K}>
              <circle cx={-4.4} cy={0.6} r={1.4} />
              <circle cx={2.6} cy={0.6} r={1.4} />
              <path d="M-3.4,5.4Q-0.6,3.8 2,5.4" fill="none" stroke={K} strokeWidth={1.2} strokeLinecap="round" />
            </g>
            <g className={`ls-ko ls-on${i}`} fill={K} stroke={K} strokeWidth={1.3} strokeLinecap="round">
              <path d="M-5.4,-1l3,3m0,-3l-3,3M2.4,-1l3,3m0,-3l-3,3" fill="none" />
              <ellipse cy={5.4} rx={2} ry={2.5} stroke="none" />
            </g>
          </g>
        </g>
      </g>
    </g>
  );
}

function Hero() {
  const skin = "#F0C39A", hair = "#2B1A10";
  return (
    <g transform={`translate(0 ${GY + 3})`}>
      <g className="ls-mv">
        <Shadow />
        <g className="ls-hop">
          <g className="ls-turn">
            <Limb x={-10} y={-38} len={14} cls="ls-sb" top={GREEN} low={skin} />
            <Limb x={-4} y={-15} len={13} cls="ls-sa" top={skin} low={GREEN} boot />
            <Limb x={4} y={-15} len={13} cls="ls-sb" top={skin} low={GREEN} boot />
            <rect x={-9} y={-22} width={18} height={9} rx={3} fill="#fff" {...INK} />
            {/* camiseta verdiblanca a rayas */}
            <rect x={-10} y={-42} width={20} height={22} rx={6} fill="#fff" />
            <path d="M-6,-42h4v22h-4zM2,-42h4v22h-4z" fill={GREEN} />
            <rect x={-10} y={-42} width={20} height={22} rx={6} fill="none" {...INK} />
            <text className="ls-bk" y={-24.5} textAnchor="middle" fontSize={16} fill={K} stroke="#fff" strokeWidth={2.6} strokeLinejoin="round" paintOrder="stroke">
              6
            </text>
            <circle className="ls-fr" cx={-4} cy={-36} r={2.2} fill={YELLOW} {...INK} strokeWidth={0.8} />
            <g transform="translate(0 -43)">
              <g className="ls-rock">
                <g transform="translate(0 -9)">
                  <circle cx={-9.4} cy={1} r={2.2} fill={skin} {...INK} />
                  <circle cx={9.4} cy={1} r={2.2} fill={skin} {...INK} />
                  <circle r={9.5} fill={skin} {...INK} />
                  {/* de espaldas: nuca */}
                  <path className="ls-bk" d="M-9.5,0A9.5,9.5 0 0 1 9.5,0Q9.5,5 6,6.5H-6Q-9.5,5 -9.5,0Z" fill={hair} {...INK} />
                  {/* de frente: cara de no haber roto un plato, silbando */}
                  <g className="ls-fr">
                    <path d={HAIR_FRONT} fill={hair} {...INK} />
                    <circle cx={-3.6} cy={0.4} r={2.5} fill="#fff" {...INK} strokeWidth={0.8} />
                    <circle cx={3.6} cy={0.4} r={2.5} fill="#fff" {...INK} strokeWidth={0.8} />
                    <circle cx={-2.7} cy={-0.5} r={1.1} fill={K} />
                    <circle cx={4.5} cy={-0.5} r={1.1} fill={K} />
                    <circle cx={2.2} cy={5.6} r={1.5} fill={K} />
                  </g>
                </g>
              </g>
            </g>
            <Limb x={10} y={-38} len={14} cls="ls-jab" top={GREEN} low={skin}>
              {/* puñal de juguete, prolonga el brazo */}
              <g className="ls-bk ls-dag">
                <rect x={-1.7} y={11} width={3.4} height={6} rx={1.2} fill="#7A4A21" {...INK} strokeWidth={0.8} />
                <path d="M-3.2,18.5H3.2V27L0,32.5L-3.2,27Z" fill="#E9EEF2" {...INK} strokeWidth={0.9} strokeLinejoin="round" />
                <rect x={-4.8} y={16.2} width={9.6} height={2.6} rx={1.3} fill={YELLOW} {...INK} strokeWidth={0.8} />
              </g>
              <circle cy={14} r={2.9} fill={skin} {...INK} />
            </Limb>
          </g>
          <ellipse className="ls-halo" cy={-66} rx={8} ry={2.6} fill="none" stroke={YELLOW} strokeWidth={2} />
          {[0, 1, 2].map((n) => (
            <g key={n} transform="translate(8 -48)">
              <g className={`ls-note ls-n${n}`}>
                <ellipse cx={-1.6} rx={2.4} ry={1.8} fill="#fff" />
                <path d="M0.6,0V-8.5l4,1.6" fill="none" stroke="#fff" strokeWidth={1.3} strokeLinecap="round" strokeLinejoin="round" />
              </g>
            </g>
          ))}
        </g>
        {/* balón: el del logo, en pequeño */}
        <g transform="translate(16 -5.5)">
          <g className="ls-roll">
            <circle r={5.5} fill={YELLOW} {...INK} />
            <path d="M0,-2.2L2.1,-0.7L1.3,1.8H-1.3L-2.1,-0.7ZM0,-2.2V-5.5M2.1,-0.7L5.2,-1.7M1.3,1.8L3.2,4.4M-1.3,1.8L-3.2,4.4M-2.1,-0.7L-5.2,-1.7" fill={K} stroke={K} strokeWidth={0.9} strokeLinejoin="round" />
          </g>
        </g>
      </g>
    </g>
  );
}

export function LoginScene() {
  return (
    <svg className="ls" viewBox="0 0 390 176" aria-hidden="true" focusable="false">
      <style>{css}</style>
      <defs>
        <pattern id="ls-crowd" width={12} height={10} patternUnits="userSpaceOnUse">
          <circle cx={3} cy={3} r={2.3} fill="var(--me-text-muted)" opacity={0.55} />
          <circle cx={9} cy={8} r={2.3} fill="var(--me-text-secondary)" opacity={0.35} />
        </pattern>
        <g id="ls-half">
          <HalfPitch />
        </g>
      </defs>
      {/* grada y valla */}
      <rect width={390} height={50} fill="var(--me-surface-elevated)" />
      <rect width={390} height={50} fill="url(#ls-crowd)" />
      <rect y={48} width={390} height={13} fill={K} />
      {[65, 195, 325].map((x) => (
        <text key={x} x={x} y={57.6} textAnchor="middle" fontSize={8} letterSpacing={1.2} fill={YELLOW}>
          RAJITAPP
        </text>
      ))}
      {/* césped a franjas */}
      <rect y={60} width={390} height={116} fill="#2F6F45" />
      {[-5, -3, -1, 1, 3].map((i) => (
        <polygon key={i} points={`${pt(i * 48, 60)} ${pt((i + 1) * 48, 60)} ${pt((i + 1) * 48, 176)} ${pt(i * 48, 176)}`} fill="#387F50" />
      ))}
      <use href="#ls-half" />
      <use href="#ls-half" transform="translate(390 0) scale(-1 1)" />
      <ellipse cx={195} cy={118} rx={34} ry={15} fill="none" stroke="#fff" strokeOpacity={0.85} strokeWidth={1.5} />
      <circle cx={195} cy={118} r={1.8} fill="#fff" fillOpacity={0.85} />

      {RX.map((_, i) => (
        <Rival key={i} i={i} />
      ))}
      {/* estrellitas del pinchazo (por detrás del protagonista) */}
      {RX.map((x, i) => (
        <g key={i} transform={`translate(${x - 9} ${GY - 32})`}>
          <g className={`ls-fx ls-pop${i}`}>
            <circle r={7} fill="none" stroke="#fff" strokeWidth={1.4} />
            <path d={SPARK} transform="translate(-9 -9)" fill={YELLOW} {...INK} strokeWidth={0.8} />
            <path d={SPARK} transform="translate(10 -5) scale(.8)" fill="#fff" {...INK} strokeWidth={0.8} />
            <path d={SPARK} transform="translate(-2 11) scale(.7)" fill={YELLOW} {...INK} strokeWidth={0.8} />
          </g>
        </g>
      ))}
      <Hero />

      {/* onomatopeyas */}
      {RX.map((x, i) => (
        <g key={i} transform={`translate(${x} ${GY})`}>
          <g transform={`translate(${LABELS[i].x} ${LABELS[i].y}) rotate(-8)`}>
            <text className={`ls-fx ls-lb${i}`} textAnchor="middle" fontSize={13} fill={YELLOW} stroke={K} strokeWidth={3} strokeLinejoin="round" paintOrder="stroke">
              {LABELS[i].t}
            </text>
          </g>
        </g>
      ))}
    </svg>
  );
}
