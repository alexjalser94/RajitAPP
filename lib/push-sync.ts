// Decide que hacer con la suscripcion local segun lo que dice el servidor (puro, probable con node --test).
// "keep": el servidor conoce el dispositivo. "skip": la consulta fallo, no se toca nada.
// "drop": el servidor no lo tiene (baja desde Mis dispositivos, otra cuenta, 410): se borra la suscripcion local
// y el jugador debe volver a activar con el boton; nunca se re-suscribe solo.
export function pushSyncAction(rpcFailed: boolean, devices: { current: boolean }[] | null): "skip" | "keep" | "drop" {
  if (rpcFailed || !Array.isArray(devices)) return "skip";
  return devices.some((d) => d.current) ? "keep" : "drop";
}
