import { execFileSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";
import { expect, test, type Page } from "@playwright/test";

// Requiere el stack local (docker) y la app con NEXT_PUBLIC_SUPABASE_URL/claves LOCALES (baseURL de playwright.config.ts).
// Datos con prefijo e2e_, borrados al final. Nunca contra el proyecto remoto.
const URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY ?? "";
const PASS = "e2e-Pass-12345";
const U = (n: string) => `e2e_k${n}`;
const M = (i: number) => `e2e00000-0000-0000-0000-0000000000c${i}`;

const psql = (sql: string) =>
  execFileSync("docker", ["exec", "-i", "supabase_db_RajitAPP", "psql", "-U", "postgres", "-v", "ON_ERROR_STOP=1", "-At", "-c", sql], { encoding: "utf8" });
const pid = (n: string) => `(select id from public.players where username = '${U(n)}')`;

// Las pantallas leen una copia de hasta 3 min (0141): se rehace a mano tras tocar datos.
const refresh = () =>
  psql(`begin;
        select set_config('request.jwt.claims', json_build_object('sub', user_id, 'role', 'authenticated')::text, true) from public.players where username = '${U("a")}';
        update public.records_cache set at = '-infinity' where id = 1;
        select public.records_cache_refresh();
        commit;`);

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
  psql("update public.records_cache set j = '[]', at = '-infinity' where id = 1");
  psql(`delete from public.matches where opponent like 'e2e\\_Records%';
        delete from public.players where username like 'e2e\\_k%';
        delete from auth.users where email like 'e2e\\_k%@rajitapp.vercel.app';`);
}

// Sin partidos terminados en la BD local el libro está vacío (solo se comprueba si no hay otros datos).
const noFinished = () => psql("select count(*) from public.matches where finished").trim() === "0";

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

test("a) estado vacío y navegación desde clasificación", async ({ page }) => {
  await login(page, U("a"));
  await page.goto("/clasificacion");
  await page.getByRole("link", { name: /Libro de Récords/ }).click();
  await expect(page).toHaveURL(/\/records$/);
  await expect(page.getByRole("heading", { name: "Libro de Récords" })).toBeVisible();
  if (noFinished()) await expect(page.getByTestId("records-vacio")).toBeVisible();
});

test("b) dueño único, copropiedad, racha batida y bloque del perfil", async ({ page }) => {
  // 3 partidos terminados: a marca en los 3 (3 goles en el último); a y b dan 2 asistencias en el mismo partido.
  for (let i = 1; i <= 3; i++) {
    psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
            values ('${M(i)}', current_date - ${10 - i}, '20:00', 'e2e_Records ${i}', true, true, 5, 0, now() - interval '1 day');
          insert into public.attendance (match_id, player_id, role) values ('${M(i)}', ${pid("a")}, 'played'), ('${M(i)}', ${pid("b")}, 'played');
          insert into public.match_reports (match_id, player_id, goals, assists) values
            ('${M(i)}', ${pid("a")}, ${i === 3 ? 3 : 1}, ${i === 2 ? 2 : 0}),
            ('${M(i)}', ${pid("b")}, 0, ${i === 2 ? 2 : 0});`);
  }
  await login(page, U("a"));
  refresh();
  await page.goto("/records");
  await expect(page.getByTestId("records-vacio")).toHaveCount(0);
  const goles = page.getByTestId("record-goles_partido");
  await expect(goles).toContainText("3 goles");
  await expect(goles).toContainText(`@${U("a")}`);
  await expect(goles).not.toContainText(`@${U("b")}`);
  const asis = page.getByTestId("record-asistencias_partido");
  await expect(asis).toContainText("Compartido por 2");
  await expect(asis).toContainText(`@${U("a")}`);
  await expect(asis).toContainText(`@${U("b")}`);
  const racha = page.getByTestId("record-racha_goles");
  await expect(racha).toContainText("3 partidos");
  await expect(racha).toContainText("Batido 2 veces");
  await expect(page.getByTestId("record-goles_total")).toContainText("5 goles");
  await page.waitForTimeout(800); // fin de la animación de entrada
  await page.screenshot({ path: "test-results/records-libro.png", fullPage: true });

  await asis.getByRole("link", { name: `@${U("b")}` }).click();
  const card = page.getByTestId("records-jugador");
  await expect(card).toContainText("Más asistencias en un partido");
  await expect(card).not.toContainText("Más goles en un partido");
  await card.getByRole("link", { name: "Ver el Libro de Récords" }).click();
  await expect(page).toHaveURL(/\/records$/);
});
