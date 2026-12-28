import { cacheLife } from "next/cache";

// Recinto Ferial Norte (Las Rozas de Madrid, 28232). Solo se envían coordenadas a Open-Meteo.
const URL =
  "https://api.open-meteo.com/v1/forecast?latitude=40.505&longitude=-3.885" +
  "&hourly=temperature_2m,precipitation_probability,weather_code,wind_speed_10m&timezone=Europe%2FMadrid&forecast_days=16";

export type Weather = { icon: string; label: string; temp: number; rain: number; wind: number };

// Códigos WMO agrupados.
function describe(code: number): [string, string] {
  if (code === 0) return ["☀️", "Despejado"];
  if (code <= 2) return ["⛅", "Poco nuboso"];
  if (code === 3) return ["☁️", "Nublado"];
  if (code === 45 || code === 48) return ["🌫️", "Niebla"];
  if (code >= 51 && code <= 57) return ["🌦️", "Llovizna"];
  if (code >= 61 && code <= 67) return ["🌧️", "Lluvia"];
  if (code >= 71 && code <= 77) return ["❄️", "Nieve"];
  if (code >= 80 && code <= 82) return ["🌧️", "Chubascos"];
  if (code >= 85 && code <= 86) return ["❄️", "Nevadas"];
  return ["⛈️", "Tormenta"];
}

async function forecast(): Promise<Record<string, Weather>> {
  "use cache: remote"; // compartida entre instancias; con la API caída se sirve la última previsión hasta 1 día
  cacheLife("hours");
  const r = await fetch(URL, { signal: AbortSignal.timeout(8000) });
  if (!r.ok) throw new Error(`open-meteo ${r.status}`);
  const h = (await r.json()).hourly as { time: string[]; temperature_2m: number[]; precipitation_probability: number[]; weather_code: number[]; wind_speed_10m: number[] };
  const out: Record<string, Weather> = {};
  h.time.forEach((t, i) => {
    const [icon, label] = describe(h.weather_code[i]);
    out[t] = { icon, label, temp: Math.round(h.temperature_2m[i]), rain: h.precipitation_probability[i] ?? 0, wind: Math.round(h.wind_speed_10m[i]) };
  });
  return out;
}

// Previsión a la hora del partido (null si pasa de 16 días, ya se jugó o la API falla).
export async function matchWeather(playedOn: string, kickoff: string | null): Promise<Weather | null> {
  try {
    return (await forecast())[`${playedOn}T${(kickoff ?? "12:00").slice(0, 2)}:00`] ?? null;
  } catch (e) {
    console.error(`[weather] ${e instanceof Error ? e.message : e}`);
    return null;
  }
}
