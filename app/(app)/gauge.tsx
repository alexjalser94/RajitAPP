// Medidor semicircular 0-100 (SVG propio, sin animación). `zones`: tramos con su límite superior exclusivo, de menor a mayor.
type Zone = { to: number; color: string; label: string };

const pt = (v: number, r: number) => {
  const a = Math.PI * (1 - v / 100);
  return `${(60 + r * Math.cos(a)).toFixed(2)} ${(60 - r * Math.sin(a)).toFixed(2)}`;
};

export function Gauge({ value, text, zones, title }: { value: number | null; text: string; zones: Zone[]; title: string }) {
  return (
    <svg viewBox="0 0 120 84" role="img" aria-label={value === null ? `${title}: ${text}` : `${title}: ${value} de 100, ${text}`} className="mx-auto w-full max-w-60">
      {zones.map((z, i) => (
        <path key={z.to} d={`M ${pt(i ? zones[i - 1].to : 0, 50)} A 50 50 0 0 1 ${pt(z.to, 50)}`} fill="none" stroke={z.color} strokeWidth={10} />
      ))}
      {value !== null && <path d={`M 60 60 L ${pt(value, 40)}`} stroke="currentColor" strokeWidth={2.5} strokeLinecap="round" />}
      <circle cx={60} cy={60} r={3.5} fill="currentColor" />
      <text x={60} y={79} textAnchor="middle" fill="currentColor" fontSize={13} fontWeight={700}>{value === null ? "—" : `${value}/100`}</text>
    </svg>
  );
}
