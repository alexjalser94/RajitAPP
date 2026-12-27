import { execFileSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";
import { expect, test, type Page } from "@playwright/test";

// Requiere el stack local (docker) y la app con NEXT_PUBLIC_SUPABASE_URL/claves LOCALES (baseURL de playwright.config.ts).
// Datos con prefijo e2e_, borrados al final. Nunca contra el proyecto remoto.
const URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY ?? "";
const PASS = "e2e-Pass-12345";
const U = (n: string) => `e2e_q${n}`;
const M = (i: number) => `e2e00000-0000-0000-0000-0000000000d${i}`;

const psql = (sql: string) =>
  execFileSync("docker", ["exec", "-i", "supabase_db_RajitAPP", "psql", "-U", "postgres", "-v", "ON_ERROR_STOP=1", "-At", "-c", sql], { encoding: "utf8" });
const pid = (n: string) => `(select id from public.players where username = '${U(n)}')`;

async function login(page: Page, username: string) {
  await page.context().clearCookies();
  await page.goto("/login");
  await page.fill("#username", username);
  await page.fill("#password", PASS);
  await page.getByRole("button", { name: "Entrar" }).click();
  await page.waitForURL((u) => !u.pathname.startsWith("/login"));
  await page.waitForLoadState("networkidle"); // el sobre de trofeos se calcula en cliente tras cargar
  psql("update public.player_trophies set seen = true where player_id in (select id from public.players where username like 'e2e\\_%')");
  await page.reload();
}

function cleanup() {
  psql(`delete from public.match_assists where match_id in (select id from public.matches where opponent like 'e2e\\_Quimica%');
        delete from public.matches where opponent like 'e2e\\_Quimica%';
        delete from public.players where username like 'e2e\\_q%';
        delete from auth.users where email like 'e2e\\_q%@rajitapp.vercel.app';`);
}

test.beforeAll(async () => {
  expect(URL, "solo stack local").toMatch(/^http:\/\/(127\.0\.0\.1|localhost):54321/);
  cleanup();
  const sb = createClient(URL, SERVICE, { auth: { persistSession: false } });
  for (const u of ["a", "b"].map(U)) {
    const { data, error } = await sb.auth.admin.createUser({ email: `${u}@rajitapp.vercel.app`, password: PASS, email_confirm: true });
    if (error) throw error;
    psql(`insert into public.players (user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
          values ('${data.user.id}', '${u}', '@${u}', '{MC}', 'x/a.png', true, now() - interval '400 days')`);
  }
});

test.afterAll(cleanup);
test.describe.configure({ mode: "serial" });

test("a) navegación y sin datos suficientes", async ({ page }) => {
  await login(page, U("a"));
  await page.goto("/clasificacion");
  await page.getByRole("link", { name: /Vestuario/ }).click();
  await expect(page).toHaveURL(/\/vestuario$/);
  await expect(page.getByRole("heading", { name: "Vestuario" })).toBeVisible();
  await page.goto("/vestuario?vs=" + psql(`select ${pid("b")}`).trim());
  await expect(page.getByTestId("vestuario-resultado")).toContainText("Sin datos suficientes");
});

test("b) 5 partidos juntos: química, mapa y comparador", async ({ page }) => {
  // a y b juegan 5 partidos ganados; b da 3 asistencias a a y a le devuelve 1.
  for (let i = 1; i <= 5; i++) {
    psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
            values ('${M(i)}', current_date - ${10 - i}, '20:00', 'e2e_Quimica ${i}', true, true, 3, 0, now() - interval '1 day');
          insert into public.attendance (match_id, player_id, role) values ('${M(i)}', ${pid("a")}, 'played'), ('${M(i)}', ${pid("b")}, 'played');`);
  }
  psql(`insert into public.match_assists (match_id, assister_id, scorer_id, n, counted) values ('${M(1)}', ${pid("b")}, ${pid("a")}, 3, 3),
          ('${M(2)}', ${pid("a")}, ${pid("b")}, 1, 1)`); // Oliver y Benji exige asistencias en los dos sentidos (0126)
  await login(page, U("a"));
  await page.goto("/jugadores/" + psql(`select ${pid("a")}`).trim());
  const q = page.getByTestId("quimica-jugador");
  await expect(q).toContainText("Socio favorito");
  await expect(q).toContainText(`@${U("b")}`);
  await expect(q).not.toContainText("asistencias");
  await q.getByRole("link", { name: "Ver el mapa del vestuario" }).click();
  await expect(page.getByTestId("vestuario-mapa")).toBeVisible();
  await expect(page.getByTestId("rk-oliver")).toContainText(`@${U("b")}`);
  await page.getByLabel("Jugador B").selectOption({ label: `@${U("b")}` });
  await page.getByRole("button", { name: "Ver", exact: true }).click();
  await expect(page.getByTestId("vestuario-resultado")).toContainText("/100");
});
