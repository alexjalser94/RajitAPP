import { expect, test } from "@playwright/test";
import { createPlayers, deletePlayers, login } from "./helpers";

// Vitrina de trofeos con rarezas y grados (0154-0157). Solo stack LOCAL.
const ME = "e2e_tg_yo";

test.beforeAll(async () => {
  deletePlayers("e2e_tg_");
  await createPlayers([ME]);
});
test.afterAll(() => deletePlayers("e2e_tg_"));

test("bloqueados y secretos sin contador ni barra; pestaña Coleccionistas", async ({ page }) => {
  await login(page, ME);
  await page.goto("/perfil");
  const trofeos = page.getByRole("region", { name: "Trofeos", exact: true });
  await trofeos.getByRole("button", { name: /^No conseguidos/ }).click();
  await trofeos.getByLabel("Filtrar por rareza").selectOption("legendary");
  const cards = trofeos.getByLabel("Páginas de trofeos").getByRole("listitem");
  await expect(cards.first()).toContainText("Legendario");
  await expect(cards.getByRole("progressbar")).toHaveCount(0);
  await expect(cards.filter({ hasText: /faltan|veces/ })).toHaveCount(0);

  await page.goto("/clasificacion?t=coleccion");
  await expect(page.getByRole("list", { name: "Coleccionistas" })).toContainText(`@${ME}`);
});
