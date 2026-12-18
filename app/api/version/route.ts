// Versión desplegada: el cliente la compara con la suya y se recarga si cambió.
// Requiere sesión (proxy.ts); el id es el SHA del commit en Vercel, nada sensible.
export function GET() {
  return Response.json({ id: process.env.VERCEL_GIT_COMMIT_SHA ?? "dev" }, { headers: { "Cache-Control": "no-store" } });
}
