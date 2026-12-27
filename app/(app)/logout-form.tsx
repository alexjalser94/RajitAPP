"use client";

import { clearAllDrafts } from "@/lib/card-drafts";
import { signOut } from "../actions";

// Antes de enviar, rellena el endpoint de este dispositivo para darlo de baja en el servidor (best-effort).
export function LogoutForm({ children, className }: { children: React.ReactNode; className?: string }) {
  async function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    const form = e.currentTarget;
    if (form.dataset.ready) return;
    e.preventDefault();
    try {
      const reg = await navigator.serviceWorker?.getRegistration();
      const sub = await reg?.pushManager?.getSubscription();
      if (sub) {
        (form.elements.namedItem("push_endpoint") as HTMLInputElement).value = sub.endpoint;
        await sub.unsubscribe().catch(() => {});
      }
    } catch (err) {
      console.error("logout push:", err);
    }
    try { clearAllDrafts(localStorage); } catch (err) { console.error("logout borradores:", err); }
    form.dataset.ready = "1";
    form.requestSubmit();
  }
  return (
    <form action={signOut} onSubmit={onSubmit} className={className}>
      <input type="hidden" name="push_endpoint" />
      {children}
    </form>
  );
}
