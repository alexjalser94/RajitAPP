import { expect, test } from "@playwright/test";
import { createPlayers, deletePlayers, login } from "./helpers";

// ADN futbolístico (0161/0163). Solo stack LOCAL. Un jugador sin partidos: estado «En evaluación» y catálogo.
const ME = "e2e_adn_yo";

test.beforeAll(async () => {
  deletePlayers("e2e_adn_");
  await createPlayers([ME]);
});
test.afterAll(() => deletePlayers("e2e_adn_"));

test("vestuario enlaza al ADN de la plantilla con el estado propio y el catálogo", async ({ page }) => {
  await login(page, ME);
  await page.goto("/vestuario");
  await page.getByRole("link", { name: "ADN de la plantilla" }).click();
  await expect(page.getByRole("heading", { level: 1, name: "ADN de la plantilla" })).toBeVisible();
  await expect(page.getByTestId("adn-jugador")).toContainText("En evaluación");
  await page.getByText(/^Chapas \(\d+\)$/).click();
  await expect(page.getByText("ADN: El muro")).toBeVisible();
});
