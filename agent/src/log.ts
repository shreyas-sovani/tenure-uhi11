import pino from 'pino';

export function makeLogger(name: string, level = process.env.LOG_LEVEL ?? 'info'): pino.Logger {
  const pretty = process.stdout.isTTY && process.env.LOG_PRETTY !== '0';
  return pino({
    name,
    level,
    ...(pretty ? { transport: { target: 'pino-pretty', options: { colorize: true } } } : {}),
  });
}
