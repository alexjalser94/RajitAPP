import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  /* config options here */
  // Id de despliegue (SHA del commit en Vercel): el cliente lo compara con /api/version.
  env: { NEXT_PUBLIC_BUILD_ID: process.env.VERCEL_GIT_COMMIT_SHA ?? "dev" },
  cacheComponents: true,
  partialPrefetching: true,
  // Volver a una pantalla vista hace menos de 2 min es inmediato (caché del propio navegador; las acciones que revalidan la vacían).
  experimental: { staleTimes: { dynamic: 120 } },
  async headers() {
    return [{
      source: "/(.*)",
      headers: [
        { key: "X-Frame-Options", value: "DENY" },
        { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
        { key: "X-Content-Type-Options", value: "nosniff" },
        // Solo directivas que no pueden romper recursos (scripts/estilos/medios siguen libres): anti-clickjacking, <base> y formularios.
        { key: "Content-Security-Policy", value: "frame-ancestors 'none'; base-uri 'self'; form-action 'self'; object-src 'none'" },
        { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=()" },
      ],
    }, {
      // SOLO carpetas de imágenes: es caché pública y nunca debe casar con una página (/cartas/valorar lo es; e2e en cartas-v2.spec.ts).
      // Imágenes de public/: sin esto el navegador las revalida una a una en cada pantalla. Si cambia una, renombrarla o esperar un día.
      source: "/:dir(team-crests|trophies|badges|market|cartas/base|cartas/especial)/:file",
      headers: [{ key: "Cache-Control", value: "public, max-age=86400, stale-while-revalidate=604800" }],
    }];
  },
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
