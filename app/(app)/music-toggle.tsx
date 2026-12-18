"use client";

import { useRef, useState } from "react";

// El layout (app) no se remonta al navegar, así que el <audio> sigue sonando entre pantallas.
// Los navegadores no permiten autoplay: solo suena cuando el jugador pulsa el botón.
export function MusicToggle() {
  const audio = useRef<HTMLAudioElement>(null);
  const [playing, setPlaying] = useState(false);

  function toggle() {
    const el = audio.current;
    if (!el) return;
    if (el.paused) el.play().catch(() => setPlaying(false));
    else el.pause();
  }

  return (
    <>
      <audio
        ref={audio}
        src="/audio/samba-del-rajador.mp3"
        loop
        preload="none"
        onPlay={() => setPlaying(true)}
        onPause={() => setPlaying(false)}
      />
      <button
        type="button"
        onClick={toggle}
        aria-pressed={playing}
        aria-label={playing ? "Pausar La Samba del Rajador" : "Reproducir La Samba del Rajador"}
        title="La Samba del Rajador"
        className={`ml-2 flex size-10 items-center justify-center rounded-full border ${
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
