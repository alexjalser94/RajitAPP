import { expect, test } from "@playwright/test";
import { createPlayers, deletePlayers, login, pid, psql } from "./helpers";

// Notificaciones (0113). Requiere stack local (docker) y la app con claves LOCALES. Datos con prefijo e2e_nt, borrados al final.
// El push real no se prueba: solo bandeja, preferencias, panel admin y estado de la tarjeta en un navegador sin permisos.
const P = "e2e_nt";
const [ADMIN, U, B, C] = ["adm", "u", "b", "c"].map((n) => `${P}_${n}`);
const TITLE = "e2e_nt comunicado";
const SECRET = "E2ESECRETTOKEN123";
const rv = (i: number) => `rv${String(i).padStart(2, "0")}`;
let control = "";

function cleanup() {
  psql(`delete from public.notification_announcements where title like 'e2e\\_nt %';`);
  deletePlayers(`${P}_`); // cascada: notifications, push_subscriptions, push_deliveries, notification_prefs
}

test.beforeAll(async () => {
  cleanup();
  control = psql("select paused::text || ',' || admin_only::text from public.push_control");
  psql("update public.push_control set paused = false, admin_only = true");
  await createPlayers([ADMIN, U, B, C], [ADMIN]);
  // U: 5 humómetro (los más nuevos) + 25 retos; los retos 10..24 comparten created_at (empate a caballo de la página 20).
  const base = Date.now() - 3_600_000;
  const at = (min: number) => new Date(base - min * 60_000).toISOString();
  const rows: string[] = [];
  for (let i = 0; i < 5; i++) rows.push(`(${pid(U)}, 'humometro', null, gen_random_uuid(), '{}', '${at(i)}')`);
  for (let i = 0; i < 25; i++)
    rows.push(`(${pid(U)}, 'reto_recibido', null, gen_random_uuid(), '{"rival":"${rv(i)}"}', '${at(10 + Math.min(i, 10))}')`);
  psql(`insert into public.notifications (player_id, kind, match_id, ref_id, params, created_at) values ${rows.join(",")};`);
  // Dispositivo con endpoint reconocible (después de sembrar: así no se encolan envíos).
  psql(`insert into public.push_subscriptions (player_id, endpoint, p256dh, auth, label)
        values (${pid(U)}, 'https://updates.push.services.mozilla.com/wpush/v2/${SECRET}', 'P256${SECRET}', 'AUTH${SECRET}', 'Ordenador · E2E');`);
});

test.afterAll(() => {
  cleanup();
  const [paused, adminOnly] = control.split(",");
  if (paused) psql(`update public.push_control set paused = ${paused === "true"}, admin_only = ${adminOnly === "true"}`);
});
test.describe.configure({ mode: "serial" });

const count = () => Number(psql(`select count(*) from public.notifications where player_id = ${pid(U)}`));
const items = (page: import("@playwright/test").Page) => page.locator("li:has(time)");

test("a) bandeja: carga paginada sin perder filas con empates de created_at", async ({ page }) => {
  await login(page, U);
  await page.goto("/notificaciones");
  await expect(items(page)).toHaveCount(20);
  const total = count();
  while (await page.getByRole("button", { name: "Cargar más" }).isVisible()) {
    const n = await items(page).count();
    await page.getByRole("button", { name: "Cargar más" }).click();
    await expect(items(page)).not.toHaveCount(n);
  }
  await expect(items(page)).toHaveCount(total);
  expect(total).toBeGreaterThanOrEqual(30);
  const text = await page.locator("main").innerText();
  for (let i = 0; i < 25; i++) expect(text, `falta ${rv(i)}`).toContain(`@${rv(i)} te ha retado`);
});

test("a) bandeja: filtro por categoría", async ({ page }) => {
  await login(page, U);
  await page.goto("/notificaciones");
  await page.getByLabel("Categoría").selectOption("retos");
  await expect(items(page)).toHaveCount(20);
  await expect(items(page).filter({ hasText: "Tienes un nuevo reto" })).toHaveCount(20);
  await page.getByRole("button", { name: "Cargar más" }).click();
  await expect(items(page)).toHaveCount(25);
  await page.getByLabel("Categoría").selectOption("humometro");
  await expect(items(page)).toHaveCount(5);
});

test("a) «Marcar todas leídas» baja el contador de la campana", async ({ page }) => {
  await login(page, U);
  await page.goto("/notificaciones");
  const unread = Number(psql(`select count(*) from public.notifications where player_id = ${pid(U)} and read_at is null`));
  await expect(page.getByRole("link", { name: `Notificaciones, ${unread} sin leer` }).first()).toBeVisible();
  await page.getByRole("button", { name: "Marcar todas leídas" }).click();
  await expect(page.getByRole("link", { name: "Notificaciones, 0 sin leer" }).first()).toBeVisible();
  expect(psql(`select count(*) from public.notifications where player_id = ${pid(U)} and read_at is null`)).toBe("0");
});

test("b) preferencias persisten y la pantalla no muestra endpoint ni claves", async ({ page }) => {
  await login(page, U);
  await page.goto("/perfil/notificaciones");
  await page.getByLabel("Retos", { exact: true }).uncheck();
  await expect.poll(() => psql(`select push_off::text from public.notification_prefs where player_id = ${pid(U)}`)).toBe("{retos}");
  await page.getByLabel(/Horario tranquilo/).uncheck();
  await expect.poll(() => psql(`select quiet from public.notification_prefs where player_id = ${pid(U)}`)).toBe("f");
  await page.reload();
  await expect(page.getByLabel("Retos", { exact: true })).not.toBeChecked();
  await expect(page.getByLabel(/Horario tranquilo/)).not.toBeChecked();
  await expect(page.getByLabel("Votaciones y resultados")).toBeChecked();

  // Mis dispositivos: etiqueta sí; endpoint y claves no (ni en el texto ni en el HTML).
  await expect(page.getByText("Ordenador · E2E")).toBeVisible();
  expect(await page.locator("body").innerText()).not.toContain(SECRET);
  expect(await page.content()).not.toContain(SECRET);
});

