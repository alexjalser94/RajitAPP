import { ATTR_LABELS, cardAttrs, editionInfo, rarityInfo, type PlayerCard } from "@/lib/cards";

type Props = {
  name: string;
  position?: string | null;
  card: Pick<PlayerCard, "overall" | "rarity" | "gk" | "attrs"> & Partial<Pick<PlayerCard, "estimated" | "provisional" | "form">>;
  edition?: string;
  small?: boolean;
};

// Carta propia de RajitAPP: acabado por rareza con gradientes CSS, sin imágenes.
export function PlayerCardView({ name, position, card, edition, small }: Props) {
  const r = rarityInfo(card.rarity);
  const ed = edition ? editionInfo(edition) : undefined;
  const est = new Set(card.estimated ?? []);
  return (
    <div
      data-testid="carta"
      data-rarity={card.rarity}
      className={`relative overflow-hidden rounded-2xl border border-black/20 p-3 shadow-md ${r.finish} ${small ? "w-40 text-[11px]" : "mx-auto w-64 text-sm"}`}
    >
      <div className="flex items-start justify-between">
        <div className="leading-none">
          <p className={`font-mono font-extrabold ${small ? "text-2xl" : "text-4xl"}`} data-testid="carta-media">{card.overall}</p>
          <p className="mt-1 font-semibold">{card.gk ? "POR" : (position ?? "—")}</p>
        </div>
        <p className="text-right text-[10px] font-bold uppercase tracking-widest opacity-80">RajitAPP{ed && <><br />{ed.emoji} {ed.label}</>}</p>
      </div>
      <p className={`mt-2 truncate text-center font-extrabold uppercase ${small ? "text-sm" : "text-lg"}`}>{name}</p>
      <ul className="mt-2 grid grid-cols-2 gap-x-3 gap-y-0.5 border-t border-current/30 pt-2">
        {cardAttrs(card).map((a) => (
          <li key={a.key} className="flex justify-between gap-1" title={ATTR_LABELS[a.key]}>
            <span className="font-mono font-bold">{a.value}</span>
            <span>{a.key}{est.has(a.key) && <span className="opacity-60">*</span>}</span>
          </li>
        ))}
      </ul>
      <p className="mt-2 text-center text-[10px] font-bold uppercase tracking-wider">
        {r.label}{card.provisional && " · provisional"}{card.form != null && ` · forma ${card.form}`}
      </p>
    </div>
  );
}
