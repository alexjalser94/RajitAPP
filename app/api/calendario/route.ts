import { createClient } from "@/lib/supabase/server";
import { MATCH_COLS, type Match } from "@/lib/matches";

// Calendario de partidos en formato iCalendar (.ics): se abre en Google Calendar, iPhone, Outlook…
// Solo miembros (la RLS limita a los partidos visibles); la hora de inicio es de Madrid.
const esc = (t: string) => t.replace(/\\/g, "\\\\").replace(/([;,])/g, "\\$1").replace(/\r\n|\r|\n/g, "\\n");
// Pliegue RFC 5545 simplificado: 70 caracteres por línea (seguro con multibyte), continuación con CRLF + espacio.
const fold = (l: string) => (Array.from(l).length <= 70 ? l : (Array.from(l).join("").match(/[\s\S]{1,70}/gu) ?? [l]).join("\r\n "));
const TZ = [
  "BEGIN:VTIMEZONE", "TZID:Europe/Madrid",
  "BEGIN:DAYLIGHT", "TZOFFSETFROM:+0100", "TZOFFSETTO:+0200", "TZNAME:CEST", "DTSTART:19700329T020000", "RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU", "END:DAYLIGHT",
  "BEGIN:STANDARD", "TZOFFSETFROM:+0200", "TZOFFSETTO:+0100", "TZNAME:CET", "DTSTART:19701025T030000", "RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU", "END:STANDARD",
  "END:VTIMEZONE",
].join("\r\n");
const stamp = (d: Date) => d.toISOString().replace(/[-:]|\.\d{3}/g, "");

export async function GET() {
  const supabase = await createClient();
  const { data: auth } = await supabase.auth.getUser();
  if (!auth.user) return new Response("No autorizado", { status: 401 });
  const { data } = await supabase.from("matches").select(MATCH_COLS).not("kickoff", "is", null).order("played_on");
  const now = stamp(new Date());
  const events = ((data ?? []) as Match[]).map((m) => {
    const [h, mi] = (m.kickoff ?? "00:00").split(":");
    const day = m.played_on.replaceAll("-", "");
    const start = `${day}T${h}${mi}00`;
    // Un partido de fútbol 7 dura ~1 h; fin = inicio + 1 h (sin cruzar medianoche en la práctica).
    const end = `${day}T${String((Number(h) + 1) % 24).padStart(2, "0")}${mi}00`;
    const who = m.is_home ? `FF Videosistemas vs ${m.opponent}` : `${m.opponent} vs FF Videosistemas`;
    return [
      "BEGIN:VEVENT",
      `UID:rajitapp-${m.id}@rajitapp.vercel.app`,
      `DTSTAMP:${now}`,
      `DTSTART;TZID=Europe/Madrid:${start}`,
      `DTEND;TZID=Europe/Madrid:${end}`,
      `SUMMARY:${esc(`${m.jornada ? `J${m.jornada} · ` : ""}${who}`)}`,
      ...(m.venue ? [`LOCATION:${esc(m.venue)}`] : []),
      "END:VEVENT",
    ].map(fold).join("\r\n");
  });
  const body = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//RajitAPP//Calendario//ES", "CALSCALE:GREGORIAN", "X-WR-CALNAME:RajitAPP · Partidos", "X-WR-TIMEZONE:Europe/Madrid", TZ, ...events, "END:VCALENDAR"].join("\r\n");
  return new Response(body, {
    headers: { "Content-Type": "text/calendar; charset=utf-8", "Content-Disposition": 'attachment; filename="rajitapp-partidos.ics"', "Cache-Control": "private, no-store" },
  });
}
