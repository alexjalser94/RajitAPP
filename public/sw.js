// SW mínimo: cache-first SOLO para estáticos inmutables del propio origen.
// Nunca cachea HTML, RSC, Server Actions ni nada de Supabase (otro origen: no se intercepta).
const CACHE = "rajit-static-v2";

self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (e) => {
  e.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url);
  if (
    e.request.method !== "GET" ||
    url.origin !== self.location.origin ||
    !(url.pathname.startsWith("/_next/static/") || url.pathname.startsWith("/icons/"))
  )
    return;
  e.respondWith(
    caches.open(CACHE).then((c) =>
      c.match(e.request).then(
        (hit) =>
          hit ||
          fetch(e.request).then((res) => {
            if (res.ok && res.type === "basic") c.put(e.request, res.clone());
            return res;
          }),
      ),
    ),
  );
});

// --- Web Push (0113) ---
// Misma regla que safePath en lib/notifications.ts (un test comprueba que el regex es identico).
const SAFE_PATH = /^\/[A-Za-z0-9/_?=&-]*$/;
const safePath = (p) => (typeof p === "string" && p.length <= 200 && SAFE_PATH.test(p) && !p.includes("//") ? p : "/notificaciones");

self.addEventListener("push", (e) => {
  e.waitUntil(
    (async () => {
      let m;
      try {
        m = e.data.json();
      } catch {}
      m = m && typeof m === "object" ? m : { title: "RajitAPP", body: "Tienes novedades", path: "/notificaciones" };
      // Siempre se muestra una notificacion visible (Safari revoca el permiso si no).
      await self.registration.showNotification(String(m.title ?? "RajitAPP").slice(0, 80), {
        body: String(m.body ?? "").slice(0, 180),
        icon: "/icons/icon-192.png",
        tag: typeof m.tag === "string" ? m.tag.slice(0, 80) : undefined,
        data: { path: safePath(m.path) },
      });
      (await self.clients.matchAll({ type: "window" })).forEach((c) => c.postMessage({ type: "rajit:notif" }));
    })(),
  );
});

self.addEventListener("notificationclick", (e) => {
  e.notification.close();
  const path = safePath(e.notification.data && e.notification.data.path);
  const url = new URL(path, self.location.origin).href;
  e.waitUntil(
    (async () => {
      const wins = (await self.clients.matchAll({ type: "window", includeUncontrolled: true })).filter((c) => new URL(c.url).origin === self.location.origin);
      if (!wins.length) return void (await self.clients.openWindow(url));
      const c = await wins[0].focus();
      try {
        await c.navigate(url);
      } catch {
        c.postMessage({ type: "rajit:go", path });
      }
    })(),
  );
});

// El SW no tiene la sesion: solo se vuelve a suscribir en local; usePush sincroniza con la BD al abrir la app.
self.addEventListener("pushsubscriptionchange", (e) => {
  const k = new URL(self.location.href).searchParams.get("k");
  const key = k && Uint8Array.from(atob(k.replace(/-/g, "+").replace(/_/g, "/")), (ch) => ch.charCodeAt(0));
  const opts = (e.oldSubscription && e.oldSubscription.options) || (key ? { userVisibleOnly: true, applicationServerKey: key } : null);
  if (opts) e.waitUntil(self.registration.pushManager.subscribe(opts).catch(() => {}));
});
