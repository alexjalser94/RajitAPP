import { expect, test, type Page } from "@playwright/test";
import { createPlayers, deletePlayers, login, psql } from "./helpers";

// Cartas v2 (0112). Requiere stack local (docker) y la app con claves LOCALES. Datos con prefijo e2e_cv2, borrados al final.
const P = "e2e_cv2";
const [ADMIN, T, V1, V2, V3, A] = ["adm", "t", "v1", "v2", "v3", "a"].map((n) => `${P}_${n}`);
const DRAFT = "rajit-cards-draft:";
const drafts = (page: Page) => page.evaluate((p) => Object.keys(localStorage).filter((k) => k.startsWith(p)), DRAFT);
const future = () => new Date(Date.now() + 2 * 86_400_000).toISOString().slice(0, 16);

function cleanup() {
  psql(`delete from public.card_campaigns where created_by in (select id from public.players where username like '${P}\\_%');
        delete from public.award_votes where match_id in (select id from public.matches where opponent like 'e2e\\_Cv2 %');
        delete from public.ratings where match_id in (select id from public.matches where opponent like 'e2e\\_Cv2 %');
        delete from public.ballots where match_id in (select id from public.matches where opponent like 'e2e\\_Cv2 %');
        delete from public.matches where opponent like 'e2e\\_Cv2 %';`);
  deletePlayers(`${P}_`);
}

// Puntúa los 6 atributos (50 por defecto) y envía.
async function vote(page: Page) {
  await expect(page.getByTestId("valorar-jugador")).toBeVisible();
  const n = await page.getByRole("button", { name: "Puntuar", exact: true }).count();
  for (let i = 0; i < n; i++) await page.getByRole("button", { name: "Puntuar", exact: true }).nth(i).click();
  await page.getByRole("button", { name: "Guardar y siguiente" }).click();
  await expect(page.getByText("Has valorado a todos")).toBeVisible();
}

