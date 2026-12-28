import { expect, test } from "@playwright/test";
import { createPlayers, deletePlayers, login, pid, psql } from "./helpers";

// Navegar no concede trofeos; los concede /api/cron/progreso y el sobre sale solo (0175). Solo stack LOCAL y app con
// CRON_SECRET en el entorno.
const [ME, ADMIN] = ["e2e_tn_yo", "e2e_tn_admin"];
const M = "e2e00000-0000-0000-0000-0000000000d1";
const nTrofeos = () => psql(`select count(*) from public.player_trophies where player_id = ${pid(ME)}`);

function cleanup() {
  psql("delete from public.matches where opponent = 'e2e_TrofeosNav'");
  deletePlayers("e2e_tn_");
}
test.beforeAll(async () => {
  cleanup();
  await createPlayers([ME, ADMIN], [ADMIN]);
  psql(`insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
          values ('${M}', current_date - 3, '12:00', 'e2e_TrofeosNav', true, true, 5, 0, now() - interval '1 day');
        insert into public.attendance (match_id, player_id, role) values ('${M}', ${pid(ME)}, 'played');
        insert into public.match_reports (match_id, player_id, red_card, red_reason) values ('${M}', ${pid(ME)}, true, 'hablar');`);
});
test.afterAll(cleanup);

test("navegar solo lee; tras el cron aparece el sobre y la vitrina", async ({ page, request }) => {
  test.setTimeout(300_000);
  const rpcs: string[] = [];
  page.on("request", (r) => { if (r.url().includes("/rpc/")) rpcs.push(r.url().split("/rpc/")[1]); });
  await login(page, ME);
  await page.goto("/perfil");
  await expect(page.getByRole("region", { name: "Trofeos", exact: true })).toBeVisible();
  await page.waitForTimeout(4000); // CHECK_DELAY del sobre
  expect(rpcs).toContain("unseen_trophies");
  expect(rpcs).not.toContain("my_trophies");
  expect(nTrofeos()).toBe("0");

  let pending = true;
  for (let i = 0; pending && i < 5; i++) {
    const res = await request.get("/api/cron/progreso", { headers: { authorization: `Bearer ${process.env.CRON_SECRET}` }, timeout: 60_000 });
    expect(res.ok()).toBe(true);
    pending = (await res.json()).pending;
  }
  expect(pending).toBe(false);
  expect(Number(nTrofeos())).toBeGreaterThan(0);

  await page.evaluate(() => sessionStorage.removeItem("trophies-checked-at"));
  await page.goto("/perfil");
  await expect(page.getByRole("dialog")).toBeVisible({ timeout: 10_000 });
  await page.getByRole("button", { name: "Abrir el sobre" }).click();
  await expect(page.getByRole("dialog").getByRole("status")).toBeVisible();
});
