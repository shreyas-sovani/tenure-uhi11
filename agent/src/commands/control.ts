import http from 'node:http';
import type { Command } from 'commander';
import { initialControl, reduceControl, type FlowPreset } from '../control/state';

/** Local-only control plane for the admin page. Refuses to bind on Vercel. */
export function registerControl(program: Command): void {
  program
    .command('control')
    .description('HTTP control for the local flow simulator (127.0.0.1:8787)')
    .option('--port <n>', 'port', '8787')
    .action((o: { port: string }) => {
      if (process.env.VERCEL) {
        console.error('control server is disabled on Vercel');
        process.exitCode = 1;
        return;
      }
      let state = initialControl();
      const server = http.createServer((req, res) => {
        const origin = req.headers.origin;
        if (typeof origin === 'string' && /^http:\/\/(localhost|127\.0\.0.1):\d+$/.test(origin)) {
          res.setHeader('access-control-allow-origin', origin);
        }
        res.setHeader('access-control-allow-methods', 'GET,POST,OPTIONS');
        res.setHeader('access-control-allow-headers', 'content-type');
        if (req.method === 'OPTIONS') {
          res.writeHead(204);
          res.end();
          return;
        }
        if (req.method === 'GET' && req.url === '/health') {
          res.writeHead(200, { 'content-type': 'application/json' });
          res.end(JSON.stringify(state));
          return;
        }
        if (req.method === 'POST' && req.url === '/flow') {
          const chunks: Buffer[] = [];
          req.on('data', (c: Buffer) => chunks.push(c));
          req.on('end', () => {
            try {
              const body = JSON.parse(Buffer.concat(chunks).toString('utf8')) as
                { op: 'start'; preset: FlowPreset } | { op: 'stop' };
              state = reduceControl(state, body);
              res.writeHead(200, { 'content-type': 'application/json' });
              res.end(JSON.stringify(state));
            } catch (err) {
              res.writeHead(400);
              res.end(err instanceof Error ? err.message : 'bad request');
            }
          });
          return;
        }
        res.writeHead(404);
        res.end('not found');
      });
      server.listen(Number(o.port), '127.0.0.1', () => {
        console.log(`control listening on 127.0.0.1:${o.port}`);
      });
    });
}
