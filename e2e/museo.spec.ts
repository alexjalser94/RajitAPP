import { expect, test, type Page } from "@playwright/test";
import { createPlayers, deletePlayers, login, pid, psql, shot } from "./helpers";

// 0100 Museo, 0101 Gala y liquidación de 0102 sobre una temporada pasada e2e (2024/25, 3 partidos en 2025).
// a admin; a..e jugaron. b tiene objetivos sembrados: partidos (cumplido), goles 50 (fallado), uno anulado por el
// admin y el compromiso firmado goles 50 (fallado: -5 €).
const U = (n: string) => `e2e_m${n}`;
const LABEL = "2024/25";
const M = (i: number) => `e2e00000-0000-0000-0000-0000000000e${i}`;
const sid = () => psql(`select id from public.seasons where label = '${LABEL}'`);
let since = "";

function cleanup() {
  const s = sid();
  if (s) {
    psql(`delete from public.gala_votes where season_id = ${s}; delete from public.gala_ballots where season_id = ${s};
          delete from public.museum_moment_ballots where season_id = ${s};
          delete from public.gala_speeches where season_id = ${s}; delete from public.gala_sessions where season_id = ${s};
          delete from public.season_award_results where season_id = ${s}; delete from public.museum_certifications where season_id = ${s};
          delete from public.season_goal_settlements where season_id = ${s}; delete from public.season_goals where season_id = ${s}; delete from public.press_issues where season_id = ${s};
          delete from public.seasons where id = ${s};`);
  }
  psql(`delete from public.matches where opponent like 'e2e\\_Museo%';`);
  deletePlayers("e2e\\_m");
}

