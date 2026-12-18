"use client";

import { useEffect, useRef, useState } from "react";

const KEY = "rajit-music"; // "1" = estaba sonando; "t" = segundo por el que iba

// El layout (app) no se remonta al navegar, así que el <audio> sigue sonando entre pantallas.
// Los navegadores no permiten autoplay: solo suena cuando el jugador pulsa el botón.
export function MusicToggle() {
  const audio = useRef<HTMLAudioElement>(null);
  const [playing, setPlaying] = useState(false);

  const store = (k: string, v: string) => {
    try {
      localStorage.setItem(k, v);
    } catch {
      // Sin almacenamiento: simplemente no se recuerda.
    }
  };

  // Al volver a abrir la app, retoma la música si estaba sonando. Si el navegador lo bloquea
  // (sin gesto previo), queda en pausa y basta con pulsar el botón.
  useEffect(() => {
    const el = audio.current;
    if (!el) return;
    try {
      if (localStorage.getItem(KEY) === "1") el.play().catch(() => {});
    } catch {}
    const save = () => store(KEY + "t", String(el.currentTime));
    window.addEventListener("pagehide", save);
    document.addEventListener("visibilitychange", save);
    return () => {
      window.removeEventListener("pagehide", save);
      document.removeEventListener("visibilitychange", save);
    };
  }, []);

  function toggle() {
    const el = audio.current;
    if (!el) return;
    if (el.paused) {
      store(KEY, "1");
      el.play().catch(() => {});
    } else {
      store(KEY, "0");
      el.pause();
    }
  }

  return (
    <>
      <audio
        ref={audio}
        src="/audio/samba-del-rajador.mp3"
        loop
        preload="none"
        onLoadedMetadata={(e) => {
          let t = 0;
          try {
            t = Number(localStorage.getItem(KEY + "t"));
          } catch {}
          if (t > 0 && t < e.currentTarget.duration) e.currentTarget.currentTime = t;
        }}
        onPlay={() => setPlaying(true)}
        onPause={() => setPlaying(false)}
      />
      <button
        type="button"
        onClick={toggle}
        aria-pressed={playing}
        aria-label={playing ? "Pausar La Samba del Rajador" : "Reproducir La Samba del Rajador"}
        title="La Samba del Rajador"
        className={`ml-2 flex size-10 shrink-0 items-center justify-center rounded-full border ${
          playing ? "border-brand text-brand" : "border-line text-muted"
        }`}
      >
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
          {playing ? <path d="M9 5v14M15 5v14" /> : <path d="M8 5l11 7-11 7z" />}
        </svg>
      </button>
    </>
  );
}
