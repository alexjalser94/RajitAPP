/**
 * Escena decorativa del login (Server Component, SVG + CSS, sin JS en cliente). Bucle de 10 s con cortes de cámara:
 * el 6 («LUIS») de FF Videosistemas conduce de espaldas → primera persona: suelta una pulla y un corte de luz manda
 * a volar al compañero → plano lateral: onda de choque → primera persona: destello → carga su técnica especial,
 * tira… y a la escuadra por fuera → plano general: de rodillas mientras el equipo se ríe.
 * Las «rajadas» son ataques de luz de anime deportivo: nadie sale herido, solo despedido o viendo estrellas.
 * Sin animación (prefers-reduced-motion) queda el fotograma base: el 6 de espaldas con un aura leve.
 */
import { G1, G2, K, MATES, YELLOW, css, r2 } from "./anim";
import { Bands, Board, GoalFront, HalfPitch, Stand, pt } from "./pitch";
import { Aura, Ball, HeroBack, HeroSide, Mate, PovFoot } from "./players";

const SPARK = "M0,-5Q1,-1 5,0Q1,1 0,5Q-1,1 -5,0Q-1,-1 0,-5Z";
const GRASS = { y: 44, width: 390, height: 146 } as const;
const SHADOW = { fill: "#04140A", fillOpacity: 0.3 } as const;
const OUTLINE = { stroke: K, strokeLinejoin: "round", paintOrder: "stroke" } as const;
const HANDS_UP: [number, number] = [100, 60]; // «¡pásamela!»

/** Destello de impacto (estrella de cuatro puntas doble). */
function Burst({ s = 4 }: { s?: number }) {
  return (
    <g transform={`scale(${s})`}>
      <path d={SPARK} fill={YELLOW} stroke={K} strokeWidth={0.25} />
      <path d={SPARK} transform="rotate(45) scale(.6)" fill="#fff" />
    </g>
  );
}

/** Corte de luz: hoja blanca con halo, de 0 a `w` sobre el eje x. */
function Blade({ w, glow = "#8CF4FF" }: { w: number; glow?: string }) {
  return (
    <>
      <path d={`M-10,5Q${w / 2},-22 ${w},-6Q${w / 2},7 -10,5Z`} fill={glow} fillOpacity={0.55} />
      <path d={`M-10,2Q${w / 2},-11 ${w},-6Q${w / 2},-1 -10,2Z`} fill="#fff" />
    </>
  );
}

/** Rótulo de técnica: línea pequeña opcional y línea grande sobre una placa oscura inclinada, centrado en (x, y). */
function Label({ cls, x, y, small, big, w, size = 27 }: { cls: string; x: number; y: number; small?: string; big: string; w: number; size?: number }) {
  return (
    <g transform={`translate(${x} ${y})`}>
      <g className={cls}>
        <g transform="skewX(-10)">
          <rect x={-w / 2 - 8} y={-2} width={w + 16} height={30} fill={K} fillOpacity={0.85} />
          <rect x={-w / 2 - 8} y={28} width={w + 16} height={2.5} fill={YELLOW} />
          {small && (
            <text className="ls-big" x={-w / 2 - 4} y={-7} fontSize={15} fill="#fff" strokeWidth={3.5} {...OUTLINE}>
              {small}
            </text>
          )}
          <text className="ls-big" y={22} textAnchor="middle" fontSize={size} textLength={w} lengthAdjust="spacingAndGlyphs" fill={YELLOW} strokeWidth={1.2} {...OUTLINE}>
            {big}
          </text>
        </g>
      </g>
    </g>
  );
}

/** Etiqueta de esquina: qué cámara está pinchada. */
function Tag({ cls, text }: { cls: string; text: string }) {
  return (
    <g className={cls}>
      <rect x={6} y={5} width={40} height={14} rx={3} fill={K} fillOpacity={0.72} />
      <circle cx={13.5} cy={12} r={2.4} fill="#E5484D" />
      <text x={19} y={15.2} fontSize={8.5} letterSpacing={0.5} fill="#fff">
        {text}
      </text>
    </g>
  );
}

