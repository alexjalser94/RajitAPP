"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { CATEGORIES, KINDS, renderInbox } from "@/lib/notifications";

export type InboxRow = {
  id: string; kind: string; match_id: string | null; ref_id: string | null; params: Record<string, unknown>;
  opponent: string | null; jornada: number | null; created_at: string; read_at: string | null;
};

const PAGE = 20;
const rtf = new Intl.RelativeTimeFormat("es", { numeric: "auto" });
function ago(iso: string) {
  const s = (new Date(iso).getTime() - Date.now()) / 1000;
  const a = Math.abs(s);
  return a < 3600 ? rtf.format(Math.round(s / 60), "minute") : a < 86400 ? rtf.format(Math.round(s / 3600), "hour") : rtf.format(Math.round(s / 86400), "day");
}

export function Inbox({ initial, openRef }: { initial: InboxRow[]; openRef: string | null }) {
  const router = useRouter();
  const [rows, setRows] = useState(initial);
  const [unread, setUnread] = useState(false);
  const [cat, setCat] = useState("");
  const [more, setMore] = useState(initial.length === PAGE);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [open, setOpen] = useState<string | null>(openRef);

  const bump = () => window.dispatchEvent(new Event("rajit:notif"));

  async function load(u: boolean, c: string, before: string | null, beforeId: string | null = null) {
    setBusy(true);
    setErr(null);
    const { data, error } = await createClient().rpc("my_inbox", { p_before: before, p_category: c || null, p_unread: u, p_before_id: beforeId });
    setBusy(false);
    if (error) {
      console.error("my_inbox:", error.message);
      return setErr("No se pudieron cargar las notificaciones.");
    }
    const page = (data ?? []) as InboxRow[];
    setRows((r) => (before ? [...r, ...page] : page));
    setMore(page.length === PAGE);
  }

  const filter = (u: boolean, c: string) => {
    setUnread(u);
    setCat(c);
    void load(u, c, null);
  };

  async function markRead(n: InboxRow) {
    if (n.read_at) return;
    const { error } = await createClient().rpc("mark_notification_read", { p_id: n.id });
    if (error) return console.error("mark_notification_read:", error.message);
    setRows((r) => r.map((x) => (x.id === n.id ? { ...x, read_at: new Date().toISOString() } : x)));
    bump();
  }

  async function markAll() {
    const { error } = await createClient().rpc("mark_all_notifications_read");
    if (error) return setErr("No se pudieron marcar como leídas.");
    const now = new Date().toISOString();
    setRows((r) => r.map((x) => ({ ...x, read_at: x.read_at ?? now })));
    bump();
  }

  async function click(n: InboxRow, path: string) {
    await markRead(n);
    if (n.kind === "comunicado") setOpen(open === n.ref_id ? null : n.ref_id);
    else router.push(path);
  }

  return (
    <>
      <div className="flex flex-wrap items-center gap-2">
        {[false, true].map((u) => (
          <button key={String(u)} type="button" aria-pressed={unread === u} onClick={() => filter(u, cat)} className={`btn-ghost min-h-11 ${unread === u ? "border-brand" : ""}`}>
            {u ? "Sin leer" : "Todas"}
          </button>
        ))}
        <button type="button" onClick={markAll} className="btn-ghost ml-auto min-h-11">Marcar todas leídas</button>
      </div>
      <select aria-label="Categoría" value={cat} onChange={(e) => filter(unread, e.target.value)} className="input min-h-11">
        <option value="">Todas las categorías</option>
        {CATEGORIES.map((c) => <option key={c.key} value={c.key}>{c.label}</option>)}
      </select>
      {err && <p role="alert" className="text-sm font-semibold text-danger">{err}</p>}
      {!rows.length ? (
        <p className="card text-muted">No tienes notificaciones.</p>
      ) : (
        <ul className="flex flex-col gap-2">
          {rows.map((n) => {
            const v = renderInbox(n);
            const expanded = n.kind === "comunicado" && open === n.ref_id;
            return (
              <li key={n.id}>
                <button type="button" onClick={() => click(n, v.path)} className={`card flex min-h-11 w-full items-start gap-3 text-left ${n.read_at ? "" : "border-brand"}`}>
                  <span aria-hidden className="text-xl">{v.icon || KINDS[n.kind]?.icon}</span>
                  <span className="min-w-0 flex-1">
                    <span className="block break-words font-semibold">{v.title}</span>
                    <span className={`block break-words text-sm text-muted ${expanded ? "" : "line-clamp-2"}`}>{v.body}</span>
                    <time dateTime={n.created_at} title={new Date(n.created_at).toLocaleString("es-ES")} className="text-xs text-muted">{ago(n.created_at)}</time>
                  </span>
                  {!n.read_at && <span aria-label="Sin leer" className="mt-1.5 size-2.5 shrink-0 rounded-full bg-brand" />}
                </button>
              </li>
            );
          })}
        </ul>
      )}
      {more && (
        <button type="button" disabled={busy} onClick={() => load(unread, cat, rows[rows.length - 1].created_at, rows[rows.length - 1].id)} className="btn-ghost min-h-11 w-full">
          {busy ? "Cargando…" : "Cargar más"}
        </button>
      )}
      <Link href="/perfil/notificaciones" className="btn-ghost min-h-11 w-full text-center">Ajustes de notificaciones</Link>
    </>
  );
}
