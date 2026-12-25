import http from 'node:http';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = fileURLToPath(new URL('.', import.meta.url));
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.svg': 'image/svg+xml', '.json': 'application/json; charset=utf-8', '.pdf':'application/pdf', '.webp':'image/webp' };
const portArg = process.argv.indexOf('--port');
const port = Number(portArg >= 0 ? process.argv[portArg + 1] : process.env.PORT || 5173);
const server = http.createServer(async (req, res) => {
  try {
    const pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
    // Only serve the application, never workspace files or Git metadata.
    const examFile = /^\/exams\/(national|local|national7)-20[12][0-9](?:extra)?-(law|admin|korean|english|answers|education|education-answers|history|publiclaw|publicadmin)(\.pdf|-\d+\.webp)$/.test(pathname);
    const allowed = examFile || pathname === '/' || pathname === '/admin.html' || pathname === '/index.html' || pathname === '/favicon.svg' || /^\/src\/[a-z-]+\.(js|css)$/.test(pathname);
    if (!allowed) { res.writeHead(404); res.end('Not found'); return; }
    const filename = path.join(root, examFile ? 'public' : '', pathname === '/' ? 'index.html' : pathname);
    const body = await readFile(filename);
    res.writeHead(200, { 'Content-Type': types[path.extname(filename)] || 'application/octet-stream', 'Cache-Control': 'no-cache', 'X-Content-Type-Options': 'nosniff' });
    res.end(body);
  } catch {
    res.writeHead(404); res.end('Not found');
  }
});
server.listen(port, '127.0.0.1', () => console.log(`공:부 → http://localhost:${port}`));
