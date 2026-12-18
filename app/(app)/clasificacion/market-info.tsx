// Criterios del valor de mercado. Refleja market_moves (0040); si cambia el SQL, actualizar aquí.
const MEDIA: [string, string][] = [
  ["menos de 1", "−5 €"],
  ["1 a menos de 3", "−3 €"],
  ["3 a menos de 5", "−1 €"],
  ["5 a 6 (ambos incluidos)", "0 €"],
  ["más de 6 y menos de 7", "+1 €"],
  ["7 a menos de 8", "+2 €"],
  ["8 a menos de 9", "+3 €"],
  ["9 a menos de 10", "+5 €"],
  ["10 exacto", "+10 €"],
];

const OTROS: [string, [string, string][]][] = [
  ["Premios del partido", [["MVP", "+4 €"], ["ÑVP (Vaya día)", "−4 €"], ["Dandy", "+2 €"]]],
  ["Portería", [
    ["Portero con portería a cero", "+2 €"],
    ["Más de 3 goles encajados: portero", "−2 €"],
    ["Más de 3 goles encajados: resto", "−1 €"],
  ]],
  ["Goles y asistencias", [
    ["Gol (de penalti: 1 €)", "+1,50 €"],
    ["Doblete (total)", "+3,50 €"],
    ["Hat-trick (total)", "+6 €"],
    ["Cada gol desde el cuarto", "+1,50 €"],
    ["Portero: cada gol", "+3 €"],
    ["Portero: penalti parado", "+5 €"],
    ["Gol de chilena (aprobada)", "+15 €"],
    ["Asistencia", "+0,20 €"],
  ]],
  ["Tarjetas (solo la más grave)", [
    ["Amarilla por hablar", "−2 €"],
    ["Amarilla por patada u otro motivo", "−1 €"],
    ["Doble amarilla (sin roja)", "−5 €"],
    ["Roja por hablar", "−10 €"],
    ["Roja por patada u otro motivo", "−7 €"],
  ]],
];

function Rows({ rows }: { rows: [string, string][] }) {
  return (
    <ul className="flex flex-col">
      {rows.map(([k, v]) => (
        <li key={k} className="flex justify-between gap-3 border-b border-line py-1 last:border-0">
          <span>{k}</span>
          <span className="font-mono font-semibold">{v}</span>
        </li>
      ))}
    </ul>
  );
}

// embedded: dentro de otra tarjeta (sin borde ni fondo propios).
export default function MarketInfo({ embedded = false }: { embedded?: boolean }) {
  return (
    <details className={embedded ? "border-t border-line pt-1 text-sm" : "card rounded-[var(--me-radius)] text-sm"}>
      <summary className="min-h-11 cursor-pointer font-semibold">ℹ️ Cómo se calcula</summary>
      <div className="flex flex-col gap-3 pt-2">
        <p className="text-muted">Todos empiezan en 10 € y el valor nunca baja de 0 €. Solo cambia a quien juega el partido; sin nota visible, la media cuenta 0 €.</p>
        <div>
          <h3 className="font-semibold">Nota media del partido</h3>
          <Rows rows={MEDIA} />
        </div>
        {OTROS.map(([title, rows]) => (
          <div key={title}>
            <h3 className="font-semibold">{title}</h3>
            <Rows rows={rows} />
          </div>
        ))}
        <p className="text-muted">El valor se calcula solo con partidos terminados y votaciones cerradas.</p>
      </div>
    </details>
  );
}
