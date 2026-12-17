"use client";

import { usePathname } from "next/navigation";

// Muestra el contenido solo en la pantalla de inicio (el layout es común a toda la app).
export function HomeOnly({ children }: { children: React.ReactNode }) {
  return usePathname() === "/" ? children : null;
}
