import { expect, test } from "@playwright/test";
import { createPlayers, deletePlayers, login } from "./helpers";

// Trayectoria de XP (0158-0160, 0167). Solo stack LOCAL.
const ME = "e2e_tx_yo";

test.beforeAll(async () => {
  deletePlayers("e2e_tx_");
  await createPlayers([ME]);
});
test.afterAll(() => deletePlayers("e2e_tx_"));

test("perfil enlaza a la trayectoria con historial, clasificaciones y cosméticos", async ({ page }) => {
  await login(page, ME);
  await page.goto("/perfil");
  await page.getByRole("link", { name: "Ver mi trayectoria" }).click();
  await expect(page.getByRole("heading", { level: 1, name: "Mi trayectoria" })).toBeVisible();
  await expect(page.getByTestId("xp-bar").filter({ visible: true })).toContainText("Nivel");
  await page.getByRole("link", { name: "Prestigio", exact: true }).click();
  await expect(page.getByRole("list", { name: "Clasificación Prestigio" })).toContainText(`@${ME}`);
  await expect(page.getByRole("heading", { name: "Colección de cosméticos" })).toBeVisible();
});