test.beforeAll(async () => {
  cleanup();
  await createPlayers([ADMIN, T, V1, V2, V3, A], [ADMIN]);
  // a: 6 partidos con 9 y MVP -> ediciones especiales para «Mostrar en mi perfil».
  for (let i = 0; i < 6; i++) {
    const m = `e2e00000-0000-0000-0000-0000000000d${i}`;
    psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
          values ('${m}', current_date - ${10 - i}, '20:00', 'e2e_Cv2 ${i + 1}', true, true, 1, 0, now() - interval '1 day');
          insert into public.attendance (match_id, player_id, role) values ('${m}', (select id from public.players where username = '${A}'), 'played');
          insert into public.ratings (match_id, target_id, kind, score, badges)
            select '${m}', (select id from public.players where username = '${A}'), 'player', 9, '{killer}' from generate_series(1, 3);
          insert into public.ballots (match_id, voter_id) select '${m}', id from public.players where username in ('${V1}', '${V2}', '${V3}');
          insert into public.award_votes (match_id, award, target_id) values ('${m}', 'mvp', (select id from public.players where username = '${A}'));`);
  }
});

test.afterAll(cleanup);
test.describe.configure({ mode: "serial" });

test("a) admin crea y abre una campaña", async ({ page }) => {
  await login(page, ADMIN);
  await page.goto("/admin/cartas");
  await page.getByLabel("Tipo").selectOption("recalibration");
  await page.getByLabel(/Mínimo de valoraciones/).fill("3");
  await page.getByLabel(`@${T}`, { exact: true }).check();
  await page.getByRole("button", { name: "Crear campaña" }).click();
  const c = page.getByTestId("campana");
  await expect(c).toContainText("Recalibración · Borrador");
  await expect(c).toContainText(`@${T}`);
  await c.getByLabel("Cierre (hora de Madrid)").fill(future());
  await c.getByRole("button", { name: "Abrir campaña" }).click();
  await expect(c).toContainText("Recalibración · Abierta");
});

test("b) valoración con borrador, envío definitivo y sin nº de votos", async ({ page }) => {
  await login(page, V1);
  await page.goto("/cartas/valorar");
  await expect(page.getByTestId("valorar-jugador")).toContainText(`@${T}`);
  await page.getByRole("button", { name: "Puntuar", exact: true }).first().click();
  const keys = await drafts(page);
  expect(keys).toHaveLength(1);
  expect(keys[0]).toContain(`:u:`); // clave con propietario
  await page.reload();
  await expect(page.getByRole("button", { name: "Puntuar", exact: true }).first()).toHaveAttribute("aria-pressed", "true"); // borrador restaurado
  for (let i = 1; i < 6; i++) await page.getByRole("button", { name: "Puntuar", exact: true }).nth(i).click();
  await page.getByRole("button", { name: "Guardar y siguiente" }).click();
  await expect(page.getByText("Has valorado a todos")).toBeVisible();
  expect(await drafts(page)).toHaveLength(0); // el envío borra el borrador
  await expect(page.locator("body")).not.toContainText(/\d+ (votos|valoraciones)|han votado/i);
  await page.reload(); // no hay forma de reenviar
  await expect(page.getByText("Has valorado a todos")).toBeVisible();
  await expect(page.getByRole("button", { name: "Guardar y siguiente" })).toHaveCount(0);
});

test("c) otra cuenta no ve el borrador ajeno y al salir se borran", async ({ page }) => {
  await login(page, V2);
  await page.goto("/cartas/valorar");
  await page.getByRole("button", { name: "Puntuar", exact: true }).first().click();
  const v2Keys = await drafts(page);
  expect(v2Keys).toHaveLength(1);
  await page.goto("/perfil");
  await page.getByRole("button", { name: "Cerrar sesión" }).click();
  await page.waitForURL(/\/login/);
  expect(await drafts(page)).toHaveLength(0);
  // Se reinyecta el borrador de v2 como si no se hubiera limpiado: otra cuenta en el mismo navegador no lo ve.
  await page.evaluate(([k]) => localStorage.setItem(k, '{"RIT":50}'), v2Keys);
  await login(page, V3);
  const res = await page.goto("/cartas/valorar");
  expect(res?.headers()["cache-control"]).toContain("no-store"); // la caché de imágenes de /cartas/* no puede alcanzar a la página
  await expect(page.getByRole("button", { name: "Puntuar", exact: true }).first()).toHaveAttribute("aria-pressed", "false");
  await expect(page.getByTestId("valorar-jugador")).not.toContainText("50");
  await page.goto("/perfil");
  await page.getByRole("button", { name: "Cerrar sesión" }).click();
  await page.waitForURL(/\/login/);
  expect(await drafts(page)).toHaveLength(0);
});

test("d) cierre y publicación con el mínimo cubierto; el jugador ve su carta", async ({ page }) => {
  for (const u of [V2, V3]) {
    await login(page, u);
    await page.goto("/cartas/valorar");
    await vote(page);
  }
  await login(page, ADMIN);
  await page.goto("/admin/cartas");
  page.on("dialog", (d) => d.accept());
  const c = page.getByTestId("campana");
  await c.getByRole("button", { name: "Cerrar campaña" }).click();
  await expect(c).toContainText("Recalibración · Cerrada");
  await expect(c).toContainText("Todos los atributos alcanzan el mínimo.");
  await c.getByRole("button", { name: "Publicar cartas" }).click();
  await expect(page.getByText("Nueva campaña de valoración")).toBeVisible();
  expect(psql(`select count(*) from public.card_initial ci join public.players p on p.id = ci.player_id where p.username = '${T}' and ci.status::text like '%"ok"%'`)).toBe("1");
  await login(page, T);
  const id = psql(`select id from public.players where username = '${T}'`);
  await page.goto(`/jugadores/${id}`);
  await expect(page.getByTestId("carta-jugador").getByTestId("carta")).toHaveAttribute("aria-label", /media \d+/);
});

test("e) «Mostrar en mi perfil» fija la carta visible", async ({ page }) => {
  await login(page, A);
  await page.goto("/perfil/cartas");
  const ed = page.getByTestId("edicion");
  await expect(ed.first()).toBeVisible();
  await ed.getByRole("button", { name: "Mostrar en mi perfil" }).first().click();
  await expect(page.getByTestId("edicion").getByText("★ Visible")).toHaveCount(1);
  await page.reload();
  await expect(page.getByTestId("edicion").getByText("★ Visible")).toHaveCount(1);
  await expect(page.getByRole("button", { name: "Mostrar carta base" })).toBeVisible();
});
