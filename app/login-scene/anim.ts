/** Constantes y CSS generado de la escena del login (fotograma fijo + animaciones sobre un mismo reloj). */

export const LOOP = 9; // s
export const RUN = 58; // % en que llega a la zona de tiro
export const KICK = 62; // % del golpeo
export const MISS = 65.5; // % en que el equipo ve que se va fuera
export const RESET = 95; // % en que todo se recompone
export const HG = 180; // suelo del protagonista
export const X0 = -26; // x de salida (fuera de plano)
export const XK = 280; // x donde arma el tiro
export const V = (XK - X0) / RUN; // px por % de bucle
export const STILL_X = 112; // x del 6 en el fotograma fijo

export const K = "#0B0B0B";
export const YELLOW = "#FFD700";
export const GREEN = "#1FA04A";
export const GREEN_D = "#127536";
export const WHITE = "#F6F8FA";
export const STRIPE = "#E6F3FF";
export const BOOT = "#17181C";
export const G1 = "#3F7F3A";
export const G2 = "#498B41";
export const OUT = { stroke: "#0D2616", strokeWidth: 0.6, strokeLinejoin: "round" } as const;

export const MATES = [
  { x: 72, y: 153, num: 3, skin: "#F0C7A0", hair: "#3A2414", hs: 0 },
  { x: 150, y: 157, num: 9, skin: "#C98F62", hair: "#17120F", hs: 1 },
  { x: 226, y: 153, num: 11, skin: "#8A5A3C", hair: "#0F0D0C", hs: 2 },
];
export const SAY = [["¡Pásala, hombre!"], ["Menudo control…"], ["¡Corre, que", "no es tarde!"], ["¡Me ha", "botado mal!"]];
/** % en que suelta cada pulla: justo al rebasar al compañero. */
export const HIT = MATES.map((m) => (m.x + 10 - X0) / V);

// ── CSS generado: fotograma fijo (base) + animaciones, todas sobre el mismo reloj ──
type Stop = [number, string];
export const r2 = (n: number) => Math.round(n * 100) / 100;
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
export const XB = XK + OFF[1];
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

export const css = `
.ls{display:block;width:100%;height:auto}
.ls text{font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;font-weight:700}
${base.join("")}
@media (prefers-reduced-motion:no-preference){
${keys.join("\n")}
@keyframes ls-bob{to{transform:translateY(.7px)}}
.ls-bob{animation:ls-bob 1.7s ease-in-out infinite alternate}
}`;
