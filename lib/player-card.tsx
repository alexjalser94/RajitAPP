/* eslint-disable @next/next/no-img-element -- fondos WebP estáticos ya optimizados (512x768) y avatares firmados */
import { ATTR_LABELS, cardAttrs, editionBackground, editionInfo, rarityBackground, rarityInfo, type PlayerCard } from "@/lib/cards";

type Props = {
  name: string;
  position?: string | null;
  card: Pick<PlayerCard, "overall" | "rarity" | "gk" | "attrs"> & Partial<Pick<PlayerCard, "estimated" | "provisional" | "form" | "version">>;
  edition?: string;
  small?: boolean;
  /** URL firmada del avatar; sin ella, silueta neutra. */
  photo?: string | null;
  /** Pie de las ediciones históricas, p. ej. «Edición histórica · J4». */
  note?: string;
};

// Carta: fondo WebP por rareza o edición y capas en % de la carta (texto en cqw, escala con el ancho).
export function PlayerCardView({ name, position, card, edition, small, photo, note }: Props) {
  const r = rarityInfo(card.rarity ?? "carton");
  const ov = card.overall ?? "—";
  const ed = edition ? editionInfo(edition) : undefined;
  const est = new Set(card.estimated ?? []);
  const dark = !ed && r.dark;
  const ink = dark
    ? "text-stone-900 [text-shadow:0_0_2px_rgb(255_255_255/0.8)]"
    : "text-white [text-shadow:0_1px_2px_rgb(0_0_0/0.9),0_0_6px_rgb(0_0_0/0.6)]";
  const label = `Carta de ${name}: media ${card.overall ?? "sin datos"}, ${ed ? `edición ${ed.label}` : `rareza ${r.label}`}`;
  return (
    <div
      role="img"
      aria-label={label}
      data-testid="carta"
      data-rarity={r.key}
      className={`relative isolate aspect-[2/3] select-none [container-type:inline-size] ${ink} ${small ? "w-40" : "mx-auto w-64"}`}
    >
      {/* Reserva con la silueta de la carta mientras el fondo no ha cargado: el texto sigue legible. */}
      <span aria-hidden className={`absolute inset-[5%] -z-20 [clip-path:polygon(15%_0,85%_0,100%_10%,100%_90%,85%_100%,15%_100%,0_90%,0_10%)] ${dark ? "bg-stone-300" : "bg-stone-800"}`} />
      <img src={ed ? editionBackground(ed.key) : rarityBackground(r.key)} alt="" width={512} height={768} loading="lazy" decoding="async"
        sizes={small ? "160px" : "256px"} className="absolute inset-0 -z-10 size-full object-contain" data-testid="carta-fondo" />
      <p className="absolute left-[12%] top-[10%] font-mono text-[19cqw] font-extrabold leading-none tracking-[-0.06em]" data-testid="carta-media">{ov}</p>
      {card.provisional && card.overall != null && <span className="absolute left-[12%] top-[6%] text-[3.5cqw] font-bold uppercase">provisional</span>}
      <p className="absolute left-[13%] top-[25%] text-[6cqw] font-bold">{card.gk ? "POR" : (position ?? "—")}</p>
      <img src="/rajit-logo-mono.svg" alt="" width={36} height={36} loading="lazy" decoding="async"
        className={`absolute left-[12%] top-[34%] w-[13%] max-w-[18%] ${dark ? "" : "invert"}`} />
      {/* La columna izquierda (media, «provisional», posición y escudo) llega al ~38 %: la foto empieza después, aunque sea opaca. */}
      <div className="absolute left-[40%] top-[9%] flex h-[49%] w-[50%] items-end justify-center">
        {photo
          ? <img src={photo} alt="" loading="lazy" decoding="async" className="aspect-square w-full object-contain [mask-image:radial-gradient(ellipse_54%_74%_at_50%_40%,#000_72%,transparent_100%)]" />
          : <svg viewBox="0 0 100 100" className="h-4/5 opacity-40" aria-hidden fill="currentColor"><circle cx="50" cy="32" r="20" /><path d="M10 100c0-26 18-42 40-42s40 16 40 42z" /></svg>}
      </div>
      <p className="absolute left-[9%] top-[59.5%] w-[82%] truncate text-center text-[7.8cqw] font-extrabold uppercase tracking-tight [font-stretch:condensed]">{name}</p>
      <ul className="absolute left-[15%] top-[68%] grid w-[70%] grid-cols-2 gap-x-[6cqw] text-[5cqw] leading-tight">
        {cardAttrs(card).map((a) => (
          <li key={a.key} className="flex items-baseline gap-[1.5cqw]" title={ATTR_LABELS[a.key]}>
            <span className="font-mono text-[6.5cqw] font-extrabold">{a.value ?? "—"}</span>
            <span className="font-semibold">{a.key}{est.has(a.key) && <span className="opacity-70">*</span>}</span>
          </li>
        ))}
      </ul>
      {card.form != null && <p className="absolute inset-x-0 top-[85%] text-center text-[4cqw] font-bold uppercase">forma {card.form}</p>}
      <p className="absolute inset-x-0 top-[90.5%] text-center text-[4cqw] font-bold uppercase tracking-wider">{ed ? `${ed.emoji} ${ed.label}` : r.label}</p>
      {note && <p className="absolute inset-x-0 top-[95%] text-center text-[3.2cqw] font-semibold uppercase">{note}</p>}
    </div>
  );
}
