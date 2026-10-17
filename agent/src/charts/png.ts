import { deflateSync, crc32 } from 'node:zlib';

const SIG = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

function chunk(type: string, data: Buffer): Buffer {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const t = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([t, data])) >>> 0);
  return Buffer.concat([len, t, data, crc]);
}

export interface Series {
  name: string;
  points: Array<{ x: number; y: number }>;
  rgb: [number, number, number];
}

export interface ChartOptions {
  width?: number;
  height?: number;
  title?: string;
}

const PALETTE: Array<[number, number, number]> = [
  [245, 185, 74],
  [96, 165, 250],
  [74, 222, 128],
  [248, 113, 113],
];

/** Minimal RGB PNG line chart. No native deps. Used for replay charts (B5.2). */
export function lineChartPng(series: Series[], opts: ChartOptions = {}): Buffer {
  const width = opts.width ?? 800;
  const height = opts.height ?? 420;
  const bg = [11, 13, 16];
  const px = Buffer.alloc(width * height * 3, 0);
  const set = (x: number, y: number, rgb: number[]) => {
    if (x < 0 || y < 0 || x >= width || y >= height) return;
    const i = (y * width + x) * 3;
    px[i] = rgb[0] ?? 0;
    px[i + 1] = rgb[1] ?? 0;
    px[i + 2] = rgb[2] ?? 0;
  };
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) set(x, y, bg);

  const xs = series.flatMap((s) => s.points.map((p) => p.x));
  const ys = series.flatMap((s) => s.points.map((p) => p.y));
  const minX = Math.min(...xs);
  const maxX = Math.max(...xs);
  const minY = Math.min(...ys);
  const maxY = Math.max(...ys);
  const pad = 24;
  const sx = (x: number) =>
    pad + Math.round(((x - minX) / (maxX === minX ? 1 : maxX - minX)) * (width - pad * 2));
  const sy = (y: number) =>
    height -
    pad -
    Math.round(((y - minY) / (maxY === minY ? 1 : maxY - minY)) * (height - pad * 2));

  for (const s of series) {
    for (let i = 1; i < s.points.length; i++) {
      const a = s.points[i - 1]!;
      const b = s.points[i]!;
      plot(set, sx(a.x), sy(a.y), sx(b.x), sy(b.y), s.rgb);
    }
  }

  const raw = Buffer.alloc((width * 3 + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (width * 3 + 1)] = 0;
    px.copy(raw, y * (width * 3 + 1) + 1, y * width * 3, (y + 1) * width * 3);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 2;
  return Buffer.concat([
    SIG,
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

function plot(
  set: (x: number, y: number, rgb: number[]) => void,
  x0: number,
  y0: number,
  x1: number,
  y1: number,
  rgb: number[],
) {
  const dx = Math.abs(x1 - x0);
  const dy = Math.abs(y1 - y0);
  const steps = Math.max(dx, dy, 1);
  for (let i = 0; i <= steps; i++) {
    const x = Math.round(x0 + ((x1 - x0) * i) / steps);
    const y = Math.round(y0 + ((y1 - y0) * i) / steps);
    set(x, y, rgb);
  }
}

export function palette(i: number): [number, number, number] {
  return PALETTE[i % PALETTE.length] ?? PALETTE[0]!;
}

export interface ReplayStrategy {
  name: string;
  promotions?: number[];
  history: Array<{ epoch: number; nav: string; benchmark: string; hodl?: string }>;
}

export interface ReplayFile {
  strategies: ReplayStrategy[];
  sybil?: { withDeflation: number; withoutDeflation: number };
  gas?: Array<{ op: string; gas: number }>;
}

/** Build the PNG set B5.2 asks for. Returns filenames → buffers. */
export function replayCharts(file: ReplayFile): Record<string, Buffer> {
  const out: Record<string, Buffer> = {};
  for (const s of file.strategies) {
    const nav = s.history.map((h) => ({ x: h.epoch, y: Number(h.nav) }));
    const bench = s.history.map((h) => ({ x: h.epoch, y: Number(h.benchmark) }));
    const series = [
      { name: 'nav', points: nav, rgb: palette(0) },
      { name: 'benchmark', points: bench, rgb: palette(1) },
    ];
    if (s.history.some((h) => h.hodl !== undefined)) {
      series.push({
        name: 'hodl',
        points: s.history.map((h) => ({ x: h.epoch, y: Number(h.hodl ?? h.benchmark) })),
        rgb: palette(2),
      });
    }
    out[`${slug(s.name)}-nav.png`] = lineChartPng(series, { title: s.name });
  }
  const promo = file.strategies.map((s, i) => ({
    name: s.name,
    points: [
      { x: 0, y: 0 },
      { x: 1, y: s.promotions?.length ?? 0 },
    ],
    rgb: palette(i),
  }));
  if (promo.length > 0) out['promotions.png'] = lineChartPng(promo);
  if (file.sybil) {
    out['sybil.png'] = lineChartPng([
      {
        name: 'sybil',
        points: [
          { x: 0, y: file.sybil.withoutDeflation },
          { x: 1, y: file.sybil.withDeflation },
        ],
        rgb: palette(3),
      },
    ]);
  }
  return out;
}

function slug(s: string): string {
  return (
    s
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '-')
      .replace(/^-|-$/g, '') || 'strategy'
  );
}
