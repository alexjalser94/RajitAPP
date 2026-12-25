import { execFileSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";
import { expect, test, type Page } from "@playwright/test";

// Requiere el stack local (docker) y la app en :33033 con NEXT_PUBLIC_SUPABASE_URL/claves LOCALES.
// Datos con prefijo e2e_, borrados al final. Nunca contra el proyecto remoto.
const URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY ?? "";
const PASS = "e2e-Pass-12345";
// g tiene valor 7 € (31 partidos sin venir, -3 € cada uno); el resto 100 €.
const NAMES = ["a", "b", "c", "d", "e", "f", "g", "h", "dt", "esp"].map((n) => `e2e_r${n}`);
const U = (n: string) => `e2e_r${n}`;
const M1 = "e2e00000-0000-0000-0000-0000000000a1"; // próximo, abierto
const M2 = "e2e00000-0000-0000-0000-0000000000a2"; // próximo, cancelado
const M3 = "e2e00000-0000-0000-0000-0000000000a3"; // terminado con reto resuelto (a gana a b)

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
  // Los 31 partidos de lastre conceden trofeos: se marcan vistos para que no salga el sobre y se recarga.
  await page.waitForLoadState("networkidle"); // el sobre de trofeos se calcula en cliente tras cargar
  psql("update public.player_trophies set seen = true where player_id in (select id from public.players where username like 'e2e\\_%')");
  await page.reload();
}

async function retar(page: Page, rival: string, modality: string, stake: string) {
  await page.getByText("Retar", { exact: true }).click();
  await page.selectOption("#reto-receiver", { label: `@${U(rival)}` });
  await page.selectOption("#reto-modality", modality);
  await page.selectOption("#reto-stake", stake);
}

function cleanup() {
  psql(`delete from public.challenges where match_id in ('${M1}', '${M2}', '${M3}');
        delete from public.ballots where match_id = '${M3}';
        delete from public.ratings where match_id = '${M3}';
        delete from public.matches where id in ('${M1}', '${M2}', '${M3}') or opponent like 'e2e\\_Lastre%';
        delete from public.players where username like 'e2e\\_r%';
        delete from auth.users where email like 'e2e\\_r%@rajitapp.vercel.app';`);
}

test.beforeAll(async () => {
  expect(URL, "solo stack local").toMatch(/^http:\/\/(127\.0\.0\.1|localhost):54321/);
  cleanup();
  const sb = createClient(URL, SERVICE, { auth: { persistSession: false } });
  const ids: Record<string, string> = {};
  for (const u of NAMES) {
    const { data, error } = await sb.auth.admin.createUser({ email: `${u}@rajitapp.vercel.app`, password: PASS, email_confirm: true });
    if (error) throw error;
    ids[u] = data.user.id;
    psql(`insert into public.players (user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
          values ('${data.user.id}', '${u}', '@${u}', '{MC}', 'x/a.png', true, now() - interval '400 days')`);
  }
  psql(`insert into public.matches (id, played_on, kickoff, opponent, published, cancelled, voting_closes_at) values
          ('${M1}', current_date + 5, '20:00', 'e2e_Retos', true, false, now() + interval '9 days'),
          ('${M2}', current_date + 6, '20:00', 'e2e_Cancelado', true, false, now() + interval '9 days');
        insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
          values ('${M3}', current_date - 3, '20:00', 'e2e_Resuelto', true, true, 1, 0, now() - interval '1 day');
        insert into public.matches (played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
          select current_date - 100 - n, '20:00', 'e2e_Lastre ' || n, true, true, 0, 0, now() - interval '50 days' from generate_series(1, 31) n;
        -- todos menos g juegan los 31 partidos de lastre (g no viene: -3 € cada uno)
        insert into public.attendance (match_id, player_id, role)
          select m.id, p.id, 'played' from public.matches m, public.players p
           where m.opponent like 'e2e\\_Lastre%' and p.username like 'e2e\\_r%' and p.username <> '${U("g")}';
        insert into public.match_signups (match_id, player_id, status, signup_role)
          select '${M1}', p.id, 'approved', case p.username when '${U("dt")}' then 'coach' when '${U("esp")}' then 'spectator' else 'player' end
            from public.players p where p.username like 'e2e\\_r%';
        insert into public.match_signups (match_id, player_id, status, signup_role) values ('${M2}', ${pid("a")}, 'approved', 'player');
        -- cancelado después de la convocatoria (0088 congela la de un cancelado)
        update public.matches set cancelled = true where id = '${M2}';
        insert into public.attendance (match_id, player_id, role) values ('${M3}', ${pid("a")}, 'played'), ('${M3}', ${pid("b")}, 'played');
        insert into public.ballots (match_id, voter_id) values ('${M3}', ${pid("c")}), ('${M3}', ${pid("d")}), ('${M3}', ${pid("e")});
        insert into public.ratings (match_id, target_id, kind, score)
          select '${M3}', ${pid("a")}, 'player', 8 from generate_series(1, 3);
        insert into public.ratings (match_id, target_id, kind, score)
          select '${M3}', ${pid("b")}, 'player', 6 from generate_series(1, 3);
        insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status)
          values ('${M3}', ${pid("a")}, ${pid("b")}, 'paquetes', 5, 'accepted');`);
});

test.afterAll(cleanup);

test.describe.configure({ mode: "serial" });

