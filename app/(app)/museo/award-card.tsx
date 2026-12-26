import { awardDef, fmtMetric, type AwardItem, type Person } from "@/lib/museum";
import { fmtEur } from "@/lib/market";
import { Avatar } from "../../ui";

function People({ list, urls }: { list: Person[]; urls: Record<string, string> }) {
  return (
    <ul className="flex flex-wrap gap-2">
      {list.map((p) => (
        <li key={p.player_id} className="flex items-center gap-2 text-sm">
          <Avatar url={p.avatar_path ? urls[p.avatar_path] : undefined} name={p.display_name} size={28} />
          {p.display_name}
        </li>
      ))}
    </ul>
  );
}

// Premio del Museo/Gala. Antes de revelarse solo hay nominados (si la votación ya cerró), nunca ganadores.
export function AwardCard({ item, urls, children }: { item: AwardItem; urls: Record<string, string>; children?: React.ReactNode }) {
  const def = awardDef(item.key);
  return (
    <article className="card space-y-2" data-testid={`award-${item.key}`}>
      <div className="flex items-start gap-3">
        <span className="text-2xl" aria-hidden>{def.emoji}</span>
        <span className="min-w-0 flex-1">
          <span className="block font-semibold">{def.label}</span>
          {item.source === "vote" && <span className="block text-xs text-muted">Votado por el vestuario</span>}
        </span>
      </div>
      {item.revealed ? (
        item.deserted ? (
          <p className="text-sm text-muted">Desierto</p>
        ) : (
          <>
            <People list={item.winners ?? []} urls={urls} />
            {item.metric !== undefined && <p className="font-mono text-sm text-accent">{fmtMetric(item.key, item.metric)}</p>}
            {!!item.pay && <p className={`font-mono text-sm ${item.pay > 0 ? "text-success" : "text-danger"}`}>{item.pay > 0 ? "+" : ""}{fmtEur(item.pay)} de valor</p>}
          </>
        )
      ) : (item.nominees?.length ?? 0) >= 2 ? (
        <>
          <p className="text-xs text-muted">Nominados</p>
          <People list={item.nominees ?? []} urls={urls} />
        </>
      ) : (
        <p className="text-sm text-muted">Por revelar</p>
      )}
      {item.revealed && !item.deserted && (
        item.speeches?.length ? (
          <ul className="space-y-1 text-sm">
            {item.speeches.map((s) => (
              <li key={s.player_id} className="whitespace-pre-line"><span className="font-semibold">{s.display_name}:</span> «{s.body}»{s.hidden && <span className="text-xs text-muted"> (oculto)</span>}</li>
            ))}
          </ul>
        ) : (
          <p className="text-xs italic text-muted">Sin declaraciones</p>
        )
      )}
      {children}
    </article>
  );
}

export const avatarPaths = (items: AwardItem[]) =>
  items.flatMap((i) => [...(i.winners ?? []), ...(i.nominees ?? [])].map((p) => p.avatar_path));