test("c) admin: estadísticas visibles", async ({ page }) => {
  await login(page, ADMIN);
  await page.goto("/admin/notificaciones");
  for (const k of ["Jugadores", "Dispositivos", "En cola", "Enviados hoy", "Fallidos hoy", "Tope"]) await expect(page.getByText(k, { exact: true })).toBeVisible();
});

test("c) admin: pausa y solo admins", async ({ page }) => {
  await login(page, ADMIN);
  await page.goto("/admin/notificaciones");
  await page.getByRole("button", { name: "Pausar push" }).click();
  await expect(page.getByRole("button", { name: "Reanudar push" })).toBeVisible();
  expect(psql("select paused from public.push_control")).toBe("t");
  await page.getByRole("button", { name: "Reanudar push" }).click();
  await expect(page.getByRole("button", { name: "Pausar push" })).toBeVisible();

  await page.getByRole("button", { name: /Solo admins: sí/ }).click();
  await expect(page.getByRole("button", { name: /Solo admins: no/ })).toBeVisible();
  expect(psql("select admin_only from public.push_control")).toBe("f");
});

test("c) admin: comunicado con vista previa y confirmación", async ({ page }) => {
  await login(page, ADMIN);
  await page.goto("/admin/notificaciones");
  const fill = async () => {
    await page.getByLabel("Destino").selectOption("selection");
    for (const u of [ADMIN, B]) await page.getByLabel(`@${u}`, { exact: true }).check(); // display_name = @usuario
  };
  await page.getByLabel("Título").fill(TITLE);
  await page.getByLabel("Mensaje").fill("Mensaje de prueba e2e");
  await fill();
  await page.getByRole("button", { name: "Vista previa" }).click();
  await expect(page.getByText("Se enviará a 2 jugadores.")).toBeVisible();
  expect(psql(`select count(*) from public.notification_announcements where title = '${TITLE}'`)).toBe("0");

  await fill(); // el formulario no controlado se reinicia tras la acción
  page.once("dialog", (d) => d.accept());
  await page.getByRole("button", { name: "Confirmar envío" }).click();
  await expect(page.getByText("Comunicado enviado a 2 jugadores.")).toBeVisible();
  expect(psql(`select count(*) from public.notifications n join public.players p on p.id = n.player_id
                where n.kind = 'comunicado' and n.params->>'title' = '${TITLE}' and p.username in ('${ADMIN}', '${B}')`)).toBe("2");
  expect(psql(`select count(*) from public.notifications where kind = 'comunicado' and params->>'title' = '${TITLE}'`)).toBe("2");
});

test("c) un jugador no admin no accede al panel", async ({ page }) => {
  await login(page, C);
  await page.goto("/admin/notificaciones"); // notFound() en streaming: el estado HTTP puede ser 200, se comprueba el contenido
  await page.waitForLoadState("networkidle");
  await expect(page.getByRole("button", { name: "Pausar push" })).toHaveCount(0);
  await expect(page.getByText("Estado del push")).toHaveCount(0);
});

test("d) estado de push sin pedir permisos", async ({ page }) => {
  await login(page, U);
  await page.goto("/perfil/notificaciones");
  await expect(page.getByRole("status").filter({ hasText: /no admite notificaciones push|Has bloqueado las notificaciones|desactivadas en este dispositivo|instalar la app/ })).toBeVisible();
  const perm = await page.evaluate(() => Notification.permission); // el navegador headless parte de «denied»; solo importa que no cambie
  await page.goto("/"); // la tarjeta (si se ofrece) no solicita permiso al cargar
  await page.waitForLoadState("networkidle");
  expect(await page.evaluate(() => Notification.permission)).toBe(perm);
});

// CRON_SECRET debe ser el mismo con el que arranca la app. Pasa por la API (safeupdate): detecta UPDATE/DELETE sin WHERE.
test("e) cron: genera la prensa y avisa de El Rajitas; silenciable en ajustes", async ({ page, request }) => {
  const secret = process.env.CRON_SECRET;
  test.skip(!secret, "falta CRON_SECRET");
  const before = psql("select weekly_run from public.press_state");
  const id = psql(`insert into public.press_issues (issue_type, serial, state, published_at) values ('extra', 990120, 'published', now()) returning id`).split("\n")[0];
  try {
    const r = await request.get("/api/cron/notificaciones?dry=1", { headers: { authorization: `Bearer ${secret}` } });
    expect(r.status()).toBe(200);
    expect(psql("select weekly_run from public.press_state")).not.toBe(before); // press_cron llegó a press_weekly
    expect(psql(`select count(*) from public.notifications where kind = 'prensa_edicion' and ref_id = '${id}' and player_id = ${pid(B)}`)).toBe("1");
    await login(page, B);
    await page.goto("/notificaciones");
    await page.getByLabel("Categoría").selectOption("prensa");
    await expect(items(page).filter({ hasText: "El Rajitas ya está en los quioscos" }).first()).toBeVisible();
    await page.goto("/perfil/notificaciones");
    await page.getByLabel("El Rajitas", { exact: true }).uncheck();
    await expect.poll(() => psql(`select push_off::text from public.notification_prefs where player_id = ${pid(B)}`)).toBe("{prensa}");
  } finally {
    psql(`delete from public.notifications where kind = 'prensa_edicion' and ref_id = '${id}'`);
    psql(`delete from public.press_issues where id = '${id}'`);
  }
});
