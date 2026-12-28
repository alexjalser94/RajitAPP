import { expect, test } from "@playwright/test";
import { createPlayers, deletePlayers, login, psql, shot } from "./helpers";

// 0102 objetivos de la temporada vigente: 3 partidos futuros para que se materialicen (P >= 3).
const U = (n: string) => `e2e_o${n}`;
const M = (i: number) => `e2e00000-0000-0000-0000-0000000000f${i}`;

function cleanup() {
  psql(`delete from public.matches where opponent like 'e2e\\_Obj%';`);
  deletePlayers("e2e\\_o");
}

test.beforeAll(async () => {
  cleanup();
  await createPlayers(["a", "b"].map(U));
  for (const i of [1, 2, 3])
    psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at)
          values ('${M(i)}', current_date + ${i * 7}, '20:00', 'e2e_Obj ${i}', false, false, now() + interval '60 days')`);
});
test.afterAll(cleanup);
test.describe.configure({ mode: "serial" });

test("a) objetivos propios y compromiso firmado inmutable", async ({ page }) => {
  await login(page, U("a"));
  await page.goto("/perfil");
  await page.getByRole("link", { name: "Mis objetivos de temporada" }).click();
  await expect(page).toHaveURL(/\/perfil\/objetivos$/);
  await expect(page.getByTestId("objetivos").getByTestId("objetivo")).toHaveCount(4);
  const offer = page.getByTestId("objetivos-compromiso");
  await expect(offer).toBeVisible();
  await shot(page, "objetivos-oferta");

  let dialog = "";
  page.once("dialog", (d) => { dialog = d.message(); void d.accept(); });
  await offer.getByRole("button", { name: "Firmar" }).first().click();
  await expect(page.getByTestId("objetivos").getByTestId("objetivo")).toHaveCount(5);
  expect(dialog).toContain("no se puede cambiar");
  await expect(page.getByTestId("objetivos-compromiso")).toHaveCount(0);
  // exact: el constructor v2 (0128) tiene «Confirmar mis cinco objetivos», que contiene «firmar».
  await expect(page.getByRole("button", { name: "Firmar", exact: true })).toHaveCount(0);
  await shot(page, "objetivos-firmado");
});

test("b) otro jugador ve los objetivos en solo lectura", async ({ page }) => {
  await login(page, U("b"));
  await page.goto(`/jugadores/${psql(`select id from public.players where username = '${U("a")}'`)}`);
  const card = page.getByTestId("objetivos-jugador");
  await expect(card.getByTestId("compromiso-publico")).toHaveCount(1);
  await expect(card.getByTestId("objetivo")).toHaveCount(4); // los automáticos; el compromiso va en su línea
  await expect(card).toContainText("Fácil");
  await expect(card.getByRole("button")).toHaveCount(0);
  await expect(card.locator("details")).toHaveCount(0);
  await card.scrollIntoViewIfNeeded();
  await shot(page, "objetivos-perfil-ajeno");
});
