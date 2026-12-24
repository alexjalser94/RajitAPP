// Detección de entorno para instalar la PWA. Módulo puro (sin DOM): testeable con node --test.

export type InstallEnv = {
  os: "ios" | "android" | "other";
  browser: "safari" | "chrome" | "firefox" | "edge" | "samsung" | "opera" | "inapp" | "other";
  inApp: string | null;
};

const INAPP: [string, RegExp][] = [
  ["Facebook", /FBAN|FBAV|FB_IAB|FBIOS/],
  ["Instagram", /Instagram/],
  ["Line", /\bLine\//],
  ["Snapchat", /Snapchat/],
  ["TikTok", /TikTok|musical_ly|BytedanceWebview|trill/i],
  ["X", /Twitter/],
  ["LinkedIn", /LinkedInApp/],
  ["Telegram", /Telegram/],
  ["WhatsApp", /WhatsApp/],
];

export function detectInstallEnv(ua: string, opts: { maxTouchPoints?: number } = {}): InstallEnv {
  const ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && (opts.maxTouchPoints ?? 0) > 1);
  const android = !ios && /Android/.test(ua);
  const os = ios ? "ios" : android ? "android" : "other";
  if (os === "other") return { os, browser: "other", inApp: null };

  let inApp = INAPP.find(([, re]) => re.test(ua))?.[0] ?? null;
  // WebView de Android ("; wv)") o iOS sin "Safari/" en la UA (WKWebView de una app).
  // ponytail: las apps de iOS que no dicen su nombre salen como "Navegador de una app".
  if (!inApp && ((android && /; wv\)/.test(ua)) || (ios && !/Safari\//.test(ua)))) inApp = "app";
  if (inApp) return { os, browser: "inapp", inApp };

  const browser: InstallEnv["browser"] = /CriOS/.test(ua)
    ? "chrome"
    : /FxiOS|Firefox\//.test(ua)
      ? "firefox"
      : /EdgiOS|EdgA|Edg\//.test(ua)
        ? "edge"
        : /OPiOS|OPR\/|OPT\//.test(ua)
          ? "opera"
          : /SamsungBrowser/.test(ua)
            ? "samsung"
            : /Chrome\//.test(ua)
              ? "chrome"
              : ios && /Safari\//.test(ua)
                ? "safari"
                : "other";
  return { os, browser, inApp: null };
}

export type InstallGuide = {
  title: string;
  steps: string[];
  /** Muestra el botón «Copiar enlace» (navegadores internos). */
  copyLink: boolean;
  /** Muestra el botón nativo «Instalar app» (hay beforeinstallprompt). */
  native: boolean;
};

/** Pasos en español; null si no hay nada útil (escritorio/otros). */
export function installSteps(env: InstallEnv, hasNativePrompt = false): InstallGuide | null {
  if (env.os === "other") return null;
  if (env.browser === "inapp") {
    const via =
      env.os === "ios"
        ? "Toca el icono de brújula o los tres puntos (⋯) y elige «Abrir en Safari»."
        : "Toca los tres puntos (⋮) y elige «Abrir en el navegador» o «Abrir en Chrome».";
    return {
      title: "Abre RajitAPP en tu navegador",
      steps: [`Desde ${env.inApp === "app" ? "esta app" : env.inApp} no se puede instalar. ${via}`, "También puedes copiar el enlace y pegarlo en tu navegador."],
      copyLink: true,
      native: false,
    };
  }
  if (env.os === "ios") {
    const safari = env.browser === "safari";
    return {
      title: "Añadir a pantalla de inicio",
      steps: [
        safari ? "Toca Compartir (el icono cuadrado con una flecha)." : "Toca Compartir o el menú ⋯ del navegador.",
        "Elige «Añadir a pantalla de inicio».",
        "Toca Añadir.",
        ...(safari ? [] : ["Si no aparece la opción, abre RajitAPP en Safari (hace falta iOS 16.4 o superior)."]),
      ],
      copyLink: false,
      native: false,
    };
  }
  if (hasNativePrompt) return { title: "Instala RajitAPP", steps: [], copyLink: false, native: true };
  return {
    title: "Instala RajitAPP",
    steps: ["Abre el menú ⋮ del navegador.", "Elige «Instalar app» o «Añadir a pantalla de inicio»."],
    copyLink: false,
    native: false,
  };
}

export type PushCaps = { sw: boolean; push: boolean; notification: boolean; standalone: boolean };

/** Detecta por capacidades; en iOS el push solo existe con la PWA instalada (standalone). */
export function pushSupport(env: InstallEnv, caps: PushCaps): "ok" | "install" | "unsupported" {
  if (env.os === "ios" && !caps.standalone) return "install";
  return caps.sw && caps.push && caps.notification ? "ok" : "unsupported";
}
