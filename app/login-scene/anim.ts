/** Constantes y CSS generado de la escena del login (fotograma fijo + animaciones sobre un mismo reloj). */

export const LOOP = 10; // s
/** Cortes de cámara (% del bucle): 3.ª persona → POV → lateral → POV → carga → tiro (POV) → plano general. */
export const CUT = { pov1: 13, side: 29, pov2: 46, charge: 61, shot: 68, end: 81 };
export const HIT = [21, 37, 53]; // % de cada rajada
export const KICK = 69.5; // % del golpeo
export const POST = 74.5; // % en que el balón pega en la escuadra
const STEP = 0.625; // s por zancada doble; divide al bucle para que no haya salto al reiniciar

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
  { num: 3, skin: "#F0C7A0", hair: "#3A2414", hs: 0 },
  { num: 9, skin: "#C98F62", hair: "#17120F", hs: 1 },
  { num: 11, skin: "#8A5A3C", hair: "#0F0D0C", hs: 2 },
];

// ── CSS generado: fotograma fijo (base) + animaciones ──
type Stop = [number, string];
export const r2 = (n: number) => Math.round(n * 100) / 100;
/** Siempre la misma lista de funciones para que el navegador interpole sin saltos. */
const tf = (x = 0, y = 0, deg = 0, sx = 1, sy = sx) => `transform:translate(${r2(x)}px,${r2(y)}px) rotate(${deg}deg) scale(${r2(sx)},${r2(sy)})`;
const rot = (d: number) => `transform:rotate(${d}deg)`;
const tx = (x: number) => `transform:translateX(${r2(x)}px)`;
const sy = (s: number) => `transform:scaleY(${s})`;
const sc = (s: number) => `transform:scale(${s})`;
const ON = "opacity:1;visibility:visible";
const OFF = "opacity:0;visibility:hidden";

const base: string[] = [];
const keys: string[] = [];
/** Registra una clase sobre el reloj del bucle: `still` es su estado sin animación; `stops`, su recorrido (se rellena hasta 0 % y 100 %). */
const A = (name: string, still: string, stops: Stop[], timing = "linear") => {
  const s = [...stops];
  if (s[0][0] > 0) s.unshift([0, s[0][1]]);
  if (s[s.length - 1][0] < 100) s.push([100, s[s.length - 1][1]]);
  base.push(`.ls-${name}{${still}}`);
  keys.push(`@keyframes ls-${name}{${s.map(([p, c]) => `${r2(p)}%{${c}}`).join("")}}.ls-${name}{animation:ls-${name} ${LOOP}s ${timing} infinite}`);
};
/** Bucle corto independiente (zancadas, pulsos): fotogramas equidistantes; el fijo es el primero. */
const L = (name: string, frames: string[], dur = STEP, timing = "linear") => {
  base.push(`.ls-${name}{${frames[0]}}`);
  keys.push(`@keyframes ls-${name}{${frames.map((c, i) => `${r2((i * 100) / (frames.length - 1))}%{${c}}`).join("")}}.ls-${name}{animation:ls-${name} ${dur}s ${timing} infinite}`);
};
/** Visible solo dentro de las ventanas [a, b] (cortes secos). */
const vis = (...w: [number, number][]): Stop[] =>
  w.flatMap(([a, b]): Stop[] => [...(a > 0 ? [[a - 0.01, OFF] as Stop] : []), [a, ON], [b - 0.01, ON], ...(b < 100 ? [[b, OFF] as Stop] : [])]);
