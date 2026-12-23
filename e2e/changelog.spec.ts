import { expect, test } from "@playwright/test";
import { createPlayers, deletePlayers, login, shot } from "./helpers";
import { APP_VERSION } from "../lib/changelog";

const U = "e2e_ha";

test.beforeAll(async () => {
  deletePlayers("e2e\\_h");
  await createPlayers([U]);
});
test.afterAll(() => deletePlayers("e2e\\_h"));

test("enlaces de clasificación y changelog del perfil", async ({ page }) => {
  await login(page, U);
  await page.goto("/clasificacion");
  await expect(page.getByRole("link", { name: /Museo del club/ })).toHaveAttribute("href", "/museo");
  await expect(page.getByRole("link", { name: /Libro de Récords/ })).toHaveAttribute("href", "/records");

  await page.goto("/perfil");
  await expect(page.getByText(`RajitAPP v${APP_VERSION}`)).toBeVisible();
  const btn = page.getByRole("button", { name: "Novedades de la versión" });
  await btn.click();
  const dialog = page.getByRole("dialog");
  await expect(dialog).toBeVisible();
  await expect(dialog).toContainText(`Novedades · v${APP_VERSION}`);
  await shot(page, "changelog-abierto");
  await page.keyboard.press("Escape");
  await expect(dialog).toBeHidden();
});
