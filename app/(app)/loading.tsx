export default function Loading() {
  return (
    <div role="status" aria-busy="true" aria-label="Cargando" className="flex flex-col gap-3">
      <div className="h-8 w-2/3 rounded-lg bg-sunken shimmer" />
      {[0, 1, 2, 3].map((i) => (
        <div key={i} className="card flex items-center gap-3">
          <div className="h-12 w-12 shrink-0 rounded-xl bg-sunken shimmer" />
          <div className="flex-1 space-y-2">
            <div className="h-3 w-1/3 rounded bg-sunken shimmer" />
            <div className="h-4 w-2/3 rounded bg-sunken shimmer" />
          </div>
        </div>
      ))}
    </div>
  );
}