/** Rótulo que entra de golpe en `a` y se va en `b`. */
const pop = (a: number, b: number): Stop[] => {
  const o = (v: number, s: number, y = 0) => `opacity:${v};visibility:${v ? "visible" : "hidden"};${tf(0, y, 0, s)}`;
  return [[a - 0.01, o(0, 2.2)], [a, o(0.6, 2.2)], [a + 1.2, o(1, 0.94)], [a + 2, o(1, 1)], [b - 1, o(1, 1)], [b, o(0, 1, -3)]];
};
/** Destello de impacto. */
const burst = (h: number): Stop[] => [[h - 0.01, `${OFF};${tf(0, 0, 0, 0.2)}`], [h, `${ON};${tf(0, 0, 0, 0.2)}`], [h + 1.2, `${ON};${tf(0, 0, 30, 1.2)}`], [h + 2.2, `${OFF};${tf(0, 0, 45, 1.5)}`]];
/** Corte de luz: barre desde su origen y se afina hasta apagarse. */
const slash = (h: number): Stop[] => [[h - 0.01, `${OFF};${tf(0, 0, 0, 0, 1)}`], [h, `${ON};${tf(0, 0, 0, 0, 1)}`], [h + 0.8, `${ON};${tf(0, 0, 0, 1, 1)}`], [h + 2.5, `${ON};${tf(0, 0, 0, 1, 0.5)}`], [h + 4, `${OFF};${tf(0, 0, 0, 1, 0)}`]];
const ring = (h: number): Stop[] => [[h - 0.01, `opacity:0;${tf(0, 0, 0, 0.1)}`], [h, `opacity:1;${tf(0, 0, 0, 0.1)}`], [h + 3.5, `opacity:0;${tf()}`]];

// ── Capas: una por plano ──
A("l1", ON, vis([0, CUT.pov1]));
A("l2", OFF, vis([CUT.pov1, CUT.side]));
A("l3", OFF, vis([CUT.side, CUT.pov2]));
A("l4", OFF, vis([CUT.pov2, CUT.charge]));
A("l5", OFF, vis([CUT.charge, CUT.shot]));
A("l6", OFF, vis([CUT.shot, CUT.end]));
A("l7", OFF, vis([CUT.end, 100]));
A("pv", OFF, vis([CUT.pov1, CUT.side], [CUT.pov2, CUT.charge])); // pies y balón en primera persona
A("sg", OFF, vis([CUT.charge, CUT.end])); // césped quieto: el 6 ya no corre
A("tp", OFF, vis([CUT.pov1, CUT.side], [CUT.pov2, CUT.charge], [CUT.shot, CUT.end]));
A("tc", OFF, vis([0, CUT.pov1], [CUT.side, CUT.pov2], [CUT.charge, CUT.shot], [CUT.end, 100]));
// Fogonazo suave en cada corte de cámara y en cada impacto.
const FL = ([...Object.values(CUT).map((p) => [p, 0.6]), ...HIT.map((p) => [p, 0.4]), [POST, 0.35]] as Stop[] & [number, number][]).sort((a, b) => a[0] - b[0]);
A("fl", "opacity:0", [[0, "opacity:.6"], [1.2, "opacity:0"], ...FL.flatMap(([p, v]): Stop[] => [[p - 0.4, "opacity:0"], [p, `opacity:${v}`], [p + 1.2, "opacity:0"]]), [99.6, "opacity:0"], [100, "opacity:.6"]]);

// ── Fondo hacia la portería: el césped avanza y la portería crece ──
L("gb", [sy(1), sy(2.25)]);
A("gz", sc(0.42), [[0, sc(0.22)], [CUT.charge - 0.01, sc(0.34)], [CUT.charge, sc(0.62)], [CUT.shot - 0.01, sc(0.62)], [CUT.shot, sc(1)]]);
A("gs", tf(), [[POST, tf()], [POST + 0.4, tf(3, -2)], [POST + 0.8, tf(-3, 1)], [POST + 1.2, tf(2, 0)], [POST + 1.6, tf()]]);

// ── Plano 1: el 6 de espaldas, la cámara se le echa encima ──
A("cam", tf(128, 184, 0, 2.5), [[0, tf(168, 186, 0, 1.9)], [CUT.pov1, tf(195, 228, 0, 3.4)]], "ease-in");
L("rb", [tf(), tf(0, -1.6), tf(), tf(0, -1.6), tf()]);
L("rl0", [tf(0, 0, 3), tf(0, -2.5, -2), tf(0, 0, 3)]);
L("rl1", [tf(0, -2.5, 2), tf(0, 0, -3), tf(0, -2.5, 2)]);
L("rk0", [sy(1), sy(0.4), sy(1)]);
L("rk1", [sy(0.4), sy(1), sy(0.4)]);
L("rt", [rot(-2.5), rot(2.5), rot(-2.5)]);
L("rs0", [rot(4), rot(24), rot(4)]);
L("re0", [rot(-95), rot(-35), rot(-95)]);
L("rs1", [rot(24), rot(4), rot(24)]);
L("re1", [rot(-35), rot(-95), rot(-35)]);
L("rx", [tx(-3), tx(6), tx(-3)]);

