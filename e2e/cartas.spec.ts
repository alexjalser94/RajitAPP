import { execFileSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";
import { expect, test, type Page } from "@playwright/test";

// Requiere el stack local (docker) y la app con claves LOCALES. Datos con prefijo e2e_, borrados al final.
const URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY ?? "";
const PASS = "e2e-Pass-12345";
const U = (n: string) => `e2e_k${n}`;
const NAMES = ["a", "b", "g", "v1", "v2", "v3"].map(U);
// a: 6 partidos con 9 y MVP (carta que sube, ediciones MVP/Modo Dios); b: 6 con 5; g: portero con 6.
const SCORES: Record<string, number> = { a: 9, b: 5, g: 6 };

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
  await page.waitForLoadState("networkidle"); // el sobre de trofeos se calcula en cliente tras cargar
  psql("update public.player_trophies set seen = true where player_id in (select id from public.players where username like 'e2e\\_%')");
  await page.reload();
}

function cleanup() {
  psql(`delete from public.award_votes where match_id in (select id from public.matches where opponent like 'e2e\\_Carta%');
        delete from public.ratings where match_id in (select id from public.matches where opponent like 'e2e\\_Carta%');
        delete from public.ballots where match_id in (select id from public.matches where opponent like 'e2e\\_Carta%');
        delete from public.matches where opponent like 'e2e\\_Carta%';
        delete from public.players where username like 'e2e\\_k%';
        delete from auth.users where email like 'e2e\\_k%@rajitapp.vercel.app';`);
}

test.beforeAll(async () => {
  expect(URL, "solo stack local").toMatch(/^http:\/\/(127\.0\.0\.1|localhost):54321/);
  cleanup();
  const sb = createClient(URL, SERVICE, { auth: { persistSession: false } });
  for (const u of NAMES) {
    const { data, error } = await sb.auth.admin.createUser({ email: `${u}@rajitapp.vercel.app`, password: PASS, email_confirm: true });
    if (error) throw error;
    psql(`insert into public.players (user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
          values ('${data.user.id}', '${u}', '@${u}', '{DEL}', 'x/a.png', true, now() - interval '400 days')`);
  }
  for (let i = 0; i < 6; i++) {
    const m = `e2e00000-0000-0000-0000-0000000000c${i}`;
    psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
          values ('${m}', current_date - ${10 - i}, '20:00', 'e2e_Carta ${i + 1}', true, true, 1, 0, now() - interval '1 day');`);
    for (const [k, s] of Object.entries(SCORES)) {
      psql(`insert into public.attendance (match_id, player_id, role, goalkeeper) values ('${m}', (select id from public.players where username = '${U(k)}'), 'played', ${k === "g"});
            insert into public.ratings (match_id, target_id, kind, score, badges)
              select '${m}', (select id from public.players where username = '${U(k)}'), 'player', ${s}, '{${k === "a" ? "killer" : ""}}' from generate_series(1, 3);`);
    }
    psql(`insert into public.ballots (match_id, voter_id) select '${m}', id from public.players where username in ('${U("v1")}', '${U("v2")}', '${U("v3")}');
          insert into public.award_votes (match_id, award, target_id) values ('${m}', 'mvp', (select id from public.players where username = '${U("a")}'));`);
  }
});

test.afterAll(cleanup);
test.describe.configure({ mode: "serial" });

test("a) carta en el perfil del jugador", async ({ page }) => {
  // a muestra una edición: su «Mostrar carta base» no debe salir a quien mira su colección.
  await login(page, U("a"));
  await page.goto("/perfil/cartas");
  await page.getByRole("button", { name: "Mostrar en mi perfil" }).first().click();
  await expect(page.getByRole("button", { name: "Mostrar carta base" })).toBeVisible();
  await login(page, U("v1"));
  await page.goto(`/jugadores/${pid("a")}`);
  const card = page.getByTestId("carta-jugador");
  await expect(card).toContainText("6 partidos válidos");
  const media = Number(await card.getByTestId("carta-media").innerText());
  expect(media).toBeGreaterThan(60);
  await expect(card).toContainText("TIR");
  await expect(card).toContainText("Comparar con mi carta");
  await expect(card.getByTestId("carta")).toHaveAttribute("aria-label", /media \d+/);
  await expect(card.getByTestId("carta-fondo")).toHaveAttribute("src", /\/cartas\/base\/\w+\.webp$/);
  // Colección de otro jugador, en solo lectura.
  await card.getByRole("link", { name: "Ver su colección de cartas" }).click();
  await expect(page.getByTestId("album").getByTestId("edicion").first()).toBeVisible();
  await expect(page.getByRole("button", { name: /Mostrar/ })).toHaveCount(0);
  await page.goto(`/jugadores/${pid("g")}`);
  await expect(page.getByTestId("carta-jugador")).toContainText("PAR");
  await page.screenshot({ path: "test-results/cartas-jugador.png", fullPage: true });
});

test("b) álbum: ediciones, filtro por rareza y siluetas", async ({ page }) => {
  await login(page, U("a"));
  await page.goto("/perfil/cartas");
  const album = page.getByTestId("album");
  await expect(album.getByTestId("edicion").first()).toBeVisible();
  await expect(album).toContainText("TOTW");
  await expect(album).toContainText("Modo Dios");
  await expect(album.getByTestId("silueta").first()).toBeVisible();
  await expect(album).toContainText("próximamente");
  await expect(album.getByTestId("edicion").first().getByTestId("carta-fondo")).toHaveAttribute("src", /\/cartas\/especial\//);
  await expect(album.getByTestId("edicion").first().getByTestId("carta")).toHaveAttribute("aria-label", /edición/);
  await expect(album.getByTestId("silueta").first().locator("img")).toHaveAttribute("src", /\/cartas\/especial\//);
  await page.goto("/perfil/cartas?r=carton");
  await expect(page.getByTestId("album")).toContainText("Aún no hay cartas especiales de esa rareza");
  await page.screenshot({ path: "test-results/cartas-album.png", fullPage: true });
});

test("c) comparador: barras de campo y no mezcla portero", async ({ page }) => {
  await login(page, U("a"));
  await page.goto(`/perfil/cartas?vs=${pid("b")}`);
  await expect(page.getByTestId("comparador-fila")).toHaveCount(6);
  await page.goto(`/perfil/cartas?vs=${pid("g")}`);
  await expect(page.getByTestId("comparador")).toContainText("no se comparan");
});
