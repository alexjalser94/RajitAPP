import type { ReactNode } from "react";

const PATHS = {
  vote: "M12 2l3 6.5 7 .9-5.2 4.8 1.4 7L12 17.8 5.8 21.2l1.4-7L2 9.4l7-.9z",
  mail: "M4 6h16v12H4zM4 7l8 6 8-6",
  users: "M16 20v-1.5a4 4 0 00-4-4H7a4 4 0 00-4 4V20M9.5 11a3.5 3.5 0 100-7 3.5 3.5 0 000 7zM21 20v-1.5a4 4 0 00-3-3.9M16 4.2a3.5 3.5 0 010 6.6",
  trophy: "M8 21h8M12 17v4M7 4h10v5a5 5 0 01-10 0zM7 6H4v1a3 3 0 003 3M17 6h3v1a3 3 0 01-3 3",
  inbox: "M4 13l2-8h12l2 8M4 13v6h16v-6M4 13h5l1 2h4l1-2h5",
  clock: "M12 7v5l3 2M12 21a9 9 0 100-18 9 9 0 000 18z",
  chat: "M4 5h16v11H9l-5 4zM4 5",
  calendar: "M4 6h16v14H4zM4 10h16M8 3v4M16 3v4",
  list: "M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01",
  check: "M5 12.5l4.5 4.5L19 7.5",
  plus: "M12 5v14M5 12h14",
  chevron: "M6 9l6 6 6-6",
} as const;
export type IconName = keyof typeof PATHS;

export function Icon({ name, className = "size-5" }: { name: IconName; className?: string }) {
  return (
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" className={className}>
      <path d={PATHS[name]} />
    </svg>
  );
}

function Head({ icon, title, desc, badge }: { icon: IconName; title: string; desc?: string; badge?: ReactNode }) {
  return (
    <>
      <span className="grid size-10 shrink-0 place-items-center rounded-full bg-[var(--brand-tint)] text-accent">
        <Icon name={icon} />
      </span>
      <span className="min-w-0 flex-1">
        <span className="font-heading block break-words font-semibold leading-tight">{title}</span>
        {desc && <span className="mt-0.5 block break-words text-xs text-muted">{desc}</span>}
      </span>
      {badge}
    </>
  );
}

/** Tarjeta de sección del admin; con `fold` se pliega con <details> nativo. */
export function Section({ icon, title, desc, badge, fold, open, children }: {
  icon: IconName; title: string; desc?: string; badge?: ReactNode; fold?: boolean; open?: boolean; children: ReactNode;
}) {
  if (fold) {
    return (
      <details className="card fold group" open={open}>
        <summary className="flex min-h-11 items-center gap-3 rounded-lg">
          <Head icon={icon} title={title} desc={desc} badge={badge} />
          <Icon name="chevron" className="fold-chev size-5 shrink-0 text-muted transition-transform" />
        </summary>
        <div className="mt-4 flex flex-col gap-4 border-t border-line pt-4">{children}</div>
      </details>
    );
  }
  return (
    <section className="card">
      <div className="mb-4 flex items-center gap-3"><Head icon={icon} title={title} desc={desc} badge={badge} /></div>
      <div className="flex flex-col gap-4">{children}</div>
    </section>
  );
}

export function Count({ n, tone = "brand" }: { n: number; tone?: "brand" | "danger" }) {
  return (
    <span className={`grid min-h-6 min-w-6 shrink-0 place-items-center rounded-full px-2 text-xs font-bold ${tone === "danger" ? "bg-danger text-white" : "bg-[var(--brand-tint)] text-accent"}`}>{n}</span>
  );
}

export function Avatar({ name }: { name: string }) {
  return (
    <span aria-hidden="true" className="grid size-10 shrink-0 place-items-center rounded-full border border-line bg-sunken text-sm font-bold uppercase text-muted">
      {name.trim().charAt(0)}
    </span>
  );
}
