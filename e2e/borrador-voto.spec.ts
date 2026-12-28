import { expect, test, type Page } from "@playwright/test";
import { createPlayers, deletePlayers, login, pid, psql } from "./helpers";

// Borrador de voto cuando el admin cambia la lista de puntuables después de guardarlo.
// Requiere el stack local y la app en :33033 con variables LOCALES.
const M = "e2e00000-0000-0000-0000-0000000000b1";
const U = (s: string) => `e2e_bv_${s}`;

const attend = (u: string) => psql(`insert into public.attendance (match_id, player_id, role) values ('${M}', ${pid(U(u))}, 'played')`);
const unattend = (u: string) => psql(`delete from public.attendance where match_id = '${M}' and player_id = ${pid(U(u))}`);
const dropMatch = () => psql(`delete from public.ballots where match_id = '${M}'; delete from public.matches where id = '${M}';`);

test.beforeAll(async () => {
  dropMatch(); // restos de una pasada interrumpida
  deletePlayers("e2e_bv_");
  await createPlayers(["v", "a", "b", "c"].map(U));
});
test.beforeEach(() => {
  dropMatch();
  psql(`insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at)
        values ('${M}', current_date - 2, '20:00', 'e2e_Borrador', true, now() + interval '9 days')`);
});
test.afterAll(() => {
  dropMatch();
  deletePlayers("e2e_bv_");
});

const errors: string[] = [];
async function open(page: Page, players: string[]) {
  errors.length = 0;
  page.on("pageerror", (e) => errors.push(e.message));
  ["v", ...players].forEach(attend);
  await login(page, U("v"));
  await page.goto(`/partidos/${M}/votar`);
}

async function rate(page: Page, u: string) {
  await page.getByRole("button", { name: `@${U(u)}` }).click();
  await page.getByRole("button", { name: "Guardar valoración" }).click();
}

// Puntúa a todos, da los tres premios y llega a la confirmación; espera a que el borrador esté guardado.
async function toConfirm(page: Page, players: string[], awards: string[]) {
  for (const u of players) await rate(page, u);
  await page.getByRole("button", { name: "Continuar a premios" }).click();
  for (const [i, u] of awards.entries()) await page.getByRole("group").nth(i).getByRole("button", { name: `@${U(u)}` }).click();
  await page.getByRole("button", { name: "Continuar", exact: true }).click();
  await page.getByRole("button", { name: "Continuar", exact: true }).click();
  await expect(page.getByRole("heading", { name: "Confirma tu voto" })).toBeVisible();
  await page.waitForFunction(
    (step) => Object.keys(localStorage).some((k) => k.startsWith("rajit-vote-draft:") && JSON.parse(localStorage[k]).step === step),
    players.length + 2,
  );
}

async function finish(page: Page) {
  await page.getByRole("button", { name: "Continuar", exact: true }).click(); // premios
  await page.getByRole("button", { name: "Continuar", exact: true }).click(); // rival
  await expect(page.getByRole("heading", { name: "Confirma tu voto" })).toBeVisible();
}

for (const [title, added] of [["un jugador", 1], ["dos (jugador y DT)", 2]] as const) {
  test(`se añade ${title}: conserva las notas y pide las que faltan`, async ({ page }) => {
    await open(page, ["a"]);
    await toConfirm(page, ["a"], ["a", "a", "a"]);
    attend("b");
    if (added === 2) psql(`update public.matches set coach_player_id = ${pid(U("c"))} where id = '${M}'`);
    await page.reload();
    // Sin el arreglo: premios o rival con gente sin nota y, al continuar, TypeError en la confirmación.
    await expect(page.getByRole("heading", { name: "¿A quién valoras?" })).toBeVisible();
    await expect(page.getByText(`1 de ${1 + added} valorados`)).toBeVisible();
    await rate(page, "b");
    if (added === 2) await rate(page, "c");
    await page.getByRole("button", { name: "Continuar a premios" }).click(); // los premios siguen elegidos
    await finish(page);
    await expect(page.getByRole("heading", { name: "Confirma tu voto" })).toBeVisible();
    expect(errors).toEqual([]);
  });
}

test("se quita un jugador con premio: conserva el resto, pide el premio y el voto entra", async ({ page }) => {
  await open(page, ["a", "b"]);
  await toConfirm(page, ["a", "b"], ["a", "b", "a"]);
  unattend("b");
  await page.reload();
  await expect(page.getByText("Hemos recuperado tu votación en curso")).toBeVisible();
  await expect(page.getByRole("heading", { name: "Premios del partido" })).toBeVisible();
  await expect(page.getByText("1 de 1 valorados")).toBeVisible();
  await page.getByRole("group").nth(1).getByRole("button", { name: `@${U("a")}` }).click();
  await finish(page);
  await page.getByRole("button", { name: "Confirmar voto" }).click();
  await page.waitForURL(/#informe$/);
  expect(errors).toEqual([]);
});

test("se quita un jugador sin premio: sigue en la confirmación", async ({ page }) => {
  await open(page, ["a", "b"]);
  await toConfirm(page, ["a", "b"], ["a", "a", "a"]);
  unattend("b");
  await page.reload();
  await expect(page.getByRole("heading", { name: "Confirma tu voto" })).toBeVisible();
  await expect(page.getByText("1 de 1 valorados")).toBeVisible();
  expect(errors).toEqual([]);
});
