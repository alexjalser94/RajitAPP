import { matchWeather } from "@/lib/weather";

// Previsión del tiempo a la hora del partido en el Recinto Ferial Norte.
export async function MatchWeather({ playedOn, kickoff }: { playedOn: string; kickoff: string | null }) {
  const w = await matchWeather(playedOn, kickoff);
  if (!w) return null;
  return (
    <span className="mt-1 block text-xs text-muted" title="Previsión en el Recinto Ferial Norte (Las Rozas)">
      {w.icon} {w.label} · {w.temp}°C · 🌧️ {w.rain}% · 💨 {w.wind} km/h
    </span>
  );
}