// ── Primera persona: pies y balón del 6 ──
L("f0", [tf(), tf(0, -16), tf()]);
L("f1", [tf(0, -16), tf(), tf(0, -16)]);
L("pb", [tf(-5, 0, -25), tf(5, -3, 25), tf(-5, 0, -25)]);
/** Compañero visto desde los ojos del 6: sus ojos quedan siempre en el horizonte (y=44). */
const P = (x: number, s: number) => tf(x, 44 + 55 * s, 0, s);

// Plano 2 (POV): corte de luz horizontal, el 3 sale despedido.
A("p0", P(270, 1.9), [[CUT.pov1, P(250, 0.3)], [15, P(255, 0.48)], [17, P(261, 0.8)], [19, P(266, 1.3)], [HIT[0], P(270, 1.9)], [HIT[0] + 1, tf(286, 138, 0, 1.75)], [HIT[0] + 3, tf(330, 70, 0, 1)], [HIT[0] + 5.5, tf(420, -20, 0, 0.5)]]);
A("q0", rot(0), [[HIT[0], rot(0)], [HIT[0] + 1, rot(-25)], [HIT[0] + 5.5, rot(-420)]]);
A("s0", OFF, slash(HIT[0] - 0.6));
A("k0", OFF, burst(HIT[0]));
A("t0", OFF, pop(15.5, 28.5));

// Plano 3 (lateral de seguimiento): onda de choque y corte diagonal, el 9 vuela.
A("sc", tx(0), [[CUT.side, tx(0)], [CUT.pov2, tx(-384)]]);
A("sb", tx(0), [[CUT.side, tx(0)], [CUT.pov2, tx(-192)]]);
// Carrera de perfil: 4 fases por zancada (apoyo delante, bajo el cuerpo, impulso atrás, recogida).
const TH = [-38, -5, 26, -12]; // muslo
const KN = [8, 18, 50, 100]; // rodilla
const SH = [30, 0, -35, 0]; // hombro (contrario a la pierna de su lado)
const EL = [-70, -80, -95, -80]; // codo
const ph = (t: number[], o: number) => [0, 1, 2, 3, 4].map((k) => rot(t[(k + o) % 4]));
L("ta", ph(TH, 3));
L("ka", ph(KN, 3));
L("tb", ph(TH, 1));
L("kb", ph(KN, 1));
L("sl", ph(SH, 3));
L("el", ph(EL, 3));
L("sr", ph(SH, 1));
L("er", ph(EL, 1));
L("up", [rot(6), rot(9), rot(6), rot(9), rot(6)]);
L("hop", [tf(0, -1.5), tf(0, 0.5), tf(0, -1.5), tf(0, 0.5), tf(0, -1.5)]);
L("bx", [tx(22), tx(23), tx(21), tx(19), tx(22)]);
L("roll", [rot(0), rot(360)], STEP / 2);
A("p1", tf(), [[HIT[1], tf()], [HIT[1] + 1, tf(30, -20)], [HIT[1] + 4, tf(180, -82)], [HIT[1] + 6, tf(330, -120)]]);
A("q1", rot(0), [[HIT[1], rot(0)], [HIT[1] + 6, rot(600)]]);
A("w0", "opacity:0", ring(HIT[1]));
A("w1", "opacity:0", ring(HIT[1] + 0.8));
A("s1", OFF, slash(HIT[1] - 0.6));
A("k1", OFF, burst(HIT[1]));
A("t1", OFF, pop(31.5, 45.5));

