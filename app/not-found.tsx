import Link from "next/link";

export default function NotFound() {
  return (
    <main className="mx-auto flex min-h-[60dvh] max-w-md flex-col justify-center p-4">
      <section className="card text-center">
        <h1 className="mb-2 text-xl font-bold">Página no encontrada</h1>
        <p className="mb-4 text-sm text-muted">
          No hemos encontrado esta página (o aún no está disponible, p. ej. una votación no abierta).
        </p>
        <Link href="/" className="btn inline-flex min-h-11 items-center justify-center">Volver al inicio</Link>
      </section>
    </main>
  );
}