test.beforeAll(async () => {
  cleanup();
  since = psql("select since from private.goal_state");
  await createPlayers(["a", "b", "c", "d", "e"].map(U), [U("a")]);
  psql(`update private.goal_state set since = '-infinity';
        insert into public.seasons (label, starts_on, ends_on) values ('${LABEL}', '2024-08-01', '2025-06-30');`);
  for (const i of [1, 2, 3]) {
    psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
            values ('${M(i)}', '2025-03-0${i * 2}', '20:00', 'e2e_Museo ${i}', true, true, 2, 1, now() - interval '1 day');
          insert into public.attendance (match_id, player_id, role)
            select '${M(i)}', id, 'played' from public.players where username like 'e2e\\_m%';
          insert into public.match_reports (match_id, player_id, goals)
            select '${M(i)}', id, case when username = '${U("c")}' then 1 else 0 end from public.players where username like 'e2e\\_m%';
          insert into public.ballots (match_id, voter_id)
            select '${M(i)}', id from public.players where username in ('${U("b")}', '${U("c")}', '${U("d")}');`);
  }
  const s = sid();
  psql(`insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, status, void_reason, assigned_at) values
         (${s}, ${pid(U("b"))}, 1, 'partidos', 'facil', '{"t":1,"cmp":">="}', 'active', null, '2024-09-01'),
         (${s}, ${pid(U("b"))}, 2, 'goles', 'media', '{"t":50,"cmp":">="}', 'active', null, '2024-09-01'),
         (${s}, ${pid(U("b"))}, 3, 'goles', 'dificil', '{"t":1,"cmp":">="}', 'active', 'admin', '2024-09-01'),
         (${s}, ${pid(U("b"))}, 5, 'goles', 'dificil', '{"t":50,"cmp":">="}', 'signed', null, '2024-09-01');`);
});
test.afterAll(() => {
  cleanup();
  if (since) psql(`update private.goal_state set since = '${since}'`);
});
test.describe.configure({ mode: "serial" });

const seasonCard = (page: Page) => page.locator(".card", { hasText: LABEL });

test("a) admin certifica; el miembro ve premios por revelar y la galería", async ({ page }) => {
  await login(page, U("a"));
  await page.goto("/clasificacion");
  await page.getByRole("link", { name: /Museo del club/ }).click();
  await expect(page).toHaveURL(/\/museo$/);
  await expect(seasonCard(page)).toContainText("Sin certificar");
  await seasonCard(page).getByRole("button", { name: "Certificar" }).click();
  await expect(page.getByRole("status").filter({ hasNotText: "✕" })).toContainText("Temporada certificada.");
  await expect(seasonCard(page)).toContainText("Certificada");
  await shot(page, "museo-admin");

  await login(page, U("b"));
  await page.goto("/museo");
  await expect(page.getByRole("heading", { name: "Galería de leyendas" })).toBeVisible();
  await expect(seasonCard(page).getByRole("button")).toHaveCount(0);
  await seasonCard(page).getByRole("link", { name: "Ver" }).click();
  await expect(page.getByRole("heading", { name: `Temporada ${LABEL}` })).toBeVisible();
  await expect(page.getByText("Los ganadores se desvelan en la gala")).toBeVisible();
  await expect(page.getByText("Por revelar").first()).toBeVisible();
  await expect(page.getByTestId("award-bota_oro")).not.toContainText(`@${U("c")}`); // sin ganadores antes de revelar
  await shot(page, "museo-temporada-oculta");
});

test("b) liquidación de objetivos con la temporada certificada", async ({ page }) => {
  await login(page, U("c"));
  await page.goto(`/jugadores/${psql(`select id from public.players where username = '${U("b")}'`)}`);
  const card = page.getByTestId("objetivos-jugador");
  const summary = card.locator("summary", { hasText: LABEL });
  await expect(summary).toContainText("Necesita mejorar");
  await expect(summary).toContainText("1/3");
  await expect(summary).toContainText("-2");
  await summary.click();
  await expect(card).toContainText("Cumplido");
  await expect(card).toContainText("Fallado");
  await expect(card).toContainText("Anulado");
  await expect(card).not.toContainText("decisión del admin"); // el motivo de anulación solo lo ve el dueño
  await shot(page, "objetivos-liquidados");
});

test("c) gala: votar, desierto con < 5 votos, modo presentador y museo publicado", async ({ page }) => {
  const s = sid();
  await login(page, U("a"));
  await page.goto(`/museo/${s}`);
  await page.getByRole("button", { name: "Abrir votación" }).click();
  await expect(page.getByRole("status").filter({ hasNotText: "✕" })).toContainText("Votación abierta 7 días.");

  await login(page, U("b"));
  await page.goto("/museo/gala");
  const card = page.getByTestId("gala-vote-infravalorado");
  const options = await card.locator("option").allTextContents();
  expect(options).not.toContain(`@${U("b")}`); // no puede votarse a sí mismo
  expect(options).toContain(`@${U("c")}`);
  await card.locator("select").selectOption({ label: `@${U("c")}` });
  let dialog = "";
  page.once("dialog", (d) => { dialog = d.message(); void d.accept(); });
  await card.getByRole("button", { name: "Votar" }).click();
  await expect(page.getByTestId("gala-progreso")).toHaveText("1 de 21 guardados");
  expect(dialog).toContain("no se puede cambiar");
  await expect(card).toHaveCount(0); // voto definitivo: el paso no vuelve
  await expect(page.getByTestId("gala-vote-capitan_sin_brazalete")).toBeVisible();
  await page.getByRole("link", { name: "Saltar (abstenerme)" }).click();
  await expect(page.getByTestId("gala-vote-companero_perfecto")).toBeVisible();
  expect((await page.locator("main").innerText()).replace("menos de 5 votos", "")).not.toMatch(/\d+\s+votos?\b/); // sin recuentos
  await shot(page, "gala-votacion");

  // Otros 4 votos a c (5 en total) y fin del plazo.
  psql(`insert into public.gala_ballots (season_id, award_key, voter_id)
          select ${s}, 'infravalorado', id from public.players where username in ('${U("a")}', '${U("c")}', '${U("d")}', '${U("e")}');
        insert into public.gala_votes (season_id, award_key, target_id) select ${s}, 'infravalorado', ${pid(U("c"))} from generate_series(1, 4);
        insert into public.gala_ballots (season_id, award_key, voter_id) values (${s}, 'capitan_sin_brazalete', ${pid(U("d"))});
        insert into public.gala_votes (season_id, award_key, target_id) values (${s}, 'capitan_sin_brazalete', ${pid(U("c"))});
        update public.gala_sessions set votes_open_at = now() - interval '2 hours', votes_close_at = now() - interval '1 minute' where season_id = ${s};`);

  await login(page, U("a"));
  await page.goto(`/museo/${s}`);
  await page.getByRole("button", { name: "Cerrar votación y contar" }).click();
  await expect(page.getByRole("link", { name: "Ir al modo presentador" })).toBeVisible();
  await page.getByRole("link", { name: "Ir al modo presentador" }).click();
  await page.getByRole("button", { name: "Empezar la gala" }).click();
  const envelope = page.getByRole("button", { name: /Abrir el sobre/ });
  await expect(envelope).toBeVisible();
  const first = (await envelope.textContent()) ?? "";
  await envelope.click();
  await expect(page.getByTestId("gala-actual")).toBeVisible();
  await expect(envelope).not.toHaveText(first); // uno a uno
  await shot(page, "gala-presentador");
  page.once("dialog", (d) => void d.accept());
  await page.getByRole("button", { name: "Terminar la gala" }).click();
  await expect(page.getByRole("button", { name: /Abrir el sobre/ })).toHaveCount(0);

  await page.goto("/museo");
  await expect(seasonCard(page)).toContainText("Palmarés publicado");
  await expect(seasonCard(page).getByRole("button", { name: /certificar/i })).toHaveCount(0); // recertificar bloqueado

  await login(page, U("d"));
  await page.goto(`/museo/${s}`);
  await expect(page.getByTestId("award-infravalorado")).toContainText(`@${U("c")}`);
  await expect(page.getByTestId("award-capitan_sin_brazalete")).toContainText("Desierto");
  await expect(page.getByTestId("award-bota_oro")).toContainText(`@${U("c")}`);
  expect((await page.locator("main").innerText()).replace("menos de 5 votos", "")).not.toMatch(/\d+\s+votos?\b/);
  await shot(page, "museo-temporada-publicada");

  // 0152: buscador, rankings y vitrina con premio destacado.
  await page.goto("/museo?q=infravalorado");
  await expect(page.getByTestId("museo-resultados")).toContainText(`@${U("c")}`);
  await expect(page.getByTestId("museo-rankings")).toContainText("Más laureados");
  await login(page, U("c"));
  await page.goto(`/jugadores/${psql(`select id from public.players where username = '${U("c")}'`)}`);
  const vitrina = page.getByTestId("vitrina");
  await vitrina.locator("summary", { hasText: "Fama" }).click();
  await vitrina.getByRole("button", { name: `Destacar Infravalorado ${LABEL}` }).click();
  await expect(page.getByTestId("vitrina-destacado")).toContainText("Infravalorado");
  await shot(page, "vitrina");
});

test("d) momentos: propuesta con autor, moderación, voto definitivo y ganador", async ({ page }) => {
  const s = sid();
  const url = `/museo/${s}/momentos`;
  await login(page, U("b"));
  await page.goto(url);
  const card = page.getByTestId("momento-excusa_ano");
  await card.locator("summary", { hasText: "Proponer" }).click();
  await card.locator("textarea").fill("Se le escapó <b>el autobús</b>");
  await card.getByRole("button", { name: "Enviar propuesta" }).click();
  await expect(card).toContainText("Pendiente de revisión");
  await expect(page.getByTestId("momento-noche_magica")).toContainText("2-1");

  await login(page, U("c"));
  await page.goto(url);
  await expect(card).toContainText("Sin propuestas"); // pendiente: solo autor y admin

  await login(page, U("a"));
  await page.goto(url);
  await card.getByRole("button", { name: `Aprobar la propuesta de @${U("b")}` }).click();
  await expect(card).toContainText("Aprobada");
  await page.getByRole("button", { name: "Abrir votación" }).click();
  await expect(page.getByText("Voto anónimo y definitivo")).toBeVisible();

  await login(page, U("c"));
  await page.goto(url);
  await expect(card).toContainText("Se le escapó <b>el autobús</b>"); // texto literal, sin HTML
  await expect(card).toContainText(`Propuesto por @${U("b")}`);
  await card.getByRole("radio").check();
  page.once("dialog", (d) => void d.accept());
  await card.getByRole("button", { name: "Votar" }).click();
  await expect(card).toContainText("Ya has votado.");
  await expect(card.getByRole("radio")).toHaveCount(0);
  expect((await page.locator("main").innerText()).replace("menos de 5 votos", "")).not.toMatch(/\d+\s+votos?\b/);
  await shot(page, "momentos-votacion");

  psql(`insert into public.museum_moment_votes (season_id, category, moment_id)
          select season_id, category, id from public.museum_moments, generate_series(1, 4) where season_id = ${s} and category = 'excusa_ano';
        update public.museum_moment_polls set votes_close_at = now() - interval '1 minute' where season_id = ${s};`);
  await login(page, U("a"));
  await page.goto(url);
  await page.getByRole("button", { name: "Cerrar votación y contar" }).click();
  await expect(card).toContainText("Ganador");
  await expect(page.getByTestId("momento-milagro")).toContainText("Desierto");
  await shot(page, "momentos-cerrados");
});
