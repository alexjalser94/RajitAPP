import { execFileSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";
import { expect, test, type Page } from "@playwright/test";

// Requiere el stack local (docker) y la app con NEXT_PUBLIC_SUPABASE_URL/claves LOCALES (baseURL de playwright.config.ts).
// Datos con prefijo e2e_, borrados al final. Nunca contra el proyecto remoto.
const URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY ?? "";
const PASS = "e2e-Pass-12345";
const U = (n: string) => `e2e_f${n}`;
const NAMES = ["a", "b", "c", "d", "v1", "v2", "v3"].map(U);
// Notas por partido (10 partidos cerrados, del más antiguo al más reciente). a sube, b se hunde,
// c solo juega 2 (provisional), d juega los 5 primeros y luego desaparece (oxidado); v1-v3 no juegan (sin datos).
const SCORES: Record<string, (number | null)[]> = {
  a: [6, 6, 6, 7, 8, 9, 10, 10, 9.5, 10],
  b: [8, 7, 6, 4, 3, 2, 2, 2, 2, 2],
  c: [null, null, null, null, null, null, null, null, 7, 7],
  d: [5, 5, 5, 5, 5, null, null, null, null, null],
};

const psql = (sql: string) =>
  execFileSync("docker", ["exec", "-i", "supabase_db_RajitAPP", "psql", "-U", "postgres", "-v", "ON_ERROR_STOP=1", "-At", "-c", sql], { encoding: "utf8" });
const pid = (n: string) => psql(`select id from public.players where username = '${U(n)}'`).trim();

async function login(page: Page, username: string) {
  await page.context().clearCookies();
  await page.goto("/login");
  await page.fill("#username", username);
  await page.fill("#password", PASS);
  await page.getByRole("button", { name: "Entrar" }).click();
  await page.waitForURL((u) => !u.pathname.startsWith("/login"));
  // Los trofeos concedidos abren un sobre: se marcan vistos y se recarga.
  await page.waitForLoadState("networkidle"); // el sobre de trofeos se calcula en cliente tras cargar
  psql("update public.player_trophies set seen = true where player_id in (select id from public.players where username like 'e2e\\_%')");
  await page.reload();
}

function cleanup() {
  psql(`delete from public.ratings where match_id in (select id from public.matches where opponent like 'e2e\\_Forma%');
        delete from public.ballots where match_id in (select id from public.matches where opponent like 'e2e\\_Forma%');
        delete from public.matches where opponent like 'e2e\\_Forma%';
        delete from public.players where username like 'e2e\\_f%';
        delete from auth.users where email like 'e2e\\_f%@rajitapp.vercel.app';`);
}

test.beforeAll(async () => {
  expect(URL, "solo stack local").toMatch(/^http:\/\/(127\.0\.0\.1|localhost):54321/);
  cleanup();
  const sb = createClient(URL, SERVICE, { auth: { persistSession: false } });
  for (const u of NAMES) {
    const { data, error } = await sb.auth.admin.createUser({ email: `${u}@rajitapp.vercel.app`, password: PASS, email_confirm: true });
    if (error) throw error;
    psql(`insert into public.players (user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
          values ('${data.user.id}', '${u}', '@${u}', '{MC}', 'x/a.png', true, now() - interval '400 days')`);
  }
  // 10 partidos terminados, publicados y con votación cerrada (el más reciente = ayer); 3 recibos y 3 notas por jugador.
  for (let i = 0; i < 10; i++) {
    const m = `e2e00000-0000-0000-0000-0000000000b${i}`;
    psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
          values ('${m}', current_date - ${10 - i}, '20:00', 'e2e_Forma ${i + 1}', true, true, 1, 0, now() - interval '1 day');`);
    for (const [k, arr] of Object.entries(SCORES)) {
      const s = arr[i];
      if (s == null) continue;
      psql(`insert into public.attendance (match_id, player_id, role) values ('${m}', (select id from public.players where username = '${U(k)}'), 'played');
            insert into public.ratings (match_id, target_id, kind, score)
              select '${m}', (select id from public.players where username = '${U(k)}'), 'player', ${s} from generate_series(1, 3);`);
    }
    psql(`insert into public.ballots (match_id, voter_id) select '${m}', id from public.players where username in ('${U("v1")}', '${U("v2")}', '${U("v3")}');`);
  }
});

test.afterAll(cleanup);
test.describe.configure({ mode: "serial" });

test("a) termómetro: orden, niveles, provisional, inactivos y sin datos", async ({ page }) => {
  await login(page, U("a"));
  await page.goto("/clasificacion?t=forma");
  const rows = page.getByTestId("forma-row");
  const text = await rows.allInnerTexts();
  const at = (n: string) => text.findIndex((t) => t.includes(`@${U(n)}`));
  expect(at("a")).toBeGreaterThanOrEqual(0);
  expect(at("a")).toBeLessThan(at("b"));
  expect(text[at("a")]).toMatch(/Enchufado|Modo Dios|Balón de Oro/);
  expect(text[at("b")]).toMatch(/Empieza a preocupar|En crisis/);
  expect(text[at("b")]).toMatch(/▼/);
  expect(text[at("c")]).toContain("Provisional");
  const sd = page.locator("section", { has: page.getByRole("heading", { name: "Sin datos" }) });
  await expect(sd).toContainText(`@${U("v1")}`);
  const ox = page.locator("section", { has: page.getByRole("heading", { name: "Inactivos" }) });
  await expect(ox).toContainText(`@${U("d")}`);
  await expect(ox).toContainText("Oxidado");
  await expect(ox).toContainText("Empieza a preocupar");
  const rk = page.getByTestId("forma-rankings");
  await expect(rk).toContainText("Los más calientes");
  await expect(rk).toContainText("Titanic");
  await expect(rk).not.toContainText(`@${U("d")}`);
  await page.screenshot({ path: "test-results/forma-termometro.png", fullPage: true });
  await page.getByRole("link", { name: "Sin provisionales" }).click();
  await expect(page.getByRole("link", { name: "Sin provisionales" })).toHaveAttribute("aria-pressed", "true");
  await expect(rows.filter({ hasText: `@${U("a")}` })).toHaveCount(1);
  await expect(rows.filter({ hasText: `@${U("c")}` })).toHaveCount(0);
  await page.getByRole("link", { name: "DEL", exact: true }).click();
  await expect(rows.filter({ hasText: `@${U("a")}` })).toHaveCount(0);
});

test("b) perfil: bloque con nivel, habitual, rachas y gráfica; provisional; oxidado", async ({ page }) => {
  await login(page, U("v1"));
  await page.goto(`/jugadores/${pid("a")}`);
  const card = page.getByTestId("forma-jugador");
  await expect(card).toContainText("Últimas notas");
  await expect(card).toContainText("Frente a su nivel habitual");
  await expect(card).toContainText("En llamas");
  await card.getByTestId("forma-rachas").getByText(/Ver todas/).click();
  await expect(card.getByTestId("forma-rachas")).toContainText("Siempre en verde");
  await expect(card).toContainText("Mejor forma");
  await expect(card.getByTestId("forma-grafica")).toBeVisible();
  await page.screenshot({ path: "test-results/forma-perfil.png", fullPage: true });
  await page.goto(`/jugadores/${pid("c")}`);
  await expect(page.getByTestId("forma-jugador")).toContainText("Provisional: 2 de 5 partidos con nota");
  await expect(page.getByTestId("forma-desglose")).toContainText("Recuperando rodaje");
  await page.goto(`/jugadores/${pid("d")}`);
  await expect(page.getByTestId("forma-desglose")).toContainText("Oxidado · 5 sin jugar");
});

test("c) home: tu forma o sin datos", async ({ page }) => {
  await login(page, U("a"));
  await expect(page.getByTestId("forma-home")).toContainText(/Enchufado|Modo Dios|Balón de Oro/);
  await page.screenshot({ path: "test-results/forma-home.png", fullPage: true });
  await login(page, U("v1"));
  await expect(page.getByTestId("forma-home")).toContainText("Sin datos");
});
