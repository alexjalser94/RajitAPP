"use client";

import { useState } from "react";

export type ChartPoint = { label: string; value: number; delta: number | null; detail?: string };

const W = 320, H = 160, PX = 14, PT = 22, PB = 24;
const eur = (v: number) => v.toLocaleString("es-ES", { style: "currency", currency: "EUR" });
const signed = (d: number) => `${d > 0 ? "▲ +" : d < 0 ? "▼ " : "— "}${eur(d)}`;

// Evolución del valor de mercado por partido (SVG propio). Puntos en orden cronológico.
export default function ValueChart({ points }: { points: ChartPoint[] }) {
  const [sel, setSel] = useState(points.length - 1);
  if (points.length < 2) return <p className="text-sm text-muted">Aún no hay suficientes partidos</p>;

  const vals = points.map((p) => p.value);
  const max = Math.max(...vals), min = Math.min(...vals);
  const span = max - min || 1;
  const x = (i: number) => PX + (i * (W - 2 * PX)) / (points.length - 1);
  const y = (v: number) => PT + (1 - (v - min) / span) * (H - PT - PB);
  const line = points.map((p, i) => `${i ? "L" : "M"}${x(i).toFixed(1)} ${y(p.value).toFixed(1)}`).join(" ");
  const area = `${line} L${x(points.length - 1)} ${H - PB} L${x(0)} ${H - PB} Z`;
  const iMax = vals.indexOf(max), iMin = vals.indexOf(min);
  const step = Math.ceil(points.length / 6);
  const cur = points[sel];
  const go = (d: number) => setSel((s) => Math.min(points.length - 1, Math.max(0, s + d)));
  const alt = `Evolución del valor: inicio ${eur(vals[0])}, máximo ${eur(max)}, mínimo ${eur(min)}, actual ${eur(vals[vals.length - 1])}.`;

  return (
    <div className="flex flex-col gap-2">
      <svg viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="xMidYMid meet" role="img" aria-label={alt} className="h-auto w-full">
        <defs>
          <linearGradient id="vc-area" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="var(--me-brand)" stopOpacity="0.35" />
            <stop offset="100%" stopColor="var(--me-brand)" stopOpacity="0" />
          </linearGradient>
        </defs>
        <line x1={PX} x2={W - PX} y1={H - PB} y2={H - PB} stroke="var(--me-border)" />
        <path d={area} fill="url(#vc-area)" />
        <path d={line} fill="none" stroke="var(--me-brand)" strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" />
        {points.map((p, i) => {
          const up = (p.delta ?? 0) >= 0;
          const last = i === points.length - 1;
          return (
            <g key={i} onClick={() => setSel(i)}>
              <circle cx={x(i)} cy={y(p.value)} r="14" fill="transparent" />
              <circle cx={x(i)} cy={y(p.value)} r={last ? 5.5 : 3.5} fill={p.delta == null ? "var(--me-brand)" : up ? "var(--me-success-source)" : "var(--me-critical-source)"}
                stroke={i === sel ? "var(--me-text)" : "var(--me-surface, #fff)"} strokeWidth={i === sel ? 2 : 1.5} />
              {(i % step === 0 || last) && (
                <text x={x(i)} y={H - 7} textAnchor={i === 0 ? "start" : last ? "end" : "middle"} fontSize="10" fill="var(--me-text-muted)">{p.label}</text>
              )}
            </g>
          );
        })}
        <text x={x(iMax)} y={y(max) - 8} textAnchor={iMax === 0 ? "start" : iMax === points.length - 1 ? "end" : "middle"} fontSize="10" fontWeight="600" fill="var(--me-text)">{eur(max)}</text>
        {min !== max && (
          <text x={x(iMin)} y={Math.min(y(min) + 15, H - PB - 3)} textAnchor={iMin === 0 ? "start" : iMin === points.length - 1 ? "end" : "middle"} fontSize="10" fill="var(--me-text-muted)">{eur(min)}</text>
        )}
      </svg>
      <div className="flex items-center gap-2">
        <button type="button" onClick={() => go(-1)} disabled={sel === 0} aria-label="Partido anterior" className="btn-ghost min-h-11 min-w-11 shrink-0 !px-0">‹</button>
        <p className="min-w-0 flex-1 break-words text-center text-sm" aria-live="polite">
          <span className="text-muted">{cur.label}</span> · <span className="font-mono font-semibold">{eur(cur.value)}</span>
          {cur.delta != null && <> · <span className={cur.delta > 0 ? "text-success" : cur.delta < 0 ? "text-danger" : "text-muted"}>{signed(cur.delta)}</span></>}
        </p>
        <button type="button" onClick={() => go(1)} disabled={sel === points.length - 1} aria-label="Partido siguiente" className="btn-ghost min-h-11 min-w-11 shrink-0 !px-0">›</button>
      </div>
      {cur.detail && <p className="break-words text-center text-xs text-muted">{cur.detail}</p>}
    </div>
  );
}
