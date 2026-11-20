/** `15s`, `30`, `2m`, `250ms`. A bare number is seconds, matching `tenure keeper --interval`. */
export function parseDurationMs(raw: string): number {
  const m = /^(\d+)(ms|s|m)?$/.exec(raw.trim());
  if (!m) throw new Error(`bad interval: ${raw}`);
  const n = Number(m[1]);
  const unit = m[2] ?? 's';
  if (unit === 'ms') return n;
  if (unit === 'm') return n * 60_000;
  return n * 1000;
}
