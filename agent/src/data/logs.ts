/** Chunked, parallel, retrying `eth_getLogs` windowing. Transport-agnostic (takes a fetch function). */

export interface BlockWindow {
  from: bigint;
  to: bigint;
}

export type WindowFetcher<T> = (w: BlockWindow) => Promise<T[]>;

export interface ChunkOptions {
  chunk: bigint;
  concurrency?: number;
  retries?: number;
  minChunk?: bigint;
  /** Called after each window finishes (progress reporting). */
  onWindow?: (w: BlockWindow, count: number) => void;
  sleep?: (ms: number) => Promise<void>;
}

const realSleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));

export function splitWindows(from: bigint, to: bigint, chunk: bigint): BlockWindow[] {
  if (chunk <= 0n) throw new Error('chunk must be > 0');
  const out: BlockWindow[] = [];
  for (let s = from; s <= to; s += chunk) {
    const e = s + chunk - 1n;
    out.push({ from: s, to: e > to ? to : e });
  }
  return out;
}

function isRangeError(err: unknown): boolean {
  const m = (err instanceof Error ? err.message : String(err)).toLowerCase();
  return /range|limit|too many|too large|exceed|10000|invalid param|response size|query returned more/.test(m);
}

/** Fetch one window; on a range/size error split it in half; otherwise retry with backoff. */
export async function fetchWindow<T>(
  fetcher: WindowFetcher<T>,
  w: BlockWindow,
  opts: Required<Pick<ChunkOptions, 'retries' | 'minChunk' | 'sleep'>>,
): Promise<T[]> {
  let lastErr: unknown;
  for (let attempt = 0; attempt <= opts.retries; attempt++) {
    try {
      return await fetcher(w);
    } catch (err) {
      lastErr = err;
      const span = w.to - w.from + 1n;
      if (isRangeError(err) && span > opts.minChunk) {
        const mid = w.from + span / 2n;
        const left = await fetchWindow(fetcher, { from: w.from, to: mid - 1n }, opts);
        const right = await fetchWindow(fetcher, { from: mid, to: w.to }, opts);
        return [...left, ...right];
      }
      await opts.sleep(Math.min(8000, 250 * 2 ** attempt));
    }
  }
  throw lastErr instanceof Error ? lastErr : new Error(String(lastErr));
}

/** Fetch [from, to] in windows with bounded concurrency; results keep window order. */
export async function fetchChunked<T>(
  fetcher: WindowFetcher<T>,
  from: bigint,
  to: bigint,
  opts: ChunkOptions,
): Promise<T[]> {
  const windows = splitWindows(from, to, opts.chunk);
  const results: T[][] = new Array(windows.length);
  const conc = Math.max(1, opts.concurrency ?? 6);
  const ropts = {
    retries: opts.retries ?? 6,
    minChunk: opts.minChunk ?? 50n,
    sleep: opts.sleep ?? realSleep,
  };
  let next = 0;
  async function worker(): Promise<void> {
    for (;;) {
      const i = next++;
      if (i >= windows.length) return;
      const w = windows[i]!;
      results[i] = await fetchWindow(fetcher, w, ropts);
      opts.onWindow?.(w, results[i]!.length);
    }
  }
  await Promise.all(Array.from({ length: Math.min(conc, windows.length) }, () => worker()));
  return results.flat();
}

/**
 * Scan backwards from `to` in `chunk`-sized windows (batches of `concurrency`) until at least
 * `target` items are collected or `floor` is reached. Returns items in ascending order, trimmed to
 * the most recent `target` items, plus the actual lowest block covered.
 */
export async function fetchBackwards<T>(
  fetcher: WindowFetcher<T>,
  to: bigint,
  floor: bigint,
  target: number,
  opts: ChunkOptions,
): Promise<{ items: T[]; fromBlock: bigint }> {
  const conc = Math.max(1, opts.concurrency ?? 6);
  let hi = to;
  let items: T[] = [];
  while (hi >= floor && items.length < target) {
    const lo = hi - opts.chunk * BigInt(conc) + 1n;
    const from = lo < floor ? floor : lo;
    const batch = await fetchChunked(fetcher, from, hi, opts);
    items = [...batch, ...items];
    hi = from - 1n;
  }
  return { items, fromBlock: hi + 1n };
}
