"use client";

// Demo 100% cliente: fixtures locales, no toca la BD ni requiere login.
import Link from "next/link";
import { useState } from "react";
import { ResultsList, Score, fmtDate, type Result } from "@/lib/matches";
import { VoteFlow, type Badge } from "../(app)/partidos/[id]/votar/vote-flow";
import fx from "./fixtures.json";

const match = { ...fx.match, id: "demo", coach_player_id: null, published: true, voting_closes_at: "" };
const badgeEmoji = Object.fromEntries(fx.badges.map((b) => [b.key, b.emoji]));

export default function DemoPage() {
  const [view, setView] = useState<"match" | "vote" | "done">("match");

  return (
    <main className="flex flex-1 flex-col gap-4 p-4">
      <p role="status" className="alert py-2 pl-3 text-sm font-semibold">
        Modo demo · nada se guarda
      </p>
      {view === "vote" ? (
        <VoteFlow
          matchId="demo"
          opponent={match.opponent}
          players={fx.players.filter((p) => p.id !== fx.me)}
          coach={null}
          badges={fx.badges as Badge[]}
          onSubmit={async () => setView("done")}
        />
      ) : (
        <>
          <section className="card text-center">
            <p className="text-sm text-muted">{fmtDate(match.played_on)}</p>
            <p className="my-1 text-lg font-semibold">vs {match.opponent}</p>
            <Score m={match} />
            {view === "match" ? (
              <button type="button" className="btn mt-3 w-full" onClick={() => setView("vote")}>Votar</button>
            ) : (
              <p className="mt-2 text-sm text-accent">Voto simulado ✓</p>
            )}
          </section>
          <section className="card">
            <h2 className="mb-2 font-semibold">Resultados (ejemplo)</h2>
            <ResultsList res={fx.results as Result[]} badgeEmoji={badgeEmoji} />
          </section>
          <Link href="/login" className="btn-ghost">Volver al login</Link>
        </>
      )}
    </main>
  );
}