/** Compañero que gira sobre la cadera al salir despedido (clases `p`: trayectoria, `q`: giro). */
function Flying({ i, children }: { i: number; children?: React.ReactNode }) {
  return (
    <g className={`ls-p${i}`}>
      <g transform="translate(0 -30)">
        <g className={`ls-q${i}`}>
          <g transform="translate(0 30)">
            <Mate {...MATES[i]} arms={HANDS_UP} faces={[["neutral", `ls-n${i}`], ["dizzy", `ls-z${i}`]]} shadow={false} />
            {children}
          </g>
        </g>
      </g>
    </g>
  );
}

const WIDE = [[60, 156], [128, 160], [194, 154]]; // compañeros en el plano general
const JA = [[80, 92, "JA JA"], [148, 97, "JA"], [184, 84, "JA JA"]] as const;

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

      {/* ── Fondo común de los planos que miran a portería: grada, césped que avanza, portería a lo lejos ── */}
      <Stand>
        {[65, 195, 325].map((x) => (
          <Board key={x} x={x} />
        ))}
      </Stand>
      <rect {...GRASS} fill={G1} />
      <Bands cls="ls-gb" />
      <g className="ls-sg">
        <rect {...GRASS} fill={G1} />
        <Bands />
      </g>
      <path d="M195,44L-130,190H-40ZM195,44L40,190H120ZM195,44L270,190H350ZM195,44L430,190H520Z" fill="#fff" fillOpacity={0.05} />
      <rect {...GRASS} fill="url(#ls-depth)" />
      <g transform="translate(195 44)">
        <g className="ls-gz">
          <g className="ls-gs">
            <GoalFront>
              <g transform="translate(0 43) scale(.74)">
                <Mate gk num={1} skin="#E3B088" hair="#6B4A2A" hs={0} faces={[["bored"]]} />
              </g>
            </GoalFront>
          </g>
        </g>
      </g>

      {/* ── 1 · Tercera persona: conduce de espaldas y la cámara se le echa encima ── */}
      <g className="ls-l1">
        <g className="ls-cam">
          <g className="ls-sa" opacity={0.55}>
            <Aura bolts={false} />
          </g>
          <ellipse cx={3} cy={1} rx={15} ry={3.2} {...SHADOW} />
          <g className="ls-rx">
            <g transform="translate(6 -3.2) scale(.8)">
              <Ball />
            </g>
          </g>
          <HeroBack pose="run" />
        </g>
      </g>

      {/* ── Primera persona: pies y balón del 6 (planos 2 y 4) ── */}
      <g className="ls-pv">
        {[158, 234].map((x, i) => (
          <g key={x} transform={`translate(${x} 188)`}>
            <g className={`ls-f${i}`}>
              <PovFoot />
            </g>
          </g>
        ))}
        <ellipse cx={196} cy={181} rx={14} ry={3.4} {...SHADOW} />
        <g transform="translate(195 170)">
          <g className="ls-pb">
            <g transform="scale(3)">
              <Ball />
            </g>
          </g>
        </g>
      </g>

      {/* ── 2 · POV: «eres un peso muerto» + corte de luz horizontal ── */}
      <g className="ls-l2">
        <Flying i={0} />
        <g transform="translate(0 72)">
          <g className="ls-s0">
            <Blade w={400} />
          </g>
        </g>
        <g transform="translate(270 68)">
          <g className="ls-k0">
            <Burst />
          </g>
        </g>
        <Label cls="ls-t0" x={108} y={110} small="ERES UN" big="PESO MUERTO" w={184} />
      </g>

      {/* ── 3 · Lateral de seguimiento: «eso no es un pase» + onda de choque y corte diagonal ── */}
      <g className="ls-l3">
        <Stand>
          <g className="ls-sb">
            {[0, 1, 2, 3, 4, 5, 6].map((i) => (
              <Board key={i} x={48 + i * 96} />
            ))}
          </g>
        </Stand>
        <rect {...GRASS} fill={G1} />
        <g className="ls-sc">
          {[0, 1, 2, 3, 4, 5, 6, 7, 8].map((i) => (
            <polygon key={i} points={`${i * 96},44 ${i * 96 + 48},44 ${i * 96 + 28},190 ${i * 96 - 20},190`} fill={G2} />
          ))}
        </g>
        <rect {...GRASS} fill="url(#ls-depth)" />
        <path d="M0,52H390M0,186H390" stroke="#fff" strokeOpacity={0.85} strokeWidth={1.5} />
        <g className="ls-sc">
          <g transform="translate(345 170) scale(1.4)">
            <Flying i={1} />
          </g>
        </g>
        <g transform="translate(164 112)" fill="none" stroke="#fff" strokeWidth={4}>
          <circle className="ls-w0" r={75} />
          <circle className="ls-w1" r={75} stroke={YELLOW} />
        </g>
        <g transform="translate(84 172) rotate(-37)">
          <g className="ls-s1">
            <Blade w={270} glow={YELLOW} />
          </g>
        </g>
        <g transform="translate(118 178) scale(1.5)">
          <ellipse cx={6} cy={1} rx={15} ry={3.5} {...SHADOW} />
          <HeroSide />
          <g className="ls-bx">
            <g transform="translate(0 -3.6)">
              <g className="ls-roll">
                <Ball />
              </g>
            </g>
          </g>
        </g>
        <g transform="translate(166 108)">
          <g className="ls-k1">
            <Burst />
          </g>
        </g>
        <Label cls="ls-t1" x={205} y={2} big="ESO NO ES UN PASE" w={262} size={23} />
      </g>

      {/* ── 4 · POV: «¿tú entrenas?» + destello; el 11 se queda viendo estrellas ── */}
      <g className="ls-l4">
        <Flying i={2}>
          <g className="ls-z2" transform="translate(0 -63) scale(1 .4)">
            <g className="ls-or">
              {[0, 120, 240].map((a) => (
                <path key={a} d={SPARK} transform={`rotate(${a}) translate(9 0) scale(.45)`} fill={YELLOW} stroke={K} strokeWidth={0.5} />
              ))}
            </g>
          </g>
        </Flying>
        <g transform="translate(118 72)">
          <g className="ls-s2">
            <path d="M-60,0H60M0,-60V60M-42,-42L42,42M-42,42L42,-42" stroke="#fff" strokeWidth={2} strokeLinecap="round" />
            <Burst s={9} />
          </g>
        </g>
        <Label cls="ls-t2" x={282} y={110} small="OYE, ¿TÚ" big="ENTRENAS?" w={168} />
      </g>

      {/* ── 5 · Carga la técnica especial: aura, rayos y líneas de velocidad ── */}
      <g className="ls-l5">
        <rect width={390} height={190} fill="#04140A" fillOpacity={0.5} />
        <g className="ls-sp" stroke="#fff" strokeWidth={1.6} strokeLinecap="round">
          {Array.from({ length: 16 }, (_, i) => {
            const a = ((i * 22.5 + 8) * Math.PI) / 180, c = Math.cos(a), s = Math.sin(a), R = i % 2 ? 230 : 300;
            return <path key={i} d={`M${r2(128 + 85 * c)},${r2(105 + 85 * s)}L${r2(128 + R * c)},${r2(105 + R * s)}`} />;
          })}
        </g>
        <g className="ls-cc">
          <Aura />
          <g className="ls-sh">
            <HeroBack pose="charge" />
          </g>
        </g>
        <Label cls="ls-t3" x={282} y={98} small="TÉCNICA ESPECIAL" big="¡RAJADA FINAL!" w={176} size={26} />
      </g>

      {/* ── 6 · POV del tiro: a la escuadra… por fuera. El portero ni se inmuta ── */}
      <g className="ls-l6">
        <g className="ls-fh" stroke="#fff" strokeOpacity={0.55} strokeWidth={1.5} strokeLinecap="round">
          {[[40, 190], [110, 190], [170, 190], [250, 190], [330, 190], [390, 150], [0, 130], [390, 96]].map(([x, y]) => (
            <path key={`${x},${y}`} d={`M${r2(x + (284 - x) * 0.25)},${r2(y + (28 - y) * 0.25)}L${r2(x + (284 - x) * 0.7)},${r2(y + (28 - y) * 0.7)}`} />
          ))}
        </g>
        <g transform="translate(158 190)">
          <PovFoot />
        </g>
        <g className="ls-fb">
          <g transform="scale(3)">
            <circle className="ls-fh" r={6.4} fill={YELLOW} fillOpacity={0.35} />
            <g className="ls-roll">
              <Ball />
            </g>
          </g>
        </g>
        <g className="ls-kf">
          <PovFoot />
        </g>
        <g transform="translate(196 160)">
          <g className="ls-kk">
            <Burst s={3} />
          </g>
        </g>
        <g transform="translate(284 27)">
          <g className="ls-ps">
            <Burst />
          </g>
        </g>
        <g transform="translate(326 58)">
          <text className="ls-cl ls-big" textAnchor="middle" fontSize={14} fill="#fff" strokeWidth={3} {...OUTLINE}>
            ¡CLONC!
          </text>
        </g>
        <g transform="translate(215 58)">
          <text className="ls-zz" textAnchor="middle" fontSize={10} fill="#fff" strokeWidth={2.5} {...OUTLINE}>
            z Z
          </text>
        </g>
        <Label cls="ls-t4" x={120} y={118} small="CASI…" big="¡AL PALO!" w={150} />
      </g>

      {/* ── 7 · Plano general: de rodillas con las manos a la cabeza, el aura se apaga y el equipo se ríe ── */}
      <g className="ls-l7">
        <Stand>
          <path d="M130,30V44M260,30V44" stroke="#fff" strokeOpacity={0.18} />
          {[65, 195, 325].map((x) => (
            <Board key={x} x={x} />
          ))}
        </Stand>
        <rect {...GRASS} fill={G1} />
        {[-7, -5, -3, -1, 1, 3, 5].map((i) => (
          <polygon key={i} points={`${pt(i * 48, 44)} ${pt((i + 1) * 48, 44)} ${pt((i + 1) * 48, 190)} ${pt(i * 48, 190)}`} fill={G2} />
        ))}
        <rect {...GRASS} fill="url(#ls-depth)" />
        <use href="#ls-half" />
        <use href="#ls-half" transform="translate(390 0) scale(-1 1)" />
        <ellipse cx={195} cy={118} rx={36} ry={17} fill="none" stroke="#fff" strokeOpacity={0.85} strokeWidth={1.5} />
        <g transform="translate(347 126) scale(.84)">
          <Mate gk num={1} skin="#E3B088" hair="#6B4A2A" hs={0} faces={[["bored"]]} />
        </g>
        {MATES.map((m, i) => (
          <g key={m.num} transform={`translate(${WIDE[i][0]} ${WIDE[i][1]}) scale(.92)`}>
            {/* se encoge de hombros · lo señala partiéndose · en jarras sacando la lengua */}
            <Mate {...m} body="ls-lg" arms={([[16, 108], [10, -100], [40, -92]] as [number, number][])[i]} armR={i === 1 ? [82, 6] : undefined} faces={[[i === 2 ? "tongue" : "laugh"]]} />
          </g>
        ))}
        {JA.map(([x, y, t], i) => (
          <g key={x} transform={`translate(${x} ${y}) rotate(${i * 7 - 8})`}>
            <text className={`ls-j${i}`} textAnchor="middle" fontSize={11} fill={YELLOW} strokeWidth={2.6} {...OUTLINE}>
              {t}
            </text>
          </g>
        ))}
        <g transform="translate(268 184) scale(1.35)">
          <g className="ls-a6">
            <Aura bolts={false} />
          </g>
          <ellipse cx={3} cy={1} rx={15} ry={3.4} {...SHADOW} />
          <HeroBack pose="knees" />
        </g>
        <g transform="translate(272 96)">
          <g className="ls-b6">
            <path d="M-58,-12Q-58,-22 -48,-22H48Q58,-22 58,-12V-8Q58,2 48,2H4L-3,14L-6,2H-48Q-58,2 -58,-8Z" fill="#fff" stroke={K} strokeWidth={1.1} strokeLinejoin="round" />
            <text y={-5.8} textAnchor="middle" fontSize={11.5} fill="#111">
              ¡Me ha botado mal!
            </text>
          </g>
        </g>
      </g>

      {/* fogonazo de corte de cámara e indicador de plano */}
      <rect className="ls-fl" width={390} height={190} fill="#fff" />
      <Tag cls="ls-tp" text="POV" />
      <Tag cls="ls-tc" text="CAM" />
    </svg>
  );
}