test("a) A reta a B y B ve el pendiente en el partido y en la home", async ({ page }) => {
  await login(page, U("a"));
  await page.goto(`/partidos/${M1}`);
  await retar(page, "b", "paquetes", "3");
  // 0122: con rival elegido solo salen las modalidades posibles (ambos MC); protagonistas, nunca.
  await expect(page.locator("#reto-modality option[value=pulpo]")).toHaveCount(1);
  for (const k of ["muro", "protagonistas"]) await expect(page.locator(`#reto-modality option[value=${k}]`)).toHaveCount(0);
  await expect(page.locator("#reto-stake option[value='20']")).toHaveCount(1);
  await expect(page.getByTestId("reto-preview")).toContainText("+3");
  await page.screenshot({ path: "test-results/retos-a-formulario.png", fullPage: true });
  await page.getByRole("button", { name: "Enviar reto" }).click();
  // el formulario se oculta al quedar un pendiente (can_challenge = false): el aviso desaparece con él
  await expect(page.getByTestId("reto-pendiente")).toContainText(`Retas a @${U("b")}`);
  await login(page, U("b"));
  await expect(page.getByText(`@${U("a")} te ha retado`)).toBeVisible();
  await page.screenshot({ path: "test-results/retos-a-home.png", fullPage: true });
  await page.goto(`/partidos/${M1}`);
  await expect(page.getByTestId("reto-pendiente")).toContainText(`@${U("a")} te reta`);
  await page.screenshot({ path: "test-results/retos-a-pendiente.png", fullPage: true });
});

test("b) B acepta y ambos ven el reto aceptado", async ({ page }) => {
  await login(page, U("b"));
  await page.goto(`/partidos/${M1}`);
  await page.getByRole("button", { name: "Aceptar" }).click();
  await expect(page.getByTestId("reto-aceptado")).toContainText(`@${U("a")} vs @${U("b")}`);
  await expect(page.getByText("Retar", { exact: true })).toHaveCount(0);
  await page.screenshot({ path: "test-results/retos-b-aceptado.png", fullPage: true });
  await login(page, U("a"));
  await page.goto(`/partidos/${M1}`);
  await expect(page.getByTestId("reto-aceptado")).toContainText("Pendiente de resultado");
  await expect(page.getByTestId("reto-pendiente")).toHaveCount(0);
});

test("c) C reta a D, D rechaza y desaparece", async ({ page }) => {
  await login(page, U("c"));
  await page.goto(`/partidos/${M1}`);
  await retar(page, "d", "killers", "1");
  await page.getByRole("button", { name: "Enviar reto" }).click();
  await expect(page.getByTestId("reto-pendiente")).toBeVisible();
  await login(page, U("d"));
  await page.goto(`/partidos/${M1}`);
  await page.getByRole("button", { name: "Rechazar" }).click();
  await expect(page.getByTestId("reto-pendiente")).toHaveCount(0);
  await page.screenshot({ path: "test-results/retos-c-rechazado.png", fullPage: true });
  await login(page, U("c"));
  await page.goto(`/partidos/${M1}`);
  await expect(page.getByTestId("reto-pendiente")).toHaveCount(0);
});

test("d) E retira un pendiente", async ({ page }) => {
  await login(page, U("e"));
  await page.goto(`/partidos/${M1}`);
  await retar(page, "f", "egos", "5");
  await page.getByRole("button", { name: "Enviar reto" }).click();
  await expect(page.getByTestId("reto-pendiente")).toContainText(`Retas a @${U("f")}`);
  await page.getByRole("button", { name: "Retirar reto" }).click();
  await expect(page.getByTestId("reto-pendiente")).toHaveCount(0);
  await login(page, U("f"));
  await page.goto(`/partidos/${M1}`);
  await expect(page.getByTestId("reto-pendiente")).toHaveCount(0);
});

test("e) DT y espectador no ven el boton Retar", async ({ page }) => {
  for (const u of ["dt", "esp"]) {
    await login(page, U(u));
    await page.goto(`/partidos/${M1}`);
    await expect(page.getByText("Retar", { exact: true })).toHaveCount(0);
  }
  await page.screenshot({ path: "test-results/retos-e-espectador.png", fullPage: true });
});

test("f) partido cancelado sin boton Retar", async ({ page }) => {
  await login(page, U("a"));
  await page.goto(`/partidos/${M2}`);
  await expect(page.getByText("Partido cancelado", { exact: true })).toBeVisible();
  await expect(page.getByText("Retar", { exact: true })).toHaveCount(0);
  await page.screenshot({ path: "test-results/retos-f-cancelado.png", fullPage: true });
});

test("g) /retos muestra el ranking y el perfil el balance", async ({ page }) => {
  await login(page, U("a"));
  await page.goto("/retos");
  const rows = page.getByTestId("ranking-retos").locator("li");
  await expect(rows.first()).toContainText(`@${U("a")}`);
  await expect(rows.first()).toContainText("5");
  await expect(rows.nth(1)).toContainText(`@${U("b")}`);
  await page.screenshot({ path: "test-results/retos-g-ranking.png", fullPage: true });
  await rows.first().getByRole("link").click();
  await expect(page.getByTestId("retos-jugador")).toContainText("1 victorias", { timeout: 20_000 });
  await page.screenshot({ path: "test-results/retos-g-perfil.png", fullPage: true });
  await page.goto("/clasificacion");
  await page.getByRole("link", { name: /Ranking de retos/ }).click();
  await expect(page).toHaveURL(/\/retos$/);
});

test("h) importe mayor al valor muestra el error de la RPC", async ({ page }) => {
  await login(page, U("g"));
  await page.goto(`/partidos/${M1}`);
  await retar(page, "h", "paquetes", "10");
  await page.getByRole("button", { name: "Enviar reto" }).click();
  await expect(page.getByText("Alguno de los dos no tiene valor de mercado suficiente para ese importe.")).toBeVisible();
  await page.screenshot({ path: "test-results/retos-h-importe.png", fullPage: true });
});
