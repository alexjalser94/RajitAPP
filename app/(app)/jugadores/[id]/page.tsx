import { notFound } from "next/navigation";
import { Ficha } from "./ficha";

// Perfil público dentro del equipo (cualquier miembro ve a cualquier jugador).
export default async function JugadorPage({ params }: PageProps<"/jugadores/[id]">) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  return <Ficha id={id} />;
}
