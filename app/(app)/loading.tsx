export default function Loading() {
  return (
    <div className="flex flex-col gap-3" aria-busy="true" aria-label="Cargando">
      <div className="card h-8 w-2/3 animate-pulse" />
      <div className="card h-24 animate-pulse" />
      <div className="card h-24 animate-pulse" />
    </div>
  );
}
