export function Meter({
  label,
  value,
  max,
  hint,
}: {
  label: string;
  value: number;
  max: number;
  hint: string;
}) {
  const pct = max <= 0 ? 0 : Math.max(0, Math.min(100, (value / max) * 100));
  return (
    <div>
      <div className="flex items-baseline justify-between text-[13px] text-muted">
        <span>{label}</span>
        <span className="num">{hint}</span>
      </div>
      <div
        className="mt-1.5 h-1.5 bg-panel-2"
        role="meter"
        aria-valuenow={value}
        aria-valuemin={0}
        aria-valuemax={max}
        aria-label={label}
      >
        <div className="h-1.5 bg-accent" style={{ width: `${pct}%` }} />
      </div>
    </div>
  );
}