// Plano 4 (POV): destello, el 11 se queda viendo estrellas y se desploma.
A("p2", P(118, 1.9), [[CUT.pov2, P(142, 0.3)], [48, P(136, 0.5)], [50, P(128, 0.85)], [51.5, P(122, 1.3)], [HIT[2], P(118, 1.9)], [58.5, P(118, 1.9)], [CUT.charge, tf(96, 174, 0, 1.9)]]);
A("q2", rot(0), [[HIT[2], rot(0)], [54, rot(-13)], [55.5, rot(11)], [57, rot(-11)], [58.5, rot(9)], [CUT.charge, rot(-86)]], "ease-in-out");
A("s2", OFF, [[HIT[2] - 0.01, `${OFF};${tf(0, 0, 0, 0.2)}`], [HIT[2], `${ON};${tf(0, 0, 0, 0.2)}`], [HIT[2] + 1.5, `${ON};${tf(0, 0, 40, 1.5)}`], [HIT[2] + 3.5, `${OFF};${tf(0, 0, 70, 2.2)}`]]);
A("t2", OFF, pop(48.5, 60.5));
L("or", [rot(0), rot(360)], STEP * 2);
// Caras: neutra hasta el impacto, ojos en espiral después.
HIT.forEach((h, i) => {
  A(`n${i}`, ON, vis([0, h]));
  A(`z${i}`, OFF, vis([h, 100]));
});

// ── Plano 5: carga la técnica (aura y rayos)… ──
A("cc", tf(128, 214, 0, 2.6), [[CUT.charge, tf(128, 214, 0, 2.6)], [CUT.shot, tf(128, 220, 0, 2.85)]]);
L("sh", [tf(0.4), tf(-0.4, 0.2), tf(0.3, -0.2), tf(-0.3), tf(0.4)], 0.2);
L("au", [tf(), tf(0, 0, 0, 1.05, 1.1), tf()], STEP / 2);
L("bz0", ["opacity:1", "opacity:0", "opacity:1"], 0.25, "steps(1,end)");
L("bz1", ["opacity:0", "opacity:1", "opacity:0"], 0.25, "steps(1,end)");
L("sp", ["opacity:.25", "opacity:.7", "opacity:.25"], 0.25);
A("t3", OFF, pop(62.5, CUT.shot));

// ── …y tira (POV): a la escuadra, por fuera. El portero ni se inmuta. ──
A("fb", tf(195, 172), [[KICK, tf(195, 172)], [71, tf(222, 112, 0, 0.62)], [72.5, tf(250, 66, 0, 0.44)], [POST, tf(283, 28, 0, 0.3)], [76, tf(322, 0, 0, 0.36)], [78, tf(372, -34, 0, 0.4)]]);
A("fh", OFF, vis([KICK, POST]));
A("kf", tf(236, 222, 20), [[CUT.shot, tf(236, 222, 20)], [KICK - 0.2, tf(210, 172, -8)], [71, tf(236, 150, -24)], [73, tf(254, 226)]]);
A("kk", OFF, burst(KICK));
A("ps", OFF, burst(POST));
A("cl", OFF, pop(POST, 79));
A("t4", OFF, pop(75.6, CUT.end));
A("zz", OFF, pop(76.5, CUT.end));

// ── Plano 6 (general): de rodillas, manos a la cabeza, el aura se apaga y el equipo se ríe ──
A("ha", rot(20), [[CUT.end, rot(20)], [84, rot(142)]], "ease-out");
A("he", rot(-10), [[CUT.end, rot(-10)], [84, rot(115)]], "ease-out");
A("hh", tf(), [[84, tf()], [86, tf(0, 1.4)], [88, tf(-0.9, 1.4)], [90, tf(0.9, 1.4)], [92, tf(-0.9, 1.4)], [94, tf(0, 1.4)]], "ease-in-out");
A("a6", "opacity:0", [[CUT.end, "opacity:.75"], [88, "opacity:0"]]);
L("lg", [tf(), tf(0, -1.1), tf()], STEP / 2);
A("j0", OFF, pop(83.5, 98));
A("j1", OFF, pop(85, 98));
A("j2", OFF, pop(86.5, 98));
A("b6", OFF, pop(88.5, 98.5));

export const css = `
.ls{display:block;width:100%;height:auto;pointer-events:none}
.ls text{font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;font-weight:700}
.ls .ls-big{font-weight:900}
${base.join("")}
@media (prefers-reduced-motion:no-preference){
${keys.join("\n")}
.ls-sa{display:none}
}`;
