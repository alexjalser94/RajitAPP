import { createClient } from "@supabase/supabase-js";
import { expect, test } from "@playwright/test";
import { PASS, createPlayers, deletePlayers, login, pid, psql } from "./helpers";

// Humómetro (0111). Requiere stack local (docker) y la app con claves LOCALES. Datos con prefijo e2e_hm, borrados al final.
const P = "e2e_hm";
const [A, B, C, V1, V2, V3] = ["a", "b", "c", "v1", "v2", "v3"].map((n) => `${P}_${n}`);
const FUT = "e2e00000-0000-0000-0000-0000000000f1"; // futuro, A y B convocados
const RES = "e2e00000-0000-0000-0000-0000000000f2"; // terminado, votación cerrada con 3 papeletas

function cleanup() {
  psql(`delete from public.award_votes where match_id in (select id from public.matches where opponent like 'e2e\\_Hm %');
        delete from public.ratings where match_id in (select id from public.matches where opponent like 'e2e\\_Hm %');
        delete from public.ballots where match_id in (select id from public.matches where opponent like 'e2e\\_Hm %');
        delete from public.matches where opponent like 'e2e\\_Hm %';`); // cascada: match_expectations, signups, attendance
  deletePlayers(`${P}_`);
}

const mine = () => psql(`select rating || '/' || goals || '/' || assists || '/' || coalesce(mvp::text, 'null') from public.match_expectations where player_id = ${pid(A)} and match_id = '${FUT}'`);
// Llama a la RPC como jugador real (anon key + sesión) para probar los límites que el formulario ya impide.
async function rpcAs(user: string, args: { p_rating: number; p_goals: number; p_assists: number; p_mvp?: boolean }) {
  const sb = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!, { auth: { persistSession: false } });
  const { error } = await sb.auth.signInWithPassword({ email: `${user}@rajitapp.vercel.app`, password: PASS });
  expect(error).toBeNull();
  try {
    return (await sb.rpc("set_my_expectation", { p_match: FUT, ...args })).error;
  } finally {
    await sb.auth.signOut({ scope: "local" }); // global cerraría también la sesión del navegador
  }
}

test.beforeAll(async () => {
  cleanup();
  await createPlayers([A, B, C, V1, V2, V3]);
  psql(`insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at) values
          ('${FUT}', current_date + 3, '20:00', 'e2e_Hm futuro', true, now() + interval '9 days');
        insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
          ('${RES}', current_date - 3, '20:00', 'e2e_Hm resuelto', true, true, 1, 0, now() - interval '1 day');
        insert into public.match_signups (match_id, player_id, status, signup_role)
          select '${FUT}', p.id, 'approved', 'player' from public.players p where p.username in ('${A}', '${B}');
        insert into public.attendance (match_id, player_id, role) select '${RES}', p.id, 'played' from public.players p where p.username in ('${A}', '${B}');
        insert into public.ballots (match_id, voter_id) select '${RES}', p.id from public.players p where p.username in ('${V1}', '${V2}', '${V3}');
        insert into public.ratings (match_id, target_id, kind, score, badges)
          select '${RES}', ${pid(A)}, 'player', 6, '{}' from generate_series(1, 3);
        insert into public.match_expectations (match_id, player_id, rating, goals, assists, mvp) values ('${RES}', ${pid(A)}, 8, 1, 0, true);
        insert into public.award_votes (match_id, target_id, award) select '${RES}', ${pid(A)}, 'mvp' from generate_series(1, 3);`);
});

test.afterAll(cleanup);
test.describe.configure({ mode: "serial" });

test("a) pronóstico en partido futuro: guardar y verlo", async ({ page }) => {
  await login(page, A);
  await page.goto(`/partidos/${FUT}`);
  const h = page.getByTestId("humometro");
  await expect(h).toBeVisible();
  const btn = h.getByRole("button", { name: "Confirmar mi pronóstico" });
  await expect(btn).toBeDisabled(); // sin valores por defecto
  await h.getByLabel(/Nota esperada/).fill("7.5");
  await h.getByLabel("Goles", { exact: true }).fill("3");
  await h.getByLabel("Asistencias", { exact: true }).fill("2");
  await expect(btn).toBeDisabled(); // falta el MVP
  await h.getByRole("button", { name: "Sí", exact: true }).click();
  await expect(btn).toBeEnabled();
  await btn.click();
  await expect(h.getByText("Pronóstico guardado.")).toBeVisible();
  expect(mine()).toBe("7.5/3/2/true");
  await page.reload();
  await expect(page.getByTestId("humometro").getByRole("button", { name: "Actualizar pronóstico" })).toBeVisible();
  await expect(page.getByLabel("Goles", { exact: true })).toHaveValue("3");
  await expect(page.getByLabel(/Nota esperada/)).toHaveValue("7.5");
  await expect(page.getByRole("button", { name: "Sí", exact: true })).toHaveAttribute("aria-pressed", "true");
  // Cliente anterior (sin p_mvp): guarda y conserva lo declarado.
  expect(await rpcAs(A, { p_rating: 7.5, p_goals: 3, p_assists: 2 })).toBeNull();
  expect(mine()).toBe("7.5/3/2/true");
  // Cambiar a «No» y guardar dos veces seguidas sin recargar.
  await page.getByRole("button", { name: "No", exact: true }).click();
  await page.getByRole("button", { name: "Actualizar pronóstico" }).click();
  await expect.poll(mine).toBe("7.5/3/2/false");
  await expect(h.getByText("Pronóstico guardado.")).toBeVisible();
  await page.getByLabel("Goles", { exact: true }).fill("4");
  await page.getByRole("button", { name: "Actualizar pronóstico" }).click();
  await expect.poll(mine).toBe("7.5/4/2/false");
});

