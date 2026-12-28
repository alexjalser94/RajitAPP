import { execFileSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";
import { expect, test, type Page } from "@playwright/test";

// Requiere el stack local (docker) y la app en :33033 con NEXT_PUBLIC_SUPABASE_URL/claves LOCALES.
// Datos con prefijo e2e_, borrados al final. Nunca contra el proyecto remoto.
const URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY ?? "";
const PASS = "e2e-Pass-12345";
const USERS = { admin: "e2e_admin", p1: "e2e_p1", p2: "e2e_p2" } as const;
const M1 = "e2e00000-0000-0000-0000-000000000001";
const M2 = "e2e00000-0000-0000-0000-000000000002";

const psql = (sql: string) =>
  execFileSync("docker", ["exec", "-i", "supabase_db_RajitAPP", "psql", "-U", "postgres", "-v", "ON_ERROR_STOP=1", "-At", "-c", sql], { encoding: "utf8" });

const ids: Record<string, string> = {};

async function login(page: Page, username: string) {
  await page.goto("/login");
  await page.fill("#username", username);
  await page.fill("#password", PASS);
  await page.getByRole("button", { name: "Entrar" }).click();
  await page.waitForURL((u) => !u.pathname.startsWith("/login"));
}

test.beforeAll(async () => {
  expect(URL, "solo stack local").toMatch(/^http:\/\/(127\.0\.0\.1|localhost):54321/);
  const sb = createClient(URL, SERVICE, { auth: { persistSession: false } });
  for (const u of Object.values(USERS)) {
    const { data, error } = await sb.auth.admin.createUser({ email: `${u}@rajitapp.vercel.app`, password: PASS, email_confirm: true });
    if (error) throw error;
    ids[u] = data.user.id;
  }
  for (const u of Object.values(USERS)) {
    psql(`insert into public.players (user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
          values ('${ids[u]}', '${u}', '@${u}', '{MC}', 'x/a.png', true, ${u === USERS.admin})`);
  }
  psql(`insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at) values
        ('${M1}', current_date + 5, '20:00', 'e2e_Rival', true, now() + interval '9 days'),
        ('${M2}', current_date + 6, '20:00', 'e2e_Recibo', true, now() + interval '9 days')`);
  psql(`insert into public.ballots (match_id, voter_id) select '${M2}', id from public.players where username = '${USERS.p2}'`);
});

test.afterAll(() => {
  psql(`delete from public.ballots where match_id in ('${M1}', '${M2}');
        delete from public.match_signups where match_id in ('${M1}', '${M2}');
        delete from public.matches where id in ('${M1}', '${M2}');
        delete from public.players where username like 'e2e\\_%';
        delete from auth.users where email like 'e2e\\_%@rajitapp.vercel.app';`);
});

test.describe.configure({ mode: "serial" });

test("a) el admin cancela el partido y ve el estado", async ({ page }) => {
  await login(page, USERS.admin);
  await page.goto(`/admin/partidos/${M1}`);
  page.once("dialog", (d) => d.accept());
  await page.getByRole("button", { name: "Cancelar partido" }).click();
  await expect(page.getByText("Partido cancelado.")).toBeVisible();
  await expect(page.getByRole("button", { name: "Reabrir partido cancelado" })).toBeVisible();
  await page.screenshot({ path: "test-results/a-admin-cancelado.png", fullPage: true });
});

test("b) un miembro ve Cancelado, sin inscripcion/asistencia/votar, y votar da pantalla no encontrada", async ({ page }) => {
  await login(page, USERS.p1);
  await page.goto("/partidos");
  await expect(page.locator("a", { hasText: "e2e_Rival" }).getByText("Cancelado")).toBeVisible();
  await page.screenshot({ path: "test-results/b-partidos.png", fullPage: true });
  await page.goto(`/partidos/${M1}`);
  await expect(page.getByText("Partido cancelado", { exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Apuntarme" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: /Voy/ })).toHaveCount(0);
  await expect(page.getByRole("link", { name: "Votar" })).toHaveCount(0);
  await page.screenshot({ path: "test-results/b-detalle.png", fullPage: true });
  // notFound() con la respuesta ya en streaming: el estado HTTP puede ser 200, se comprueba la pantalla.
  await page.goto(`/partidos/${M1}/votar`);
  await expect(page.getByRole("heading", { name: "Página no encontrada" })).toBeVisible();
});

test("c) el home no lo muestra como proximo", async ({ page }) => {
  await login(page, USERS.p1);
  await page.goto("/");
  await expect(page.getByText("e2e_Rival")).toHaveCount(0);
  await page.screenshot({ path: "test-results/c-home.png", fullPage: true });
});

test("d) el admin reabre y el miembro vuelve a poder inscribirse", async ({ page }) => {
  await login(page, USERS.admin);
  await page.goto(`/admin/partidos/${M1}`);
  await page.getByRole("button", { name: "Reabrir partido cancelado" }).click();
  await expect(page.getByText("Partido reactivado.")).toBeVisible();
  await page.context().clearCookies();
  await login(page, USERS.p1);
  await page.goto(`/partidos/${M1}`);
  await expect(page.getByRole("button", { name: "Apuntarme" })).toBeVisible();
  await expect(page.getByRole("button", { name: /Voy/ })).toBeVisible();
  await page.screenshot({ path: "test-results/d-reabierto.png", fullPage: true });
});

test("e) cancelar con recibos muestra el error de la RPC", async ({ page }) => {
  await login(page, USERS.admin);
  await page.goto(`/admin/partidos/${M2}`);
  page.once("dialog", (d) => d.accept());
  await page.getByRole("button", { name: "Cancelar partido" }).click();
  await expect(page.getByText("No se puede cancelar un partido terminado o con votos emitidos.")).toBeVisible();
  await page.screenshot({ path: "test-results/e-con-recibos.png", fullPage: true });
});

test("f) guardar un partido no borra la asistencia ni el DT de un jugador desactivado", async ({ page }) => {
  psql(`insert into public.players (username, display_name, positions, active, pending) values ('e2e_baja', '@e2e_baja', '{MC}', false, true)`);
  const baja = "(select id from public.players where username = 'e2e_baja')";
  psql(`insert into public.attendance (match_id, player_id, role) values ('${M1}', ${baja}, 'played');
        update public.matches set coach_player_id = ${baja} where id = '${M1}';`);
  await login(page, USERS.admin);
  await page.goto(`/admin/partidos/${M1}`);
  await page.getByRole("button", { name: "Guardar datos" }).click();
  await expect(page.getByText("Guardado.", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Guardar asistencia" }).click();
  await expect(page.getByText("Asistencia guardada.")).toBeVisible();
  expect(psql(`select count(*) from public.attendance a join public.matches m on m.id = a.match_id
               where m.id = '${M1}' and a.player_id = ${baja} and m.coach_player_id = a.player_id`).trim()).toBe("1");
  await expect(page.locator("#add-player option", { hasText: "@e2e_baja" })).toHaveCount(0);
});
