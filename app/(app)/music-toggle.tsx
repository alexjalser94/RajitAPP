"use client";

import { useEffect, useRef, useState } from "react";
import dynamic from "next/dynamic";

// La escena animada del login (bucle de 10 s) se descarga solo al abrir el reproductor.
const LoginScene = dynamic(() => import("../login-scene").then((m) => m.LoginScene), { ssr: false });

const KEY = "rajit-music"; // "1" = estaba sonando; "t" = segundo por el que iba

// Segundos donde empieza cada estribillo; se marcan con puntos en la barra. Vacío = sin puntos.
const CHORUS: number[] = [72, 128, 192, 264]; // estimado por análisis del audio (±4 s); alternativa: 100, 160, 180, 252

const fmt = (s: number) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;

// El layout (app) no se remonta al navegar, así que el <audio> sigue sonando entre pantallas.
// Los navegadores no permiten autoplay: solo suena cuando el jugador pulsa el botón.
export function MusicToggle() {
  const audio = useRef<HTMLAudioElement>(null);
  const [playing, setPlaying] = useState(false);
  const [open, setOpen] = useState(false);
  const [time, setTime] = useState(0);
  const [dur, setDur] = useState(0);
  const box = useRef<HTMLSpanElement>(null);

  const store = (k: string, v: string) => {
    try {
      localStorage.setItem(k, v);
    } catch {
      // Sin almacenamiento: simplemente no se recuerda.
    }
  };

  // Solo suena con la app a la vista: en segundo plano se pausa. Al volver (o al reabrirla) la retoma si
  // estaba sonando; si el navegador lo bloquea (sin gesto previo), basta con pulsar el botón.
  useEffect(() => {
    const el = audio.current;
    if (!el) return;
    const resume = () => {
      try {
        if (localStorage.getItem(KEY) === "1") el.play().catch(() => {});
      } catch {}
    };
    const save = () => store(KEY + "t", String(el.currentTime));
    const onVisibility = () => {
      if (!document.hidden) return resume();
      save();
      el.pause(); // sin tocar KEY: la pausa no la ha pedido el jugador
    };
    resume();
    window.addEventListener("pagehide", save);
    document.addEventListener("visibilitychange", onVisibility);
    return () => {
      window.removeEventListener("pagehide", save);
      document.removeEventListener("visibilitychange", onVisibility);
    };
  }, []);

  // Cierra el panel al pulsar fuera.
  useEffect(() => {
    if (!open) return;
    const close = (e: PointerEvent) => {
      if (!box.current?.contains(e.target as Node)) setOpen(false);
    };
    document.addEventListener("pointerdown", close);
    return () => document.removeEventListener("pointerdown", close);
  }, [open]);

  function playPause() {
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

  // Primer toque: suena y se abre el panel; con la música sonando, el botón abre/cierra el panel.
  function toggle() {
    const el = audio.current;
    if (el?.paused) playPause();
    setOpen((o) => (el?.paused ? true : !o));
  }

  return (
    <span ref={box} className="relative ml-2 shrink-0">
      <audio
        ref={audio}
        src="/audio/samba-del-rajador.mp3"
        loop
        preload="none"
        onTimeUpdate={(e) => setTime(e.currentTarget.currentTime)}
        onLoadedMetadata={(e) => {
          setDur(e.currentTarget.duration);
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
        className={`flex size-10 shrink-0 items-center justify-center rounded-full border ${
          playing ? "border-brand text-brand" : "border-line text-muted"
        }`}
      >
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
          {playing ? <path d="M9 5v14M15 5v14" /> : <path d="M8 5l11 7-11 7z" />}
        </svg>
      </button>
      {open && (
        <div className="absolute right-0 top-full z-50 mt-2 w-64 rounded-xl border border-line bg-surface p-3 shadow-lg">
          <p className="mb-2 text-xs font-medium">La Samba del Rajador</p>
          <div className="mb-2 overflow-hidden rounded-lg"><LoginScene /></div>
          <div className="relative h-6">
            <input
              type="range"
              min={0}
              max={dur || 1}
              step={0.5}
              value={Math.min(time, dur || 1)}
              onChange={(e) => {
                if (audio.current) audio.current.currentTime = Number(e.target.value);
              }}
              aria-label="Posición de la canción"
              className="absolute inset-0 w-full accent-brand"
            />
            {dur > 0 &&
              CHORUS.map((t) => (
                <span
                  key={t}
                  title="Estribillo"
                  className="pointer-events-none absolute top-0 size-1.5 -translate-x-1/2 rounded-full bg-brand"
                  style={{ left: `${(t / dur) * 100}%` }}
                />
              ))}
          </div>
          <div className="mt-1 flex items-center justify-between text-xs text-muted">
            <span>{fmt(time)}</span>
            <button type="button" onClick={playPause} className="rounded-full border border-line px-3 py-1 text-foreground">
              {playing ? "Pausa" : "Play"}
            </button>
            <span>{dur ? fmt(dur) : "--:--"}</span>
          </div>
        </div>
      )}
    </span>
  );
}
