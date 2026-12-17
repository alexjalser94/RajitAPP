import { YELLOW, r2 } from "./anim";

// ── Campo en semiperspectiva: c = desplazamiento desde el centro medido en la banda cercana ──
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
