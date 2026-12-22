import { defineConfig } from "@playwright/test";

// E2E contra el stack LOCAL de Supabase (ver e2e/cancelado.spec.ts). La app se levanta a mano con las variables locales.
export default defineConfig({
  testDir: "e2e",
  workers: 1,
  timeout: 60_000,
  use: { baseURL: process.env.E2E_BASE_URL ?? "http://localhost:33033", locale: "es-ES", viewport: { width: 390, height: 844 } },
  reporter: "list",
});
