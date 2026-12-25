"use client";

import { useState, useTransition } from "react";
import { respondOffer } from "./actions";

export function OfferButtons({ id }: { id: string }) {
  const [error, setError] = useState<string>();
  const [pending, start] = useTransition();
  const answer = (accept: boolean) => {
    if (!confirm(`¿${accept ? "Aceptar" : "Rechazar"} la oferta? La respuesta es definitiva.`)) return;
    setError(undefined);
    start(async () => {
      const r = await respondOffer(id, accept);
      setError(r?.error);
    });
  };
  return (
    <>
      <div className="flex gap-2">
        <button type="button" className="btn" disabled={pending} onClick={() => answer(true)}>Aceptar</button>
        <button type="button" className="btn" disabled={pending} onClick={() => answer(false)}>Rechazar</button>
      </div>
      {error && <p role="alert" className="text-sm font-semibold text-danger">{error}</p>}
    </>
  );
}
