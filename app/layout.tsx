import type { Metadata, Viewport } from "next";
import { Suspense } from "react";
import { SwRegister } from "./ui";
import "./globals.css";

// Tema: 'rajit-theme' = system|dark|light (localStorage). Nightshift por defecto; se aplica antes de pintar.
const themeScript = `(function(){var d=document.documentElement,m=matchMedia("(prefers-color-scheme: light)");function a(){var s;try{s=localStorage.getItem("rajit-theme")}catch(e){}var t=s==="light"||s==="dark"?s:m.matches?"light":"dark";d.dataset.theme=t;document.querySelectorAll('meta[name="theme-color"]').forEach(function(e){e.removeAttribute("media");e.setAttribute("content",t==="light"?"#f7f7f3":"#0a0a0a")})}window.__rajitTheme=a;a();m.addEventListener("change",a);document.addEventListener("DOMContentLoaded",a)})()`;

export const metadata: Metadata = {
  title: "RajitAPP",
  description: "Puntúa a tu equipo después de cada partido",
  formatDetection: { telephone: false },
  appleWebApp: { capable: true, title: "RajitAPP", statusBarStyle: "black-translucent" },
  icons: { icon: [{ url: "/favicon.svg", type: "image/svg+xml" }], apple: "/icons/apple-touch-icon.png" },
};

export const viewport: Viewport = {
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#f7f7f3" },
    { media: "(prefers-color-scheme: dark)", color: "#0a0a0a" },
  ],
  width: "device-width",
  initialScale: 1,
  viewportFit: "cover",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="es" data-theme="dark" suppressHydrationWarning className="h-full antialiased">
      <head>
        <script dangerouslySetInnerHTML={{ __html: themeScript }} />
      </head>
      <body className="min-h-full font-sans">
        <div className="mx-auto flex min-h-dvh max-w-xl flex-col pt-[env(safe-area-inset-top)]">
          {/* Todo es por usuario (cookies): se renderiza en request bajo este Suspense. */}
          <Suspense fallback={<p className="p-6 text-muted">Cargando…</p>}>{children}</Suspense>
        </div>
        <SwRegister />
      </body>
    </html>
  );
}
