import crestFiles from "@/lib/team-crests.json";

const CRESTS = new Map(
  Object.entries(crestFiles).map(([name, path]) => [normalizeTeamName(name), path]),
);

export function normalizeTeamName(name: string): string {
  return name
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, " ")
    .trim()
    .replace(/\s+/g, " ")
    .replace(/\b([fc])\s+([fc])\b/g, "$1$2");
}

export function teamCrest(name: string): string | null {
  return CRESTS.get(normalizeTeamName(name)) ?? null;
}
