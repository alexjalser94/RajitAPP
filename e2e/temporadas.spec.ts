import { expect, test } from "@playwright/test";
import { createPlayers, deletePlayers, login, pid, psql, shot } from "./helpers";

// 0098 temporadas (admin) y 0099 RajitAwards del mes. Partidos e2e en marzo de 2019 (temporada más antigua).
const U = (n: string) => `e2e_t${n}`;
const M = (i: number) => `e2e00000-0000-0000-0000-0000000000d${i}`;

function cleanup() {
  psql(`delete from public.ratings where match_id in (select id from public.matches where opponent like 'e2e\\_Mes%');
        delete from public.ballots where match_id in (select id from public.matches where opponent like 'e2e\\_Mes%');
        delete from public.matches where opponent like 'e2e\\_Mes%';
        delete from public.seasons where label in ('2031/32', '2032/33');`);
  deletePlayers("e2e\\_t");
}

test.beforeAll(async () => {
  cleanup();
  await createPlayers(["a", "b", "c", "v1", "v2", "v3"].map(U), [U("a")]);
});
test.afterAll(cleanup);
test.describe.configure({ mode: "serial" });

test("a) admin crea temporada, solape rechazado, sin borrado y aviso de inicio", async ({ page }) => {
  await login(page, U("a"));
  await page.goto("/admin/temporadas");
  await expect(page.getByRole("heading", { name: "Temporadas", level: 1 })).toBeVisible();
  await expect(page.getByText("Cambiar el inicio mueve partidos entre temporadas")).toBeVisible();
  await page.locator("#season-label").fill("2031/32");
  await page.locator("#season-start").fill("2031-08-01");
  await page.locator("#season-end").fill("2032-06-30");
  await page.getByRole("button", { name: "Guardar temporada" }).click();
  await expect(page.getByRole("status").filter({ hasNotText: "✕" })).toContainText("Temporada 2031/32 guardada.");
  await expect(page.locator("li", { hasText: "2031/32" })).toBeVisible();

  await page.locator("#season-label").fill("2032/33");
  await page.locator("#season-start").fill("2032-01-01");
  await page.locator("#season-end").fill("2033-06-30");
  await page.getByRole("button", { name: "Guardar temporada" }).click();
  await expect(page.getByRole("alert").filter({ hasText: "Las fechas se solapan con otra temporada." })).toBeVisible();
  await expect(page.getByRole("button", { name: /Borrar|Eliminar/ })).toHaveCount(0);
  await shot(page, "temporadas-admin");

  await login(page, U("b"));
  await page.goto("/admin/temporadas");
  await expect(page.getByRole("heading", { name: "Temporadas", level: 1 })).toHaveCount(0); // notFound() para no admin
});

test("b) /mes sin datos y con premios automáticos (k >= 3, votación cerrada)", async ({ page }) => {
  await login(page, U("b"));
  await page.goto("/mes/2019-01");
  await expect(page.getByText("RajitAwards")).toBeVisible();
  await expect(page.getByText("Sin partidos")).toBeVisible();
  await shot(page, "mes-vacio");

  // 2 partidos: a nota 8, b 5, c 6; 3 votantes por partido.
  for (const i of [1, 2]) {
    psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
            values ('${M(i)}', '2019-03-0${i * 3}', '20:00', 'e2e_Mes ${i}', true, true, 1, 0, now() - interval '1 day');
          insert into public.attendance (match_id, player_id, role)
            select '${M(i)}', id, 'played' from public.players where username in ('${U("a")}', '${U("b")}', '${U("c")}');
          insert into public.ballots (match_id, voter_id)
            select '${M(i)}', id from public.players where username in ('${U("v1")}', '${U("v2")}', '${U("v3")}');
          insert into public.ratings (match_id, target_id, kind, score)
            select '${M(i)}', t.id, 'player', t.s from (values (${pid(U("a"))}, 8), (${pid(U("b"))}, 5), (${pid(U("c"))}, 6)) t(id, s),
                   generate_series(1, 3);`);
  }
  await page.goto("/mes/2019-03");
  await expect(page.getByText("Definitivo")).toBeVisible();
  const best = page.locator("div", { has: page.getByText(/Jugador del Mes/) }).last();
  await expect(best).toContainText(`@${U("a")}`);
  const worst = page.locator("div", { has: page.getByText(/Paquete del Mes/) }).last();
  await expect(worst).toContainText(`@${U("b")}`);
  await page.waitForTimeout(500);
  await shot(page, "mes-premios");
  await page.goto("/mes");
  await expect(page.getByRole("heading", { name: "Premios del mes", level: 1 })).toBeVisible();
  await expect(page.locator("a[href='/mes/2019-03']")).toBeVisible();
  await page.goto("/");
  await expect(page.getByRole("heading", { name: "Inicio" })).toBeAttached();
});
