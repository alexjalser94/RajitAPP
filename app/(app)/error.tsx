"use client";

import { useEffect } from "react";

export default function Error({ error, retry }: { error: Error & { digest?: string }; retry: () => void }) {
  useEffect(() => {
    console.error(error);
  }, [error]);

  return (
    <main className="mx-auto flex min-h-[60dvh] max-w-md flex-col justify-center p-4">
      <section className="card text-center" role="alert">
        <h1 className="mb-2 text-xl font-bold">No se ha podido cargar</h1>
        <p className="mb-4 text-sm text-muted">Algo ha fallado al traer los datos. Vuelve a intentarlo en unos segundos.</p>
        <button type="button" onClick={() => retry()} className="btn inline-flex min-h-11 items-center justify-center">Reintentar</button>
      </section>
    </main>
  );
}
