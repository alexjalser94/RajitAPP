import { execFileSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";
import { expect, test, type Page } from "@playwright/test";

// Requiere el stack local (docker) y la app con NEXT_PUBLIC_SUPABASE_URL/claves LOCALES (baseURL de playwright.config.ts).
// Datos con prefijo e2e_m, borrados al final. Nunca contra el proyecto remoto.
const URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY ?? "";
const PASS = "e2e-Pass-12345";
const U = (n: string) => `e2e_m${n}`;
const M1 = "e2e00000-0000-0000-0000-0000000004a1"; // empieza en 12 h: ventana abierta
const M2 = "e2e00000-0000-0000-0000-0000000004a2"; // terminado, votación cerrada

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
  psql(`delete from public.matches where opponent like 'e2e\\_Misiones%';
        delete from public.players where username like 'e2e\\_m%';
        delete from auth.users where email like 'e2e\\_m%@rajitapp.vercel.app';`);
}

let since = ""; // valor previo de mission_seed.since; vacío = no se leyó, no se restaura

test.beforeAll(async () => {
  expect(URL, "solo stack local").toMatch(/^http:\/\/(127\.0\.0\.1|localhost):54321/);
  cleanup();
  const sb = createClient(URL, SERVICE, { auth: { persistSession: false } });
  for (const u of ["a", "b", "c", "d"].map(U)) {
    const { data, error } = await sb.auth.admin.createUser({ email: `${u}@rajitapp.vercel.app`, password: PASS, email_confirm: true });
    if (error) throw error;
    psql(`insert into public.players (user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
          values ('${data.user.id}', '${u}', '@${u}', '{MC}', 'x/a.png', true, now() - interval '400 days')`);
  }
  // Stack local: partidos de prueba anteriores al corte de misiones (0095) y TTL de prensa (0096) a cero.
  since = psql("select since from private.mission_seed").trim();
  psql(`update private.mission_seed set since = '-infinity'; update public.press_state set last_run = '-infinity';`);
  psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at) values
          ('${M1}', (now() at time zone 'Europe/Madrid' + interval '12 hours')::date,
           (now() at time zone 'Europe/Madrid' + interval '12 hours')::time, 'e2e_Misiones ventana', true, false, now() + interval '5 days');
        insert into public.match_signups (match_id, player_id, status, signup_role) values ('${M1}', ${pid("a")}, 'approved', 'player');
        insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
          values ('${M2}', current_date - 3, '20:00', 'e2e_Misiones hecho', true, true, 2, 0, now() - interval '1 day');
        insert into public.attendance (match_id, player_id, role) values ('${M2}', ${pid("a")}, 'played'), ('${M2}', ${pid("b")}, 'played');
        insert into public.ballots (match_id, voter_id) values ('${M2}', ${pid("b")}), ('${M2}', ${pid("c")}), ('${M2}', ${pid("d")});
        insert into public.ratings (match_id, target_id, kind, score)
          select '${M2}', p, 'player', s from (values (${pid("a")}, 8), (${pid("b")}, 4)) v(p, s), generate_series(1, 3);
        insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, reward, xp) values
          ('${M2}', ${pid("a")}, 'player', 'exhibicion', 'dificil', 5, 50),
          ('${M2}', ${pid("b")}, 'player', 'no_estorbes', 'facil', 1, 10);`);
});

test.afterAll(() => {
  if (since) psql(`update private.mission_seed set since = '${since}'`);
  cleanup();
});
test.describe.configure({ mode: "serial" });

test("a) sobre de la misión: solo la propia y solo si me corresponde", async ({ page }) => {
  await login(page, U("a"));
  await page.goto(`/partidos/${M1}`);
  const sobre = page.getByTestId("mision-sobre");
  await expect(sobre).toBeVisible();
  await expect(page.getByTestId("mision-abierta")).toHaveCount(0);
  await sobre.getByRole("button", { name: /Abrir mi misión/ }).click();
  const name = psql(`select c.name from public.mission_assignments a join public.mission_catalog() c on c.key = a.mission_key
                      where a.match_id = '${M1}' and a.player_id = ${pid("a")}`).trim();
  await expect(page.getByTestId("mision-abierta")).toContainText(name);
  // Recargar no cambia la misión (sin reroll).
  await page.reload();
  await page.getByRole("button", { name: /Abrir mi misión/ }).click();
  await expect(page.getByTestId("mision-abierta")).toContainText(name);

  await login(page, U("b"));
  await page.goto(`/partidos/${M1}`);
  await expect(page.getByText("e2e_Misiones ventana").first()).toBeVisible();
  await expect(page.getByTestId("mision-sobre")).toHaveCount(0);
  expect(psql(`select count(*) from public.mission_assignments where match_id = '${M1}'`).trim()).toBe("1");
});

test("b) expedientes desclasificados, perfil y ranking", async ({ page }) => {
  await login(page, U("c"));
  await page.goto(`/partidos/${M2}`);
  const exp = page.getByTestId("expedientes");
  await expect(exp).toContainText("Exhibición");
  await expect(exp).toContainText("Cumplida · +5 €");
  await expect(exp).toContainText("Fallida · 0 €");

  await login(page, U("a"));
  await page.goto("/clasificacion");
  await page.getByRole("link", { name: /Misiones secretas/ }).click();
  await expect(page).toHaveURL(/\/misiones$/);
  await expect(page.getByTestId("perfil-agente")).toContainText("Agente en prácticas");
  await expect(page.getByTestId("perfil-agente")).toContainText("50 XP");
  await expect(page.getByTestId("ranking-misiones")).toContainText(`@${U("a")}`);
});
