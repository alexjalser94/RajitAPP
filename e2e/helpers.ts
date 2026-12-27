import { execFileSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";
import { expect, type Page } from "@playwright/test";

// Utilidades de los E2E de la fase C. Solo stack LOCAL (docker); datos con prefijo e2e_.
export const PASS = "e2e-Pass-12345";
const URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY ?? "";

export const psql = (sql: string) =>
  execFileSync("docker", ["exec", "-i", "supabase_db_RajitAPP", "psql", "-U", "postgres", "-v", "ON_ERROR_STOP=1", "-At", "-c", sql], { encoding: "utf8" }).trim();

export const pid = (u: string) => `(select id from public.players where username = '${u}')`;

export async function createPlayers(users: string[], admin: string[] = []) {
  expect(URL, "solo stack local").toMatch(/^http:\/\/(127\.0\.0\.1|localhost):54321/);
  const sb = createClient(URL, SERVICE, { auth: { persistSession: false } });
  for (const u of users) {
    const { data, error } = await sb.auth.admin.createUser({ email: `${u}@rajitapp.vercel.app`, password: PASS, email_confirm: true });
    if (error) throw error;
    psql(`insert into public.players (user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
          values ('${data.user.id}', '${u}', '@${u}', '{MC}', 'x/a.png', true, ${admin.includes(u)}, now() - interval '400 days')`);
  }
}

export function deletePlayers(prefix: string) {
  psql(`delete from public.players where username like '${prefix}%';
        delete from auth.users where email like '${prefix}%@rajitapp.vercel.app';`);
}

export async function login(page: Page, username: string) {
  await page.context().clearCookies();
  await page.goto("/login");
  await page.fill("#username", username);
  await page.fill("#password", PASS);
  await page.getByRole("button", { name: "Entrar" }).click();
  await page.waitForURL((u) => !u.pathname.startsWith("/login"));
  await page.waitForLoadState("networkidle"); // el sobre de trofeos se calcula en cliente tras cargar
  psql("update public.player_trophies set seen = true, seen_grade = 6 where player_id in (select id from public.players where username like 'e2e\\_%')");
  await page.reload();
}

export async function shot(page: Page, name: string) {
  await page.waitForLoadState("networkidle");
  await page.waitForTimeout(800); // fin de la animación de entrada
  await page.screenshot({ path: `test-results/${name}.png`, fullPage: true });
}
