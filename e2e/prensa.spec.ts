import { execFileSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";
import { expect, test, type Page } from "@playwright/test";

// Requiere el stack local (docker) y la app con claves LOCALES. Datos e2e_p*, borrados al final.
const URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY ?? "";
const PASS = "e2e-Pass-12345";
const U = (n: string) => `e2e_p${n}`;
const MID = "e2e00000-0000-0000-0000-0000000000d1";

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
  // El ejemplar no cuelga del partido (solo sus items): se borra antes de quitar las noticias; el Archivo e2e no tiene items.
  psql(`delete from public.press_issues where id in (select it.issue_id from public.press_issue_items it join public.news n on n.id = it.news_id
                                                         join public.matches m on m.id = n.match_id where m.opponent like 'e2e\\_Prensa%')
          or (backfill and issue_type = 'extra' and published_at = '2000-01-01');
        -- Semanas omitidas que deja cualquier carga anterior: la del partido de prueba ya estaría decidida y no saldría número.
        delete from public.press_issues where issue_type = 'ordinaria' and state = 'omitted';
        delete from public.matches where opponent like 'e2e\\_Prensa%';
        delete from public.players where username like 'e2e\\_p%';
        delete from auth.users where email like 'e2e\\_p%@rajitapp.vercel.app';`);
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
  // Partido cerrado con 4 recibos: cada uno valora a los otros dos; a es MVP por los votos de b y c.
  // Semana anterior a la del primer partido sin cerrar (el seed local tiene uno, fechado según el día y la hora del reset): en la misma semana bloquearía el número. Stack local: partidos de prueba anteriores al corte de misiones (0095) y TTL de prensa (0096) a cero.
  since = psql("select since from private.mission_seed").trim();
  psql(`update private.mission_seed set since = '-infinity'; update public.press_state set last_run = '-infinity', weekly_run = '-infinity', complete_run = '-infinity';`);
  psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
        values ('${MID}', date_trunc('week', least((now() at time zone 'Europe/Madrid')::date,
                  (select min(played_on) from public.matches where published and not cancelled and (not finished or now() < voting_closes_at))))::date - 5, '20:00', 'e2e_Prensa', true, true, 1, 9, now() - interval '1 minute');
        insert into public.attendance (match_id, player_id, role) select '${MID}', id, 'played' from public.players where username like 'e2e\\_p%';
        insert into public.ballots (match_id, voter_id) select '${MID}', id from public.players where username like 'e2e\\_p%';
        insert into public.ratings (match_id, target_id, kind, score)
          select '${MID}', t.id, 'player', case when t.username = '${U("a")}' then 9 else 5 end
            from public.players v join public.players t on t.id <> v.id
           where v.username like 'e2e\\_p%' and t.username like 'e2e\\_p%';
        insert into public.award_votes (match_id, award, target_id) values
          ('${MID}', 'mvp', ${pid("a")}), ('${MID}', 'mvp', ${pid("a")}), ('${MID}', 'mvp', ${pid("b")});`);
});

test.afterAll(() => {
  if (since) psql(`update private.mission_seed set since = '${since}'`);
  cleanup();
});
test.describe.configure({ mode: "serial" });

test("portada, reacción y entrevista del MVP", async ({ page }) => {
  await login(page, U("a"));
  // press_generate usa try-lock: si otra carga está generando, esta lee lo ya generado; reintenta con recarga.
  await expect(async () => {
    psql("update public.press_state set last_run = '-infinity', weekly_run = '-infinity', complete_run = '-infinity'"); // TTL de generación: cada reintento es completo
    await page.goto("/");
    await expect(page.getByTestId("ultima-hora")).toBeVisible({ timeout: 3000 });
    await expect(page.getByTestId("entrevista-pendiente")).toBeVisible({ timeout: 3000 });
  }).toPass({ timeout: 30000 });
  await page.goto("/prensa");
  const card = page.getByTestId("noticia").filter({ hasText: "e2e_Prensa" });
  await expect(card).toContainText(`@${U("a")}, MVP`);
  await card.getByRole("button", { name: "Me parto" }).click();
  await expect(card.getByRole("button", { name: "Me parto" })).toHaveAttribute("aria-pressed", "true");
  const iv = page.getByTestId("entrevista");
  await iv.getByLabel("Tu respuesta").fill("<b>Gracias</b> a la afición");
  await iv.getByRole("button", { name: "Publicar declaración" }).click();
  await expect(page.getByText("Declaración publicada.")).toBeVisible();

  // La portada se muestra completa en /prensa (sin enlace): el detalle se abre por id.
  await page.goto(`/prensa/${psql(`select id from public.news where event_key = 'portada:${MID}'`).trim()}`);
  await expect(page).toHaveURL(/\/prensa\/[0-9a-f-]{36}$/);
  await expect(page.getByText("«<b>Gracias</b> a la afición»")).toBeVisible();
  await expect(page.getByRole("button", { name: "Me parto" })).toContainText("1");

  await login(page, U("b"));
  await page.goto("/prensa");
  await expect(page.getByTestId("entrevista")).toHaveCount(0);
});

test("el ejemplar de la semana: número, portada en la home y sin parcial", async ({ page }) => {
  await login(page, U("c"));
  await page.goto("/");
  const uh = page.getByTestId("ultima-hora");
  await expect(uh).toContainText("El Rajitas · Temp.");
  await expect(uh).toContainText("N.º 001");
  await uh.getByRole("link", { name: /Leer El Rajitas/ }).click();
  await expect(page).toHaveURL(/\/prensa$/);
  const num = page.getByTestId("prensa-numero");
  await expect(num).toContainText("N.º 001");
  await expect(num).not.toContainText("Edición parcial");
  await expect(num).not.toContainText("Archivo");
  await expect(page.getByTestId("prensa-vacia")).toHaveCount(0);
});

test("hemeroteca: ejemplar ordinario, Archivo, filtros y estado vacío", async ({ page }) => {
  // Histórico sin numerar (como el backfill de 0114): extraordinario sin items para no alterar la numeración semanal.
  psql(`insert into public.press_issues (issue_type, state, backfill, published_at) values ('extra', 'published', true, '2000-01-01')`);
  await login(page, U("c"));
  await page.goto("/prensa/hemeroteca");
  const ord = page.getByTestId("ejemplar").filter({ hasText: "N.º 001" });
  await expect(ord).toHaveCount(1);
  await expect(page.getByTestId("ejemplar").filter({ hasText: "Archivo" })).toHaveCount(1);

  await page.getByLabel("Tipo").selectOption("extra");
  await page.getByRole("button", { name: "Filtrar" }).click();
  await expect(page).toHaveURL(/t=extra/);
  await expect(page.getByTestId("ejemplar").filter({ hasText: "N.º 001" })).toHaveCount(0);
  const arch = page.getByTestId("ejemplar").filter({ hasText: "Archivo" });
  await expect(arch).toBeVisible();

  await arch.click();
  await expect(page).toHaveURL(/\/prensa\?n=[0-9a-f-]{36}$/);
  await expect(page.getByTestId("prensa-numero")).toContainText("Archivo");
  await expect(page.getByTestId("prensa-vacia")).toBeVisible(); // sin noticias: estado vacío

  await page.goto("/prensa/hemeroteca?p=9");
  await expect(page.getByText("No hay ejemplares.")).toBeVisible();
  await page.goto("/prensa/hemeroteca");
  await ord.click();
  await expect(page.getByTestId("noticia").filter({ hasText: "e2e_Prensa" })).toBeVisible();
  await page.screenshot({ path: "test-results/prensa-hemeroteca.png", fullPage: true });
});