test("b) validación: obligatorios y límites no se guardan", async ({ page }) => {
  await login(page, B);
  await page.goto(`/partidos/${FUT}`);
  const h = page.getByTestId("humometro");
  const btn = h.getByRole("button", { name: "Confirmar mi pronóstico" });
  await h.getByLabel("Goles", { exact: true }).fill("1");
  await expect(btn).toBeDisabled(); // falta nota y asistencias
  // Fuera de rango y paso distinto de 0,5: la RPC los rechaza aunque se salte el formulario.
  for (const args of [{ p_rating: 10.5, p_goals: 1, p_assists: 1 }, { p_rating: -2.5, p_goals: 1, p_assists: 1 },
                      { p_rating: 7.3, p_goals: 1, p_assists: 1 }, { p_rating: 7, p_goals: 21, p_assists: 1 },
                      { p_rating: 7, p_goals: 1, p_assists: -1 }]) {
    expect((await rpcAs(B, args))?.message, JSON.stringify(args)).toBeTruthy();
  }
  // Un jugador no convocado tampoco puede.
  expect((await rpcAs(C, { p_rating: 7, p_goals: 1, p_assists: 1 }))?.message).toMatch(/confirmados/);
  expect(psql(`select count(*) from public.match_expectations where match_id = '${FUT}' and player_id <> ${pid(A)}`)).toBe("0");
});

test("c) privacidad: otro jugador no ve la predicción antes de results_visible", async ({ page }) => {
  await login(page, B);
  await page.goto(`/partidos/${FUT}`);
  await expect(page.getByTestId("humometro")).not.toContainText(/Esperaba|7,5|Dijo que/);
  await expect(page.getByLabel("Goles", { exact: true })).toHaveValue(""); // su formulario está vacío, no el de A
  await login(page, C); // no convocado: sin sección
  await page.goto(`/partidos/${FUT}`);
  await expect(page.getByTestId("humometro")).toHaveCount(0);
  await expect(page.locator("body")).not.toContainText("Esperaba 7,5");
});

test("d) tras el kickoff no se puede guardar ni editar", async ({ page }) => {
  psql(`update public.matches set played_on = current_date - 1 where id = '${FUT}'`); // kickoff ya pasado, sin terminar
  try {
    await login(page, A);
    await page.goto(`/partidos/${FUT}`);
    await expect(page.getByTestId("humometro")).toContainText("Pronóstico bloqueado.");
    await expect(page.getByRole("button", { name: /pronóstico/ })).toHaveCount(0);
    const err = await rpcAs(A, { p_rating: 1, p_goals: 0, p_assists: 0 });
    expect(err?.message).toMatch(/se cierra al empezar/);
    expect(mine()).toBe("7.5/4/2/false");
  } finally {
    psql(`update public.matches set played_on = current_date + 3 where id = '${FUT}'`);
  }
});

test("e) votación cerrada con >= 3 valoraciones: resultado y tarjeta del perfil", async ({ page }) => {
  await login(page, B); // otro jugador ve ya el pronóstico y el resultado de A
  await page.goto(`/partidos/${RES}`);
  const h = page.getByTestId("humometro");
  await expect(h).toContainText("Esperaba 8,0 · 1 g · 0 a");
  await expect(h).toContainText("Real 6,0");
  await expect(h).toContainText("¿MVP? Dijo que sí · Fue MVP");
  await expect(h).toContainText(/Diferencia −?-?2,00/);
  const id = psql(`select id from public.players where username = '${A}'`);
  await page.goto(`/jugadores/${id}`);
  const card = page.getByTestId("humometro-jugador");
  await expect(card).toContainText("En evaluación (1 pronóstico)");
  await card.getByText("Historial (1)").click();
  await expect(card).toContainText("esperaba 8,00 · real 6,00");
  // n = 0: la tarjeta no existe.
  await page.goto(`/jugadores/${psql(`select id from public.players where username = '${B}'`)}`);
  await expect(page.getByTestId("humometro-jugador")).toHaveCount(0);
});
