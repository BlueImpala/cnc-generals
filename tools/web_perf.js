// Web performance check (Module 32): serves the web export and runs it in headless Chromium (software WebGL)
// with a four-player computer game and `perflog`, printing the game's PERF lines and any errors.
// Usage: node tools/web_perf.js <export/web dir> [seconds=90] [game options...]
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const dir = process.argv[2];
const seconds = Number(process.argv[3] || 90);
const opts = process.argv.slice(4).length ? process.argv.slice(4) : ['map=four_corners', 'watch', 'overview', 'nomusic'];
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };

const server = http.createServer((req, res) => {
  const name = decodeURIComponent(req.url.split('?')[0]);
  const file = path.join(dir, name === '/' ? 'index.html' : name);
  if (!file.startsWith(path.resolve(dir)) || !fs.existsSync(file)) { res.writeHead(404); res.end(); return; }
  let body = fs.readFileSync(file);
  if (file.endsWith('index.html')) {
    body = body.toString().replace('"args":[]', '"args":' + JSON.stringify(['--', ...opts, 'perflog']));
  }
  res.writeHead(200, { 'Content-Type': types[path.extname(file)] || 'application/octet-stream',
    'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' });
  res.end(body);
});

server.listen(0, '127.0.0.1', async () => {
  const url = `http://127.0.0.1:${server.address().port}/`;
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  let errors = 0;
  page.on('console', (m) => {
    const t = m.text();
    if (/^PERF|^GAME|Map '|Using Device|OpenGL API/.test(t)) console.log(t);
    else if (m.type() === 'error' || /SCRIPT ERROR|ERROR:/.test(t)) { errors++; if (errors <= 20) console.log('ERROR ' + t); }
  });
  page.on('pageerror', (e) => { errors++; console.log('PAGEERROR ' + e.message); });
  const t0 = Date.now();
  await page.goto(url);
  await page.waitForTimeout(seconds * 1000);
  console.log(`WEB ran ${((Date.now() - t0) / 1000).toFixed(0)} s, ${errors} errors`);
  await browser.close();
  server.close();
  process.exit(errors ? 1 : 0);
});
