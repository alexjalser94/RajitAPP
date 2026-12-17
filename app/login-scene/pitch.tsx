import type { ReactNode } from "react";
import { G2, K, YELLOW, r2 } from "./anim";

/** Grada y valla publicitaria del fondo; `children` son los rótulos de la valla. */
export function Stand({ children }: { children?: ReactNode }) {
  return (
    <>
      <rect width={390} height={32} fill="var(--me-surface-elevated)" />
      <rect width={390} height={32} fill="url(#ls-crowd)" />
      <rect y={30} width={390} height={14} fill={K} />
      <path d="M0,30.5H390" stroke="#fff" strokeOpacity={0.18} />
      {children}
    </>
  );
}
export function Board({ x }: { x: number }) {
  return (
    <text x={x} y={40.4} textAnchor="middle" fontSize={8.5} letterSpacing={1.2} fill={YELLOW}>
      RAJITAPP
    </text>
  );
}

// ── Vista hacia la portería (de espaldas y primera persona): horizonte en y=44, punto de fuga en x=195 ──
/** Franjas de césped en progresión geométrica desde el horizonte: escalarlas ×1,5² las deja igual, y así «avanzan» sin fin. */
export function Bands({ cls }: { cls?: string }) {
  return (
    <g transform="translate(0 44)">
      <g className={cls}>
        {[-13, -11, -9, -7, -5, -3, -1].map((k) => (
          <rect key={k} y={r2(146 * 1.5 ** k)} width={390} height={r2(146 * (1.5 ** (k + 1) - 1.5 ** k))} fill={G2} />
        ))}
      </g>
    </g>
  );
}

/** Portería de frente con el área pequeña, en coordenadas relativas al punto de fuga (tamaño de tiro); `children` es el portero. */
export function GoalFront({ children }: { children?: ReactNode }) {
  return (
    <>
      <g fill="none" stroke="#fff" strokeLinecap="round" strokeLinejoin="round">
        <path d="M-1400,42H1400M-1400,60.5H1400M-226,42L-326,60.5M226,42L326,60.5M-498,42L-5976,504H5976L498,42" strokeOpacity={0.85} strokeWidth={2} />
        <ellipse cy={108} rx={6} ry={1.8} fill="#fff" fillOpacity={0.85} stroke="none" />
        {/* red translúcida: fondo, techo y laterales */}
        {["-80,-12 80,-12 78,36 -78,36", "-90,-18 90,-18 80,-12 -80,-12", "-90,-18 -80,-12 -78,36 -90,42", "90,-18 80,-12 78,36 90,42"].map((p) => (
          <g key={p} strokeWidth={0.7} strokeOpacity={0.7}>
            <polygon points={p} fill="#fff" fillOpacity={0.12} />
            <polygon points={p} fill="url(#ls-net)" stroke="none" />
          </g>
        ))}
      </g>
      {children}
      <path d="M-90,42V-18H90V42" fill="none" stroke="#fff" strokeWidth={3.4} strokeLinejoin="round" strokeLinecap="round" />
    </>
  );
}

// ── Plano general en semiperspectiva: c = desplazamiento desde el centro medido en la banda cercana ──
const FAR = 50;
const NEAR = 186;
export const px = (c: number, y: number) => r2(195 + c * (0.72 + (0.28 * (y - FAR)) / (NEAR - FAR)));
export const pt = (c: number, y: number) => `${px(c, y)},${y}`;
const GOAL = -186; // línea de fondo izquierda

/** Media cancha izquierda; la derecha es su espejo. */
export function HalfPitch() {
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
