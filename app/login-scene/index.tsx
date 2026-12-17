/**
 * Escena decorativa del login (Server Component, SVG + CSS, sin JS en cliente).
 * El 6 de FF Videosistemas cruza el campo rajando de sus propios compañeros (bocadillos de cómic),
 * llega al área, tira... y la manda a las nubes. Bucle de 9 s; todo cuelga del mismo reloj.
 * Sin animación (prefers-reduced-motion) queda el fotograma base: el 6 con el balón soltándole una pulla al 3.
 */
import { G1, G2, HG, K, MATES, XB, YELLOW, css } from "./anim";
import { HalfPitch, pt } from "./pitch";
import { Hero, Mate } from "./players";
const SPARK = "M0,-5Q1,-1 5,0Q1,1 0,5Q-1,1 -5,0Q-1,-1 0,-5Z";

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
